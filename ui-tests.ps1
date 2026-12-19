#requires -Version 7.0
param(
    [Parameter(Mandatory)][int]$AppPid,
    [Parameter(Mandatory)][string]$RunManifest,
    [switch]$ApproveProviderPrompts,
    [switch]$CloseApp,
    [string]$WorkflowId = [guid]::NewGuid().ToString('N'),
    [string]$ArtifactDirectory = (Join-Path $PSScriptRoot ('artifacts/ui-tests/' + [guid]::NewGuid().ToString('N')))
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
. "$PSScriptRoot/tests/ui-harness.ps1"
Initialize-UiRun 'real-provider' $AppPid $ArtifactDirectory $WorkflowId
$script:UiRun.promptLimit = 2
$script:UiRun.providerPromptsApproved = $ApproveProviderPrompts.IsPresent
try {
    Test-UI 'Prerequisites' {
        if (-not $ApproveProviderPrompts) { throw 'Two provider prompts require explicit -ApproveProviderPrompts approval.' }
        $script:Manifest = Get-Content -LiteralPath $RunManifest -Raw | ConvertFrom-Json
        $manifest = $script:Manifest
        if ($manifest.FixturePath -or -not $manifest.Provider -or -not $manifest.Model) { throw 'Expected an isolated provider run manifest.' }
        $root = [IO.Path]::GetFullPath($manifest.RunDirectory)
        if ([IO.Path]::GetFullPath($RunManifest) -ne (Join-Path $root 'run.json') -or
            [IO.Path]::GetFullPath($manifest.ProjectPath) -ne (Join-Path $root 'project') -or
            [IO.Path]::GetFullPath($manifest.AgentDirectory) -ne (Join-Path $root 'agent')) { throw 'Manifest does not declare an isolated run layout.' }
        Test-UiPrerequisites -ExpectedProject $manifest.ProjectPath
        if (-not $script:UiRun.model.EndsWith(" · $($manifest.Provider)", [StringComparison]::Ordinal)) { throw 'Selected model provider differs from the declared provider.' }
        $child = Get-CimInstance Win32_Process | Where-Object { $_.ParentProcessId -eq $AppPid -and $_.Name -eq 'node.exe' } | Select-Object -First 1
        foreach ($argument in @('--no-session','--no-extensions','--no-mcp','--no-skills','--no-prompt-templates','--provider','--model', $manifest.Provider, $manifest.Model, (Join-Path $root 'sessions'))) {
            if (-not $child.CommandLine.Contains($argument)) { throw 'Pi child does not match the controlled provider launch.' }
        }
        $script:UiRun.provider = $manifest.Provider
        $script:UiRun.modelId = $manifest.Model
        Save-UiScreenshot 'initial'
    }
    Test-UI 'Project and model selectors are available' {
        Invoke-Ui @('wait-for','FolderButton','-t','3000') | Out-Null
        if ([string]::IsNullOrWhiteSpace((Get-UIValue ModelCombo)) -or [string]::IsNullOrWhiteSpace((Get-UIValue ThinkingCombo))) { throw 'Model or thinking selection is empty.' }
    }
    Test-UI 'Rapid thinking selection keeps the latest choice' {
        Invoke-Ui @('send-keys','home','--target','ThinkingCombo','--via','send-input') | Out-Null
        $first = Get-UIValue ThinkingCombo
        Invoke-Ui @('send-keys','end','--target','ThinkingCombo','--via','send-input') | Out-Null
        Wait-UiCondition 'latest thinking choice' {
            $latest = Get-UIValue ThinkingCombo
            -not [string]::IsNullOrWhiteSpace($latest) -and $latest -ne $first
        }
        Invoke-Ui @('send-keys','home','--target','ThinkingCombo','--via','send-input') | Out-Null
        Wait-UiIdle
    }
    Test-UI 'Submit arithmetic prompt' { Send-UiPrompt 'Reply with only the result of 73+19.' }
    Test-UI 'Arithmetic prompt is accepted' { Wait-ForAutomationName 'You, Accepted, Reply with only the result of 73+19.' 10000 }
    Test-UI 'Completed provider answer and role state are visible' {
        Wait-ForAutomationName 'Pi, Completed, 92' 90000
        $answer = (Search-Ui 'Pi, Completed, 92').matches | Where-Object { $_.type -eq 'ListItem' -and $_.name -eq 'Pi, Completed, 92' }
        if (-not $answer) { throw 'Completed answer is not exposed as a conversation item.' }
        Save-UiScreenshot 'provider-response'
    }
    Test-UI 'Agent settles and usage updates' {
        Wait-UiIdle
        Wait-UiCondition 'nonempty session usage' {
            $value = Get-UIValue UsageText
            -not [string]::IsNullOrWhiteSpace($value) -and $value -ne 'No usage yet'
        }
    }
    Test-UI 'New session replaces confirmed conversation' {
        $oldSession = Get-UIValue SessionText
        Invoke-Ui @('invoke','NewSessionButton') | Out-Null
        Wait-UiCondition 'new session identity' { (Get-UIValue SessionText) -ne $oldSession } 15000
        Wait-ForAutomationName 'Pi, Completed, 92' 15000 -Gone
        Wait-UiIdle
        Save-UiScreenshot 'new-session'
    }
    Test-UI 'Submit abortable prompt' { Send-UiPrompt 'Run the PowerShell command Start-Sleep -Seconds 15. Do not skip it. Then reply done.' }
    Test-UI 'Abortable run is active before Stop' {
        Invoke-Ui @('wait-for','StopButton','-p','IsEnabled','--value','True','-t','30000') | Out-Null
        Save-UiScreenshot 'before-abort'
    }
    Test-UI 'Abort restores idle controls' {
        Invoke-Ui @('invoke','StopButton') | Out-Null
        Wait-UiIdle 30000
        Save-UiScreenshot 'provider-abort'
    }
    Test-UI 'Project replacement starts a new usable process' {
        $oldChildren = @(Get-UiChildren)
        Remember-UiChildren
        Invoke-Ui @('invoke','FolderButton') | Out-Null
        $pickerHwnd = $null
        Wait-UiCondition 'owned folder picker' {
            $windows = Invoke-WinAppChecked @('ui','list-windows','--json') | ConvertFrom-Json
            $pickers = @($windows | Where-Object { $_.processName -eq 'PickerHost' -and $_.title -eq 'Select Folder' -and [string]$_.ownerHwnd -eq $script:UiRun.mainHwnd })
            if ($pickers.Count -gt 1) { throw 'Multiple owned folder pickers.' }
            if ($pickers.Count -eq 1) { $script:PickerHwnd = [string]$pickers[0].hwnd; return $true }
            $false
        }
        $pickerHwnd = $script:PickerHwnd
        Invoke-Ui @('set-value','1152',$script:Manifest.ProjectPath) -Window $pickerHwnd | Out-Null
        Invoke-Ui @('invoke','Use this project') -Window $pickerHwnd | Out-Null
        Wait-UiCondition 'new Pi process after replacement' {
            $newChildren = @(Get-UiChildren)
            $newChildren.Count -eq 1 -and $newChildren[0].id -notin $oldChildren.id
        } 30000
        Remember-UiChildren
        Wait-Value ProjectPathText $script:Manifest.ProjectPath
        Wait-UiIdle 30000
    }
    Test-UI 'Interactive app controls have AutomationIds' {
        $controls = @(Get-InspectedElements | Where-Object {
            $_.type -match 'Button|Edit|ComboBox' -and -not $_.isOffscreen -and
            $_.name -notmatch 'Minimize|Maximize|Minimise|Maximise|Close|System'
        })
        if (-not $controls.Count -or ($controls | Where-Object { -not $_.automationId })) { throw 'Empty control audit or app control missing AutomationId.' }
    } -Independent
} catch {
    $script:UiRun.results.Add([pscustomobject]@{name='Suite execution';status='FAIL';detail=$_.Exception.Message;durationMs=0})
    Save-UiFailureEvidence 'Suite execution'
} finally {
    Complete-UiRun -CloseApp:$CloseApp
}
if ($script:UiRun.failed -gt 0 -or $script:UiRun.skipped -gt 0) { exit 1 }
exit 0
