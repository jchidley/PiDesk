#requires -Version 7.0
param(
    [Parameter(Mandatory)][int]$AppPid,
    [string]$ProjectPath,
    [switch]$CloseApp,
    [string]$WorkflowId = [guid]::NewGuid().ToString('N'),
    [string]$ArtifactDirectory = (Join-Path $PSScriptRoot ("artifacts/milestone1-ui-tests/" + [guid]::NewGuid().ToString('N')))
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
. "$PSScriptRoot/tests/ui-harness.ps1"
Initialize-UiRun 'activity-fixture' $AppPid $ArtifactDirectory $WorkflowId
$script:UiRun.promptLimit = 2
try {
    Test-UI 'Prerequisites' { Test-UiPrerequisites -ExpectedProject $ProjectPath -Fixture }
    Test-UI 'Safe Markdown renders links and local paths as literal text' {
        $text = Get-UIValue Content-restored-1
        if ($text -notmatch 'external \(https://example\.invalid/path\)') { throw "External link policy was not rendered: $text" }
        if ($text -notmatch 'local \(C:\\\\private') { throw "Local path policy was not rendered: $text" }
    } -Independent
    Test-UI 'Safe Markdown does not load images or interpret raw HTML' {
        $text = Get-UIValue Content-restored-1
        if ($text -notmatch '\[Image: remote\]') { throw 'Image placeholder is missing.' }
        if ($text -match 'image\.png') { throw 'Image destination was exposed or loaded instead of using the placeholder.' }
        if ($text -notmatch '<img src="https://example\.invalid/tracker\.png">') { throw 'Raw HTML was not retained literally.' }
    } -Independent
    Test-UI 'Safe Markdown retains code blocks and unsupported syntax' {
        $text = Get-UIValue Content-restored-1
        if ($text -notmatch 'Write-Output SAFE-CODE') { throw 'Fenced code content is missing.' }
        if ($text -notmatch '~~unsupported~~') { throw 'Unsupported syntax was not retained.' }
    } -Independent

    Test-UI 'Submit deterministic activity' { Send-UiPrompt 'run deterministic activity' }

    Test-UI 'Thinking streams and completes' {
        Wait-ForAutomationName 'Thinking, Completed, Inspecting deterministic fixture' 5000
    }
    Test-UI 'Read tool exposes streaming update before final result' {
        Wait-ForAutomationName 'read, Running, STREAMING-CHECKPOINT' 5000
        Wait-ForAutomationName 'read, Completed, READ-FINAL-SUCCESS' 7000
    }
    Test-UI 'Edit diff is first-class activity' {
        Wait-ForAutomationName 'edit diff, Completed, -before +after' 5000
    }
    Test-UI 'Failed tool exposes bounded diagnostic state' {
        Wait-ForAutomationName 'bash, Failed, BUILD-FINAL-ERROR' 5000
    }
    Test-UI 'First activity run settles' { Wait-UiIdle 5000 }

    Test-UI 'Thinking expands and collapses by keyboard' {
        Invoke-Ui @('send-keys', 'enter', '--target', 'Expander-activity-2', '--via', 'send-input') | Out-Null
        Invoke-Ui @('wait-for', 'Expander-activity-2', '-p', 'ExpandCollapseState', '--value', 'Expanded', '-t', '3000') | Out-Null
        Invoke-Ui @('send-keys', 'enter', '--target', 'Expander-activity-2', '--via', 'send-input') | Out-Null
        Invoke-Ui @('wait-for', 'Expander-activity-2', '-p', 'ExpandCollapseState', '--value', 'Collapsed', '-t', '3000') | Out-Null
    }
    Test-UI 'Tool expands by keyboard and exposes validated arguments' {
        Invoke-Ui @('send-keys', 'enter', '--target', 'Expander-call-read', '--via', 'send-input') | Out-Null
        Invoke-Ui @('wait-for', 'Expander-call-read', '-p', 'ExpandCollapseState', '--value', 'Expanded', '-t', '3000') | Out-Null
        $arguments = Get-UIValue Arguments-call-read
        if ($arguments -notmatch '"path":"fixture\.txt"') { throw "Validated arguments missing: $arguments" }
    }
    Test-UI 'Expanded tool output supports keyboard copy' {
        Set-Clipboard -Value 'clipboard-sentinel'
        Invoke-Ui @('send-keys', 'ctrl+a ctrl+c', '--target', 'Detail-call-read', '--via', 'send-input') | Out-Null
        Start-Sleep -Milliseconds 300
        $copied = Get-Clipboard -Raw
        if ($copied.Trim() -ne 'READ-FINAL-SUCCESS') { throw "Unexpected copied tool output: $copied" }
    }

    Test-UI 'Role tool state and content automation names are bounded' {
        $elements = Get-InspectedElements
        $items = @($elements | Where-Object { $_.type -eq 'ListItem' -and $_.name -match 'Accepted|Completed|Failed|Running|Streaming|Pending' })
        if ($items.Count -lt 7) { throw "Expected activity list items, found $($items.Count)." }
        foreach ($item in $items) {
            if ([string]::IsNullOrWhiteSpace($item.name) -or $item.name.Length -gt 190) {
                throw "Unbounded or empty automation name: '$($item.name)'"
            }
            if ($item.name -notmatch 'Accepted|Completed|Failed|Running|Streaming|Pending') {
                throw "Automation name lacks state: '$($item.name)'"
            }
        }
    }

    Test-UI 'Submit large deterministic output' { Send-UiPrompt 'run large deterministic output' }
    Test-UI 'Ten-thousand-line streaming update remains collapsed and operable' {
        $deadline = (Get-Date).AddSeconds(10)
        $largeItem = $null
        while (-not $largeItem -and (Get-Date) -lt $deadline) {
            $matches = (Search-Ui Item-call-large).matches
            $largeItem = $matches | Where-Object { $_.automationId -eq 'Item-call-large' -and $_.name -like 'bash, Running, large line 1 large line 2*' } | Select-Object -First 1
            if (-not $largeItem) { Start-Sleep -Milliseconds 250 }
        }
        if (-not $largeItem) { throw 'The streaming large-output card did not become operable within 10 seconds.' }
        $elements = Get-InspectedElements Item-call-large
        $textControls = @($elements | Where-Object { $_.type -match 'Text|Document' })
        if ($textControls.Count -gt 4) { throw "Collapsed large output created $($textControls.Count) text controls." }
    }
    Test-UI 'Stop remains responsive during large output' {
        $started = Get-Date
        Invoke-Ui @('invoke', 'StopButton') | Out-Null
        Wait-UiIdle 5000
        $elapsed = ((Get-Date) - $started).TotalSeconds
        if ($elapsed -gt 5) { throw "Stop took $([math]::Round($elapsed, 2)) seconds." }
    }
    Test-UI 'Complete ten-thousand-line output remains available in one control' {
        Invoke-Ui @('send-keys', 'enter', '--target', 'Expander-call-large', '--via', 'send-input') | Out-Null
        Invoke-Ui @('wait-for', 'Detail-call-large', '-t', '10000') | Out-Null
        $text = Get-UIValue Detail-call-large
        if ($text -notmatch 'large line 10000$') { throw 'The complete large output is not available after expansion.' }
        $elements = Get-InspectedElements Item-call-large
        $detailControls = @($elements | Where-Object { $_.automationId -eq 'Detail-call-large' })
        if ($detailControls.Count -ne 1) { throw "Expected one complete output control, found $($detailControls.Count)." }
    }


    Test-UI 'Activity screenshot' { Save-UiScreenshot 'activity' } -Independent
} catch {
    $script:UiRun.results.Add([pscustomobject]@{name='Suite execution';status='FAIL';detail=$_.Exception.Message;durationMs=0})
    Save-UiFailureEvidence 'Suite execution'
} finally {
    Complete-UiRun -CloseApp:$CloseApp
}
if ($script:UiRun.failed -gt 0 -or $script:UiRun.skipped -gt 0) { exit 1 }
exit 0
