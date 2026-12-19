#requires -Version 7.0
param(
    [Parameter(Mandatory)][int]$AppPid,
    [string]$ProjectPath,
    [switch]$CloseApp,
    [string]$WorkflowId = [guid]::NewGuid().ToString('N'),
    [string]$ArtifactDirectory = (Join-Path $PSScriptRoot ('artifacts/backend-ui-tests/' + [guid]::NewGuid().ToString('N')))
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
. "$PSScriptRoot/tests/ui-harness.ps1"
Initialize-UiRun 'backend-fixture' $AppPid $ArtifactDirectory $WorkflowId
try {
    Test-UI 'Prerequisites' { Test-UiPrerequisites -ExpectedProject $ProjectPath -Fixture }
    Test-UI 'Backend selector is accessible and defaults to Windows' {
        Wait-Value BackendCombo Windows
        $element = (Search-Ui BackendCombo).matches | Where-Object automationId -eq BackendCombo | Select-Object -First 1
        if ($element.name -ne 'Pi backend' -or $element.type -ne 'ComboBox') { throw 'Backend selector has unexpected accessible name or type.' }
    }
    Test-UI 'Keyboard selection confirms replacement and authoritative conversation' {
        Invoke-Ui @('send-keys','home','--target','BackendCombo','--via','send-input') | Out-Null
        Invoke-Ui @('send-keys','down','--target','BackendCombo','--via','send-input') | Out-Null
        Wait-Value BackendCombo 'Fixture WSL' 15000
        Wait-Value SessionText 'Fixture WSL fixture' 15000
        Wait-ForAutomationName 'Pi, Completed, CONFIRMED-BACKEND: Fixture WSL' 15000
        Wait-UiIdle
        Remember-UiChildren
    }
    Test-UI 'Failed replacement preserves all confirmed visible state' {
        $project = Get-UIValue ProjectPathText
        Invoke-Ui @('set-value','PromptBox','draft survives backend failure') | Out-Null
        Wait-Value PromptBox 'draft survives backend failure'
        Invoke-Ui @('invoke','BackendCombo') | Out-Null
        $item = (Search-Ui 'Unavailable WSL').matches | Where-Object { $_.type -eq 'ListItem' -and $_.name -eq 'Unavailable WSL' } | Select-Object -First 1
        if (-not $item) { throw 'Unavailable fixture backend item not found.' }
        Invoke-Ui @('click', $item.selector) | Out-Null
        Wait-Value BackendCombo 'Fixture WSL' 15000
        Wait-Value ProjectPathText $project
        Wait-Value PromptBox 'draft survives backend failure'
        Wait-ForAutomationName 'Pi, Completed, CONFIRMED-BACKEND: Fixture WSL'
        Wait-UiCondition 'visible backend error' {
            @((Search-Ui 'Pi is not available in Unavailable WSL').matches | Where-Object { -not $_.isOffscreen -and $_.name -like '*Pi is not available in Unavailable WSL*' }).Count -gt 0
        } 5000
        Wait-UiIdle
        Save-UiScreenshot 'backend-rollback'
    }
} catch {
    $script:UiRun.results.Add([pscustomobject]@{name='Suite execution';status='FAIL';detail=$_.Exception.Message;durationMs=0})
    Save-UiFailureEvidence 'Suite execution'
} finally {
    Complete-UiRun -CloseApp:$CloseApp
}
if ($script:UiRun.failed -gt 0 -or $script:UiRun.skipped -gt 0) { exit 1 }
exit 0
