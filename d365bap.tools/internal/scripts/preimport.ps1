<#
    .SYNOPSIS
        Lists files loaded before the module functions.

    .DESCRIPTION
        Every path listed here is dot-sourced by the importer before the functions. Only paths are listed.
#>
[CmdletBinding()]
param()

$moduleRoot = Split-Path (Split-Path $PSScriptRoot)

"$moduleRoot\internal\scripts\parallel-guard.ps1"

"$moduleRoot\internal\scripts\strings.ps1"
