<#
.SYNOPSIS
Runs a WinUI 3 project with WinApp CLI 0.7+ and the project's NuGet analyzer.

.DESCRIPTION
WinApp CLI owns input resolution, restore, build, architecture selection,
output discovery, runtime setup, package registration, and launch. This thin
wrapper forwards its arguments unchanged and enables
--debug-output by default for attached runs.

Use WinApp's `--args "<arguments>"` form for application arguments; PowerShell
consumes an unquoted `--` delimiter when it invokes another PowerShell script.

.EXAMPLE
.\BuildAndRun.ps1
.\BuildAndRun.ps1 MyApp.csproj -c Release --arch arm64
.\BuildAndRun.ps1 . --detach --json
.\BuildAndRun.ps1 . --symbols
#>

#requires -Version 7.0

$ErrorActionPreference = 'Stop'
$minimumWinAppVersion = [version]'0.7.0'
$arguments = @($args)

$winapp = Get-Command winapp -ErrorAction SilentlyContinue
if (-not $winapp) {
    Write-Error "WinApp CLI 0.7 or later is required. Run /winui-setup, then retry."
    exit 1
}

$installedWinAppVersion = $null
foreach ($line in @(& winapp --version 2>$null)) {
    $match = [regex]::Match(
        [string]$line,
        '^\s*v?(?<version>\d+\.\d+\.\d+)(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?\s*$'
    )
    if ($match.Success) {
        $installedWinAppVersion = [version]$match.Groups['version'].Value
    }
}
if (-not $installedWinAppVersion) {
    Write-Error "Could not determine the WinApp CLI version. Run /winui-setup, then retry."
    exit 1
}
if ($installedWinAppVersion -lt $minimumWinAppVersion) {
    Write-Error "WinApp CLI $minimumWinAppVersion or later is required; found $installedWinAppVersion. Run /winui-setup to upgrade."
    exit 1
}

$valueOptions = @(
    '--manifest', '--output-appx-directory', '--args', '--exe', '--executable',
    '-c', '--configuration', '--arch', '-r', '--runtime', '-f', '--framework',
    '-p', '--property', '--project'
)
$debugSpecified = $false
$jsonOutput = $false
$noLaunch = $false
$detach = $false

function Resolve-BooleanOption {
    param(
        [System.Text.RegularExpressions.Match]$Match,
        [ref]$Index,
        [object[]]$Tokens
    )

    if ($Match.Groups['value'].Success) {
        return $Match.Groups['value'].Value -ieq 'true'
    }
    if ($Index.Value + 1 -lt $Tokens.Count -and
        [string]$Tokens[$Index.Value + 1] -match '^(?i:true|false)$') {
        $Index.Value++
        return [string]$Tokens[$Index.Value] -ieq 'true'
    }
    return $true
}

for ($i = 0; $i -lt $arguments.Count; $i++) {
    $token = [string]$arguments[$i]

    if ($token -eq '--') {
        Write-Error 'PowerShell consumes an unquoted -- delimiter for script calls. Pass application arguments with --args "<arguments>".'
        exit 1
    }

    if ($valueOptions -icontains $token) {
        if ($i + 1 -lt $arguments.Count) {
            $i++
        }
        continue
    }

    if ($token -match '(?i)^(?:-p|--property)[:=](?<value>.*)$') {
        continue
    }

    $booleanMatch = [regex]::Match($token, '(?i)^--debug-output(?:=(?<value>true|false))?$')
    if ($booleanMatch.Success) {
        $debugSpecified = $true
        [void](Resolve-BooleanOption -Match $booleanMatch -Index ([ref]$i) -Tokens $arguments)
        continue
    }
    $booleanMatch = [regex]::Match($token, '(?i)^--json(?:=(?<value>true|false))?$')
    if ($booleanMatch.Success) {
        $jsonOutput = Resolve-BooleanOption -Match $booleanMatch -Index ([ref]$i) -Tokens $arguments
        continue
    }
    $booleanMatch = [regex]::Match($token, '(?i)^--no-launch(?:=(?<value>true|false))?$')
    if ($booleanMatch.Success) {
        $noLaunch = Resolve-BooleanOption -Match $booleanMatch -Index ([ref]$i) -Tokens $arguments
        continue
    }
    $booleanMatch = [regex]::Match($token, '(?i)^--detach(?:=(?<value>true|false))?$')
    if ($booleanMatch.Success) {
        $detach = Resolve-BooleanOption -Match $booleanMatch -Index ([ref]$i) -Tokens $arguments
    }
}

$runArgs = $arguments
if (-not $debugSpecified -and -not $jsonOutput -and -not $noLaunch -and -not $detach) {
    $runArgs += '--debug-output'
}

& winapp run @runArgs
exit $LASTEXITCODE
