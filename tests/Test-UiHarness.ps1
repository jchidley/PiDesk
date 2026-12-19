#requires -Version 7.0
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
. "$PSScriptRoot/ui-harness.ps1"
$root = Join-Path $env:TEMP ('pidesk-harness-tests-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
$script:Checks = 0
function Assert-True([bool]$Condition, [string]$Message) { if (-not $Condition) { throw $Message }; $script:Checks++ }
function Assert-Throws([scriptblock]$Action, [string]$Message) {
    $threw = $false
    try { & $Action | Out-Null } catch { $threw = $true }
    Assert-True $threw $Message
}
function Mock-WinApp {
    $global:LASTEXITCODE = $script:MockCode
    $script:MockOutput
}
# These are helper-level substitutes, not application-runtime evidence.
function Save-UiFailureEvidence { param([string]$Name) }
$previous = $env:WINAPP_UI_WORKFLOW_ID
try {
    Initialize-UiRun 'harness-regression' 123 (Join-Path $root 'first') 'harness-test'
    $script:WinAppCommand = 'Mock-WinApp'
    $script:MockCode = 1
    $script:MockOutput = '{"matchCount":0,"hasMore":false,"matches":[]}'
    $empty = Invoke-WinAppChecked @('ui','search','missing','--json') -AllowEmptySearch
    Assert-True ($empty.matchCount -eq 0) 'Explicit empty search should be permitted.'
    $script:MockCode = 7
    Assert-Throws { Invoke-WinAppChecked @('ui','search','missing') -AllowEmptySearch } 'Other exit codes must fail even for an empty search.'
    $script:MockCode = 1
    $script:MockOutput = '{"matchCount":0,"matches":[],"error":{"message":"No window"}}'
    Assert-Throws { Invoke-WinAppChecked @('ui','search','missing') -AllowEmptySearch } 'An error envelope must not be treated as an empty match.'
    $script:MockOutput = '{"matchCount":1,"matches":[]}'
    Assert-Throws { Invoke-WinAppChecked @('ui','search','missing') -AllowEmptySearch } 'Inconsistent search output must fail.'
    $script:MockOutput = '{"matchCount":0}'
    Assert-Throws { Invoke-WinAppChecked @('ui','search','missing') -AllowEmptySearch } 'Missing matches array must fail.'
    $script:MockCode = $null
    $script:MockOutput = '{}'
    Assert-Throws { Invoke-WinAppChecked @('ui','inspect') } 'Missing native exit status must fail.'
    $script:MockCode = 0
    $script:MockOutput = 'not JSON'
    Assert-Throws { Invoke-WinAppChecked @('ui','search','missing') -AllowEmptySearch } 'Malformed JSON must fail.'
    $script:Effects = 0
    Test-UI 'Prerequisites' { $script:UiRun.prerequisitesPassed = $true }
    Test-UI 'Submission failed' { throw 'Synthetic acceptance failure' }
    Test-UI 'Dependent prompt' { $script:Effects++; Send-UiPrompt 'must not send' }
    Test-UI 'Another dependent step' { $script:Effects++ }
    Test-UI 'Independent audit' { $script:Effects++ } -Independent
    Assert-True ($script:Effects -eq 1) 'Only independent work may execute after a workflow failure.'
    Assert-True ($script:UiRun.promptAttempts -eq 0) 'Failure must not cause a second prompt.'
    Assert-True (@($script:UiRun.results | Where-Object status -eq SKIPPED).Count -eq 2) 'Dependent failures must produce explicit skipped results.'
    $script:UiRun.promptLimit = 0
    Assert-Throws { Send-UiPrompt 'over limit' } 'Prompt budget must be checked before CLI access.'
    $script:MockCode = 0; $script:MockOutput = ''
    Complete-UiRun
    $report = Get-Content (Join-Path $root 'first/test-results.json') -Raw | ConvertFrom-Json
    Assert-True ($report.failed -eq 1 -and $report.skipped -eq 2 -and $report.passed -eq 2) 'Report counts must include failures and skips accurately.'
    Assert-True ($env:WINAPP_UI_WORKFLOW_ID -eq $previous) 'Workflow environment must be restored.'
    Assert-Throws { Initialize-UiRun 'collision' 123 (Join-Path $root 'first') 'other' } 'Existing evidence must never be overwritten.'
    Initialize-UiRun 'prerequisite-regression' 123 (Join-Path $root 'second') 'harness-test-2'
    Test-UI 'Prerequisites' { $script:UiRun.prerequisitesPassed = $true; throw 'late prerequisite failure' }
    Test-UI 'Independent but unsafe interaction' { $script:Effects++ } -Independent
    Assert-True (-not $script:UiRun.prerequisitesPassed) 'Partial prerequisite success must be revoked on failure.'
    Assert-True ($script:UiRun.results[1].status -eq 'SKIPPED') 'Even independent UI work must skip after prerequisite failure.'
    $script:WinAppCommand = $null
    Complete-UiRun
    Assert-True (Test-Path (Join-Path $root 'second/test-results.json')) 'Prerequisite failures must still produce reports.'
    Write-Host "PASS: $script:Checks harness regression assertions. No desktop or provider operations."
} finally {
    $env:WINAPP_UI_WORKFLOW_ID = $previous
    Remove-Item -LiteralPath $root -Recurse -Force
}
