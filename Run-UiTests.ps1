#requires -Version 7.0
param(
    [Parameter(Mandatory)][ValidateSet('Activity','Backend','Provider')][string]$Suite,
    [string]$Provider,
    [string]$Model,
    [string]$ApiKeyCommand,
    [switch]$ApproveProviderPrompts,
    [switch]$NoBuild,
    [string]$ArtifactDirectory = (Join-Path $PSScriptRoot ('artifacts/ui-runs/' + [guid]::NewGuid().ToString('N')))
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
Set-Location $PSScriptRoot
$artifact = [IO.Path]::GetFullPath($ArtifactDirectory)
if (Test-Path -LiteralPath $artifact) { throw 'Choose a new artifact directory.' }
New-Item -ItemType Directory -Path $artifact -Force | Out-Null
$root = Join-Path $env:TEMP ('pidesk-ui-' + [guid]::NewGuid().ToString('N'))
$launchPid = 0
$launchAttempted = $false
$appStartedAt = $null
$children = @()
$summary = [ordered]@{suite=$Suite;target='local';appPid=0;runDirectory=$root;status='FAIL';detail=$null;cleanup='not started';report=$null}
try {
    if ($Suite -eq 'Provider' -and (-not $ApproveProviderPrompts -or
        [string]::IsNullOrWhiteSpace($Provider) -or [string]::IsNullOrWhiteSpace($Model) -or [string]::IsNullOrWhiteSpace($ApiKeyCommand))) {
        throw 'Provider runs require -ApproveProviderPrompts, -Provider, -Model, and an explicit -ApiKeyCommand (no literal keys).'
    }
    if ($Suite -ne 'Provider' -and ($Provider -or $Model -or $ApiKeyCommand -or $ApproveProviderPrompts)) { throw 'Fixture runs do not accept provider credentials or prompt approval.' }
    if (Get-Process PiDesk -ErrorAction SilentlyContinue) { throw 'Close existing PiDesk windows before launching an isolated test run.' }
    Write-Host 'Target: local Windows desktop. This runner does not launch or fall back from Sandbox.'
    New-Item -ItemType Directory -Path "$root/project","$root/agent","$root/sessions" -Force | Out-Null
    $configuration = [ordered]@{
        RunDirectory=$root; ProjectPath=(Join-Path $root 'project'); AgentDirectory=(Join-Path $root 'agent')
        FixturePath=$(if ($Suite -ne 'Provider') { (Resolve-Path "$PSScriptRoot/tests/ui-fixtures/milestone1-rpc.js").Path } else { $null })
        Provider=$(if ($Suite -eq 'Provider') {$Provider} else {$null})
        Model=$(if ($Suite -eq 'Provider') {$Model} else {$null})
    }
    if ($Suite -eq 'Provider') {
        # Pi resolves this command itself. Its output never passes through the harness,
        # and the resolved secret is not written to the temporary profile or evidence.
        @{ $Provider = @{type='api_key';key=('!' + $ApiKeyCommand)} } | ConvertTo-Json -Depth 4 |
            Set-Content -LiteralPath "$root/agent/auth.json" -Encoding utf8
    }
    $manifest = Join-Path $root 'run.json'
    $configuration | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $manifest -Encoding utf8
    if (-not $NoBuild) {
        ./BuildAndRun.ps1 . --no-launch --arch x64
        if ($LASTEXITCODE -ne 0) { throw 'Analyzer build failed.' }
    }
    $launchAttempted = $true
    $appArguments = '"--ui-test-config=' + $manifest + '"'
    $launchOutput = ./BuildAndRun.ps1 . --no-build --arch x64 --detach --json --args $appArguments
    if ($LASTEXITCODE -ne 0) { throw 'WinApp launch failed.' }
    $launch = ($launchOutput -join "`n") | ConvertFrom-Json
    if ($launch.Error -or -not $launch.ProcessId) { throw 'WinApp did not return an app PID.' }
    $launchPid = [int]$launch.ProcessId
    $summary.appPid = $launchPid
    $process = Get-Process -Id $launchPid -ErrorAction Stop
    if ($process.ProcessName -ne 'PiDesk') { throw 'Launch PID is not PiDesk.' }
    $appStartedAt = $process.StartTime
    Write-Host "PiDesk PID $launchPid. Keep its window foreground for guarded keyboard input."
    $testDirectory = Join-Path $artifact 'suite'
    $summary.report = Join-Path $testDirectory 'test-results.json'
    switch ($Suite) {
        'Activity' { ./milestone1-ui-tests.ps1 -AppPid $launchPid -ProjectPath $configuration.ProjectPath -ArtifactDirectory $testDirectory -CloseApp }
        'Backend' { ./backend-ui-tests.ps1 -AppPid $launchPid -ProjectPath $configuration.ProjectPath -ArtifactDirectory $testDirectory -CloseApp }
        'Provider' { ./ui-tests.ps1 -AppPid $launchPid -RunManifest $manifest -ApproveProviderPrompts -ArtifactDirectory $testDirectory -CloseApp }
    }
    if ($LASTEXITCODE -ne 0) { throw 'UI suite failed or skipped dependent scenarios; inspect its report.' }
    $summary.status = 'PASS'
} catch {
    $summary.detail = $_.Exception.Message
    Write-Warning $summary.detail
} finally {
    try {
        if ($launchAttempted -and (-not $launchPid -or -not $appStartedAt)) { throw 'Launch identity is uncertain; temporary data retained for diagnosis.' }
        # If setup failed after launch, never leave the app using a deleted profile.
        if ($launchPid -and (Get-Process -Id $launchPid -ErrorAction SilentlyContinue)) {
            $process = Get-Process -Id $launchPid -ErrorAction Stop
            if ($process.ProcessName -ne 'PiDesk' -or $process.StartTime -ne $appStartedAt) { throw 'PID changed; refusing cleanup of another process.' }
            $children = @(Get-CimInstance Win32_Process | Where-Object { $_.ParentProcessId -eq $launchPid -and $_.Name -in @('node.exe','wsl.exe') } |
                ForEach-Object { [pscustomobject]@{id=$_.ProcessId;created=$_.CreationDate} })
            $windows = & winapp ui list-windows -a $launchPid --json | ConvertFrom-Json
            if ($LASTEXITCODE -ne 0) { throw 'Cannot find cleanup window.' }
            $main = @($windows | Where-Object { $_.processId -eq $launchPid -and $_.title -eq 'PiDesk' -and $_.className -eq 'WinUIDesktopWin32WindowClass' })
            if ($main.Count -ne 1) { throw 'No unique cleanup window.' }
            & winapp ui invoke Close -w $main[0].hwnd | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'App cleanup close failed.' }
            $deadline = (Get-Date).AddSeconds(15)
            do {
                $live = [bool](Get-Process -Id $launchPid -ErrorAction SilentlyContinue)
                foreach ($child in $children) {
                    $candidate = Get-CimInstance Win32_Process -Filter "ProcessId = $($child.id)"
                    if ($candidate -and $candidate.CreationDate -eq $child.created) { $live = $true }
                }
                if ($live) { Start-Sleep -Milliseconds 200 }
            } while ($live -and (Get-Date) -lt $deadline)
            if ($live) { throw 'App/child cleanup timed out; temporary data retained.' }
        }
        if ($summary.report -and (Test-Path -LiteralPath $summary.report)) {
            $report = Get-Content -LiteralPath $summary.report -Raw | ConvertFrom-Json
            if ($report.childProcesses) {
                foreach ($child in $report.childProcesses) {
                    $candidate = Get-CimInstance Win32_Process -Filter "ProcessId = $($child.id)"
                    if ($candidate -and $candidate.CreationDate -eq [datetime]$child.created) { throw 'An observed child remains alive; temporary data retained.' }
                }
            }
        }
        if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
        $summary.cleanup = 'PASS: app and observed children exited; owned temporary data removed'
    } catch {
        $summary.status = 'FAIL'
        $summary.cleanup = $_.Exception.Message
    } finally {
        $summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $artifact 'run-summary.json') -Encoding utf8
    }
}
Write-Host "Run summary: $(Join-Path $artifact 'run-summary.json')"
if ($summary.status -ne 'PASS') { exit 1 }
exit 0
