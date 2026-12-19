#requires -Version 7.0
# Shared local-desktop helpers. No launch, provider calls, or environment changes on import.
function Initialize-UiRun {
    param([string]$Suite, [int]$AppPid, [string]$ArtifactDirectory, [string]$WorkflowId)
    $script:WinAppCommand = $null
    $script:UiRun = [ordered]@{
        suite = $Suite; target = 'local'; appPid = $AppPid; mainHwnd = $null
        started = [DateTimeOffset]::UtcNow.ToString('o'); workflowId = $WorkflowId
        project = $null; backend = $null; model = $null; toolVersion = $null
        promptAttempts = 0; promptLimit = 0; prerequisitesPassed = $false
        results = [Collections.Generic.List[object]]::new()
        screenshots = [Collections.Generic.List[string]]::new()
        diagnostics = [Collections.Generic.List[string]]::new()
        childProcesses = [Collections.Generic.List[object]]::new()
        previousWorkflowId = $env:WINAPP_UI_WORKFLOW_ID
        artifactDirectory = [IO.Path]::GetFullPath($ArtifactDirectory)
    }
    if (Test-Path -LiteralPath $script:UiRun.artifactDirectory) { throw 'Artifact directory already exists; choose a new run directory.' }
    New-Item -ItemType Directory -Path $script:UiRun.artifactDirectory -Force | Out-Null
    $env:WINAPP_UI_WORKFLOW_ID = $WorkflowId
}

function Invoke-WinAppChecked {
    param([string[]]$Arguments, [switch]$AllowEmptySearch)
    $global:LASTEXITCODE = $null
    $combined = @(& $script:WinAppCommand @Arguments 2>&1)
    $code = $global:LASTEXITCODE
    $output = @($combined | Where-Object { $_ -isnot [Management.Automation.ErrorRecord] })
    $stderr = @($combined | Where-Object { $_ -is [Management.Automation.ErrorRecord] } | ForEach-Object ToString)
    if ($stderr.Count) { $script:UiRun.diagnostics.Add(($stderr -join "`n")) }
    if ($AllowEmptySearch) {
        $result = ($output -join "`n") | ConvertFrom-Json
        if ($result.error -or ($result.matchCount -isnot [int] -and $result.matchCount -isnot [long]) -or
            $result.matches -isnot [array] -or @($result.matches).Count -ne $result.matchCount) { throw 'Malformed WinApp search result.' }
        if ($code -eq 0 -or ($code -eq 1 -and $result.matchCount -eq 0 -and @($result.matches).Count -eq 0 -and -not $result.error)) { return $result }
    }
    if ($null -eq $code -or $code -ne 0) {
        # Do not include command arguments: set-value can contain private text.
        throw "WinApp $($Arguments[0]) $($Arguments[1]) failed (exit $code). $($combined -join "`n")"
    }
    $output
}

function Invoke-Ui {
    param([string[]]$Arguments, [string]$Window)
    if (-not $Window) { $Window = $script:UiRun.mainHwnd }
    if (-not $Window) { throw 'No verified PiDesk window.' }
    Invoke-WinAppChecked (@('ui') + $Arguments + @('-w', $Window))
}

function Search-Ui([string]$Query) {
    Invoke-WinAppChecked @('ui', 'search', $Query, '-w', $script:UiRun.mainHwnd, '--json', '--max', '200') -AllowEmptySearch
}

function Wait-UiCondition {
    param([string]$Description, [scriptblock]$Condition, [int]$Timeout = 10000)
    $watch = [Diagnostics.Stopwatch]::StartNew()
    do {
        if (& $Condition) { return }
        Start-Sleep -Milliseconds 200
    } while ($watch.ElapsedMilliseconds -lt $Timeout)
    throw "Timed out waiting for $Description ($Timeout ms)."
}

function Get-UIValue([string]$Element) {
    (Invoke-Ui @('get-value', $Element, '--json') | ConvertFrom-Json).text
}

function Wait-Value([string]$Id, [string]$Value, [int]$Timeout = 10000) {
    Wait-UiCondition "$Id value" { (Get-UIValue $Id) -eq $Value } $Timeout
}

function Wait-UiIdle([int]$Timeout = 15000) {
    # These controls derive from confirmed connection, operation, and streaming state;
    # extension setStatus/notify text cannot change them.
    Invoke-Ui @('wait-for', 'NewSessionButton', '-p', 'IsEnabled', '--value', 'True', '-t', "$Timeout") | Out-Null
    Invoke-Ui @('wait-for', 'StopButton', '-p', 'IsEnabled', '--value', 'False', '-t', "$Timeout") | Out-Null
}

function Wait-ForAutomationName([string]$Expected, [int]$Timeout = 5000, [switch]$Gone) {
    Wait-UiCondition 'accessible conversation item' {
        $found = @((Search-Ui $Expected).matches | Where-Object name -eq $Expected).Count -gt 0
        $found -ne $Gone.IsPresent
    } $Timeout
}

function Expand-UIElements($Nodes) {
    foreach ($node in @($Nodes)) {
        if ($null -ne $node) { $node; if ($node.children) { Expand-UIElements $node.children } }
    }
}

function Get-InspectedElements([string]$Selector = '') {
    $arguments = @('inspect')
    if ($Selector) { $arguments += $Selector }
    $tree = Invoke-Ui ($arguments + @('--json', '-d', '20')) | ConvertFrom-Json
    $elements = @(Expand-UIElements ($tree.windows | ForEach-Object elements))
    if (-not $elements.Count) { throw 'UI inspection returned no elements.' }
    $elements
}

function Save-UiScreenshot([string]$Name) {
    $path = Join-Path $script:UiRun.artifactDirectory "$Name.png"
    if (Test-Path -LiteralPath $path) { throw 'Screenshot path already exists.' }
    Invoke-Ui @('screenshot', '--output', $path) | Out-Null
    if (-not (Test-Path -LiteralPath $path -PathType Leaf) -or (Get-Item -LiteralPath $path).Length -eq 0) { throw 'Screenshot was not delivered.' }
    $script:UiRun.screenshots.Add($path)
}

function Save-UiFailureEvidence {
    param([string]$Name)
    if (-not $script:UiRun.mainHwnd) { return }
    $index = $script:UiRun.results.Count
    try { Save-UiScreenshot "failure-$index" } catch { $script:UiRun.diagnostics.Add("Failure screenshot: $($_.Exception.Message)") }
    try {
        $tree = Invoke-Ui @('inspect', '--interactive', '--json', '-d', '8')
        $path = Join-Path $script:UiRun.artifactDirectory "failure-$index-tree.json"
        $tree | Set-Content -LiteralPath $path -Encoding utf8
    } catch { $script:UiRun.diagnostics.Add("Failure inspection: $($_.Exception.Message)") }
}

function Test-UI {
    param([string]$Name, [scriptblock]$Script, [string[]]$DependsOn, [switch]$Independent, [switch]$Always)
    if (@($script:UiRun.results | Where-Object name -eq $Name).Count) { throw "Duplicate test name: $Name" }
    $reason = $null
    if (-not $Always -and $Name -ne 'Prerequisites') {
        if (-not $script:UiRun.prerequisitesPassed) { $reason = 'Prerequisites failed.' }
        elseif (-not $Independent -and -not $DependsOn -and $script:UiRun.results.Count) {
            $DependsOn = @($script:UiRun.results[$script:UiRun.results.Count - 1].name)
        }
        foreach ($dependency in $DependsOn) {
            $result = $script:UiRun.results | Where-Object name -eq $dependency | Select-Object -First 1
            if (-not $result -or $result.status -ne 'PASS') { $reason = "Dependency did not pass: $dependency"; break }
        }
    }
    if ($reason) { $script:UiRun.results.Add([pscustomobject]@{name=$Name;status='SKIPPED';detail=$reason;durationMs=0}); return }
    $watch = [Diagnostics.Stopwatch]::StartNew()
    try {
        & $Script | Out-Null
        $script:UiRun.results.Add([pscustomobject]@{name=$Name;status='PASS';detail=$null;durationMs=$watch.ElapsedMilliseconds})
    } catch {
        if ($Name -eq 'Prerequisites') { $script:UiRun.prerequisitesPassed = $false }
        $script:UiRun.results.Add([pscustomobject]@{name=$Name;status='FAIL';detail=$_.Exception.Message;durationMs=$watch.ElapsedMilliseconds})
        Save-UiFailureEvidence $Name
    }
}

function Get-UiChildren {
    @(Get-CimInstance Win32_Process | Where-Object { $_.ParentProcessId -eq $script:UiRun.appPid -and $_.Name -in @('node.exe','wsl.exe') } |
        ForEach-Object { [pscustomobject]@{id=[int]$_.ProcessId;created=$_.CreationDate} })
}

function Remember-UiChildren {
    foreach ($child in @(Get-UiChildren)) {
        if (-not ($script:UiRun.childProcesses | Where-Object { $_.id -eq $child.id -and $_.created -eq $child.created })) { $script:UiRun.childProcesses.Add($child) }
    }
}

function Test-UiPrerequisites {
    param([string]$ExpectedProject, [switch]$Fixture)
    $script:WinAppCommand = (Get-Command winapp -CommandType Application -ErrorAction Stop).Source
    $script:UiRun.toolVersion = (Invoke-WinAppChecked @('--version') -join "`n").Trim()
    $process = Get-Process -Id $script:UiRun.appPid -ErrorAction Stop
    if ($process.ProcessName -ne 'PiDesk' -or -not $process.Path) { throw 'PID is not a verifiable local PiDesk process.' }
    $script:UiRun.appStartedAt = $process.StartTime
    $script:UiRun.executable = $process.Path
    Wait-UiCondition 'PiDesk main window' {
        $windows = @(Invoke-WinAppChecked @('ui','list-windows','-a',"$($script:UiRun.appPid)",'--json') | ConvertFrom-Json)
        $main = @($windows | Where-Object { $_.processId -eq $script:UiRun.appPid -and $_.title -eq 'PiDesk' -and $_.className -eq 'WinUIDesktopWin32WindowClass' })
        if ($main.Count -gt 1) { throw 'Ambiguous PiDesk main window.' }
        if ($main.Count -eq 1) { $script:UiRun.mainHwnd = [string]$main[0].hwnd; return $true }
        $false
    } 15000
    Wait-UiIdle 30000
    $script:UiRun.project = Get-UIValue ProjectPathText
    $script:UiRun.backend = Get-UIValue BackendCombo
    $script:UiRun.model = Get-UIValue ModelCombo
    if ($ExpectedProject -and $script:UiRun.project -ne [IO.Path]::GetFullPath($ExpectedProject)) { throw 'Selected project differs from the declared test project.' }
    if ($script:UiRun.backend -ne 'Windows') { throw 'Suite must start on the Windows backend.' }
    if ($Fixture -and $script:UiRun.model -notlike 'Deterministic fixture*') { throw 'Expected deterministic RPC fixture; refusing interaction with a real provider.' }
    if (-not $Fixture -and ($script:UiRun.model -like 'Deterministic fixture*' -or $script:UiRun.model -eq 'Model' -or [string]::IsNullOrWhiteSpace($script:UiRun.model))) { throw 'Expected a populated real model selector.' }
    $children = @(Get-UiChildren)
    if ($children.Count -ne 1) { throw 'Expected exactly one Pi child.' }
    Remember-UiChildren
    Write-Host "Activate PiDesk PID $($script:UiRun.appPid); waiting up to 30 seconds for its main window to be foreground."
    Wait-UiCondition 'PiDesk foreground access (activate the window manually)' {
        $windows = Invoke-WinAppChecked @('ui','list-windows','-a',"$($script:UiRun.appPid)",'--json') | ConvertFrom-Json
        @($windows | Where-Object { [string]$_.hwnd -eq $script:UiRun.mainHwnd -and $_.isForeground }).Count -eq 1
    } 30000
    Invoke-Ui @('focus','PromptBox') | Out-Null
    # Verify guarded send-input itself without changing text or submitting anything.
    Invoke-Ui @('send-keys','left','--target','PromptBox','--via','send-input') | Out-Null
    $script:UiRun.prerequisitesPassed = $true
}

function Send-UiPrompt([string]$Text) {
    if (-not $script:UiRun.prerequisitesPassed) { throw 'Prompt refused before successful prerequisites.' }
    if ($script:UiRun.promptAttempts -ge $script:UiRun.promptLimit) { throw 'Declared prompt limit exhausted.' }
    Invoke-Ui @('set-value','PromptBox',$Text) | Out-Null
    Invoke-Ui @('wait-for','SendButton','-p','IsEnabled','--value','True','-t','3000') | Out-Null
    # Count an attempt before invoking: a timeout can make acceptance ambiguous.
    $script:UiRun.promptAttempts++
    Invoke-Ui @('invoke','SendButton') | Out-Null
}

function Close-UiApp {
    if (-not $script:UiRun.mainHwnd) { throw 'Cannot close an unverified app.' }
    $process = Get-Process -Id $script:UiRun.appPid -ErrorAction Stop
    if ($process.ProcessName -ne 'PiDesk' -or $process.StartTime -ne $script:UiRun.appStartedAt) { throw 'App PID identity changed; refusing close.' }
    Remember-UiChildren
    Invoke-Ui @('invoke','Close') | Out-Null
    Wait-UiCondition 'PiDesk process exit' { -not (Get-Process -Id $script:UiRun.appPid -ErrorAction SilentlyContinue) } 15000
    Wait-UiCondition 'all observed Pi child processes to exit' {
        foreach ($child in $script:UiRun.childProcesses) {
            $process = Get-CimInstance Win32_Process -Filter "ProcessId = $($child.id)"
            if ($process -and $process.CreationDate -eq $child.created) { return $false }
        }
        $true
    } 15000
}

function Complete-UiRun {
    param([switch]$CloseApp)
    try {
        if ($CloseApp -and $script:UiRun.mainHwnd) { Test-UI 'App and observed Pi children close cleanly' { Close-UiApp } -Always }
        if ($script:WinAppCommand) { Invoke-WinAppChecked @('ui','yield') | Out-Null }
    } catch { $script:UiRun.results.Add([pscustomobject]@{name='Release UI workflow';status='FAIL';detail=$_.Exception.Message;durationMs=0}) }
    finally {
        $env:WINAPP_UI_WORKFLOW_ID = $script:UiRun.previousWorkflowId
        $script:UiRun.closeAppRequested = $CloseApp.IsPresent
        $cleanupResult = $script:UiRun.results | Where-Object name -eq 'App and observed Pi children close cleanly' | Select-Object -First 1
        $script:UiRun.cleanup = if ($cleanupResult) { $cleanupResult.status } elseif ($CloseApp) { 'No verified app to close' } else { 'Not requested; app retained' }
        $script:UiRun.finished = [DateTimeOffset]::UtcNow.ToString('o')
        $script:UiRun.passed = @($script:UiRun.results | Where-Object status -eq PASS).Count
        $script:UiRun.failed = @($script:UiRun.results | Where-Object status -eq FAIL).Count
        $script:UiRun.skipped = @($script:UiRun.results | Where-Object status -eq SKIPPED).Count
        $report = [ordered]@{}
        foreach ($key in $script:UiRun.Keys) { if ($key -ne 'previousWorkflowId') { $report[$key] = $script:UiRun[$key] } }
        foreach ($key in @('results','screenshots','diagnostics','childProcesses')) { $report[$key] = @($script:UiRun[$key].ToArray()) }
        $path = Join-Path $script:UiRun.artifactDirectory 'test-results.json'
        $report | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $path -Encoding utf8
        Write-Host "Passed: $($report.passed) | Failed: $($report.failed) | Skipped: $($report.skipped) | Results: $path"
    }
}
