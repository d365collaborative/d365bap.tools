<#
.SYNOPSIS
    Tests the -Not precedence lint rule.

.DESCRIPTION
    Checks that a negation directly before a comparison is reported, because
    it negates only the left operand. A negation around a parenthesized
    comparison, or combined with a logical operator, stays clean.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/ps1-lint/testing/Assert-Ps1RuleCase.ps1"
foreach ($itemPath in Get-Ps1RuleAnalysisScriptPath -BuildRoot $PSScriptRoot -ScriptName @(
		'Get-Ps1CommentGroup'
		'Get-Ps1HelpSection'
		'Get-Ps1Analysis'
		'Get-Ps1NotPrecedenceDiagnostic'
	)) {
	. $itemPath
}
$fixtureRoot = Initialize-Ps1RuleFixtureRoot -NamePrefix 'not-precedence-rule'
$script:caseCount = 0

function Assert-NotPrecedence {
	param(
		[string] $Label,
		[string] $Source,
		[int] $Expected = 0,
		[string[]] $ExpectedText = @(),
		[string] $Directory = 'd365bap.tools/functions',
		[string] $FileName = 'Get-Fixture.ps1'
	)
	Assert-Ps1RuleCase -FixtureRoot $fixtureRoot `
		-DiagnosticCommand 'Get-Ps1NotPrecedenceDiagnostic' `
		-Label $Label `
		-Source $Source `
		-Expected $Expected `
		-ExpectedText $ExpectedText `
		-Directory $Directory `
		-FileName $FileName
}

Assert-NotPrecedence 'Not before a like comparison is reported' @'
function Get-Fixture {
    if (-not "$statusCode" -like "2*") { 'failed' }
}
'@ -Expected 1 @('PSAvoidNotBeforeComparison', '-like', '-Not (<left> -like <right>)')

Assert-NotPrecedence 'Not before a null comparison is reported' @'
function Get-Fixture {
    if (-not $null -eq $x) { 'yes' }
}
'@ -Expected 1

Assert-NotPrecedence 'Exclamation before a case-sensitive match is reported' @'
function Get-Fixture {
    if (!$name -cmatch '^x') { 'yes' }
}
'@ -Expected 1

Assert-NotPrecedence 'Not before a type test is reported' @'
function Get-Fixture {
    if (-not $value -is [string]) { 'yes' }
}
'@ -Expected 1

Assert-NotPrecedence 'Not around a parenthesized comparison stays clean' @'
function Get-Fixture {
    if (-not ("$statusCode" -like "2*")) { 'failed' }
    if (-Not ($null -eq $x)) { 'yes' }
}
'@

Assert-NotPrecedence 'Not combined with logical operators stays clean' @'
function Get-Fixture {
    if ((-not $a) -and (-not $b)) { 'yes' }
    if (-not $a -or $b) { 'yes' }
}
'@

Assert-NotPrecedence 'Parenthesized not on the left is intentional' @'
function Get-Fixture {
    if ((-not $flag) -eq $expected) { 'yes' }
}
'@

Assert-NotPrecedence 'Build scripts are checked' @'
if (-not $path -like '*.ps1') { 'yes' }
'@ -Expected 1 -Directory 'build' -FileName 'Invoke-Fixture.ps1'

Assert-NotPrecedence 'Test files are exempt' @'
function Get-Fixture {
    if (-not $x -like 'y') { 'yes' }
}
'@ -FileName 'Get-Fixture.Tests.ps1'

Write-Output "Not precedence rule checks passed: $script:caseCount cases."
