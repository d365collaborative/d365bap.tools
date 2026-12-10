<#
.SYNOPSIS
    Tests the help topic lint rule.

.DESCRIPTION
    Parses fixture functions and checks that a public function links exactly
    one existing about_ topic, that the topic parent chain is sound, and that
    the PSHelpTopic baseline only covers known debt.

.PARAMETER UpdateBaseline
    Rewrites the PSHelpTopic baseline. Use it only after fixing a violation.
#>
[CmdletBinding()]
param(
	[switch] $UpdateBaseline
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/ps1-lint/testing/Assert-Ps1RuleCase.ps1"
foreach ($itemPath in Get-Ps1RuleAnalysisScriptPath -BuildRoot $PSScriptRoot -ScriptName @(
		'Get-Ps1CommentGroup'
		'Get-Ps1HelpSection'
		'Get-Ps1Analysis'
		'Get-Ps1HelpDiagnostic'
		'Get-Ps1HelpTopicDiagnostic'
	)) {
	. $itemPath
}
$fixtureRoot = Initialize-Ps1RuleFixtureRoot -NamePrefix 'help-topic-rule'
$script:caseCount = 0
$script:topicIndex = 0

function Add-TopicSource {
	param(
		[string] $Root,
		[string] $Topic,
		[string] $Parent
	)

	$script:topicIndex++
	$folder = Join-Path $Root 'wiki/topics'
	$null = New-Item -ItemType Directory -Path $folder -Force
	$header = "<!--`ntopic: $Topic`n"
	if ($Parent) { $header += "parent: $Parent`n" }
	$header += "keywords: fixture`n-->`n`n# Fixture`n`nFixture topic.`n"
	[IO.File]::WriteAllText((Join-Path $folder "Topic$($script:topicIndex).md"), $header.Replace("`r`n", "`n"))
}

function Assert-Topic {
	param(
		[string] $Label,
		[string] $Source,
		[int] $Expected = 0,
		[string[]] $ExpectedText = @(),
		[string] $Root = $fixtureRoot,
		[string] $Directory = 'd365bap.tools/functions'
	)

	Assert-Ps1RuleCase -FixtureRoot $Root `
		-DiagnosticCommand 'Get-Ps1HelpTopicDiagnostic' `
		-Label $Label `
		-Source $Source `
		-Expected $Expected `
		-ExpectedText $ExpectedText `
		-Directory $Directory
}

Add-TopicSource -Root $fixtureRoot -Topic 'd365bap.tools'
Add-TopicSource -Root $fixtureRoot -Topic 'd365bap.tools.Ppe' -Parent 'd365bap.tools'
Add-TopicSource -Root $fixtureRoot -Topic 'd365bap.tools.Ppe.LinkData' -Parent 'd365bap.tools.Ppe'

Assert-Topic 'Missing topic link' @'
function Get-Fixture {
<#
.SYNOPSIS
    Gets a fixture.
#>
    [CmdletBinding()]
    param()
}
'@ 1 @('must link one about_ topic')

Assert-Topic 'Valid namespace topic' @'
function Get-Fixture {
<#
.SYNOPSIS
    Gets a fixture.

.LINK
    about_d365bap.tools.Ppe
#>
    [CmdletBinding()]
    param()
}
'@

Assert-Topic 'Valid nested topic' @'
function Get-Fixture {
<#
.SYNOPSIS
    Gets a fixture.

.LINK
    about_d365bap.tools.Ppe.LinkData
#>
    [CmdletBinding()]
    param()
}
'@

Assert-Topic 'Unknown topic' @'
function Get-Fixture {
<#
.SYNOPSIS
    Gets a fixture.

.LINK
    about_d365bap.tools.Missing
#>
    [CmdletBinding()]
    param()
}
'@ 1 @('links unknown topic about_d365bap.tools.Missing')

Assert-Topic 'Two primary topics' @'
function Get-Fixture {
<#
.SYNOPSIS
    Gets a fixture.

.LINK
    about_d365bap.tools.Ppe

.LINK
    about_d365bap.tools.Ppe.LinkData
#>
    [CmdletBinding()]
    param()
}
'@ 1 @('more than one about_ topic')

Assert-Topic 'Duplicate topic' @'
function Get-Fixture {
<#
.SYNOPSIS
    Gets a fixture.

.LINK
    about_d365bap.tools.Ppe

.LINK
    about_d365bap.tools.Ppe
#>
    [CmdletBinding()]
    param()
}
'@ 1 @('more than once')

Assert-Topic 'Internal functions are not topic-checked' @'
function Get-Fixture {
<#
.SYNOPSIS
    Gets a fixture.
#>
    [CmdletBinding()]
    param()
}
'@ 0 @() -Directory 'd365bap.tools/internal/functions'

$cycleRoot = Initialize-Ps1RuleFixtureRoot -NamePrefix 'help-topic-cycle'
Add-TopicSource -Root $cycleRoot -Topic 'd365bap.tools.A' -Parent 'd365bap.tools.B'
Add-TopicSource -Root $cycleRoot -Topic 'd365bap.tools.B' -Parent 'd365bap.tools.A'
Assert-Topic 'Parent cycle' @'
function Get-Fixture {
<#
.SYNOPSIS
    Gets a fixture.

.LINK
    about_d365bap.tools.A
#>
    [CmdletBinding()]
    param()
}
'@ 1 @('has a parent cycle') -Root $cycleRoot

$orphanRoot = Initialize-Ps1RuleFixtureRoot -NamePrefix 'help-topic-orphan'
Add-TopicSource -Root $orphanRoot -Topic 'd365bap.tools.A' -Parent 'd365bap.tools.Missing'
Assert-Topic 'Unknown parent' @'
function Get-Fixture {
<#
.SYNOPSIS
    Gets a fixture.

.LINK
    about_d365bap.tools.A
#>
    [CmdletBinding()]
    param()
}
'@ 1 @("has unknown parent 'd365bap.tools.Missing'") -Root $orphanRoot

# The baseline excuses its listed file, and -IgnoreBaseline still reports it.
$baselineRoot = Initialize-Ps1RuleFixtureRoot -NamePrefix 'help-topic-baseline'
Add-TopicSource -Root $baselineRoot -Topic 'd365bap.tools'
$baselineFunctionFolder = Join-Path $baselineRoot 'd365bap.tools/functions'
$null = New-Item -ItemType Directory -Path $baselineFunctionFolder -Force
$baselineFunctionPath = Join-Path $baselineFunctionFolder 'Get-Fixture.ps1'
[IO.File]::WriteAllText($baselineFunctionPath, (@'
function Get-Fixture {
<#
.SYNOPSIS
    Gets a fixture.
#>
    [CmdletBinding()]
    param()
}
'@).Replace("`r`n", "`n"))
$baselineFolder = Join-Path $baselineRoot 'build/ps1-lint/baselines'
$null = New-Item -ItemType Directory -Path $baselineFolder -Force
[IO.File]::WriteAllText((Join-Path $baselineFolder 'PSHelpTopic.txt'), "# Baseline.`nGet-Fixture.ps1`n")
$baselineAnalysis = Get-Ps1Analysis -Path $baselineFunctionPath
if (@(Get-Ps1HelpTopicDiagnostic -Analysis $baselineAnalysis).Count -ne 0) {
	throw 'Baseline: expected the listed file to be excused.'
}
if (@(Get-Ps1HelpTopicDiagnostic -Analysis $baselineAnalysis -IgnoreBaseline).Count -ne 1) {
	throw 'Baseline: expected -IgnoreBaseline to report the listed file.'
}
$script:caseCount++

# Ratchet: the baseline must equal the current violations exactly. A new
# violation must be fixed, not accepted; a fixed one must leave the baseline.
$repositoryRoot = Split-Path $PSScriptRoot -Parent
$baselinePath = Join-Path $repositoryRoot 'build/ps1-lint/baselines/PSHelpTopic.txt'
$colCurrent = [System.Collections.Generic.List[string]]::new()
foreach ($itemFile in @(Get-ChildItem -LiteralPath (Join-Path $repositoryRoot 'd365bap.tools/functions') -Filter '*.ps1' -File | Sort-Object Name)) {
	$itemAnalysis = Get-Ps1Analysis -Path $itemFile.FullName
	if (@(Get-Ps1HelpTopicDiagnostic -Analysis $itemAnalysis -IgnoreBaseline).Count -gt 0) {
		$colCurrent.Add($itemFile.Name)
	}
}

if ($UpdateBaseline) {
	$null = New-Item -ItemType Directory -Path (Split-Path $baselinePath -Parent) -Force
	$content = @(
		'# PSHelpTopic baseline. One public function file per line.'
		'# This list may only shrink: link the function to a topic, then remove its line.'
	) + @($colCurrent | Sort-Object)
	[IO.File]::WriteAllText($baselinePath, (($content -join "`n") + "`n"))
	Write-Output "Updated $baselinePath with $($colCurrent.Count) entries."
	return
}

$colBaseline = @(Get-Content -LiteralPath $baselinePath |
	Where-Object { $_ -notmatch '^\s*#' -and -not [string]::IsNullOrWhiteSpace($_) } |
	ForEach-Object { $_.Trim() })

$colAdded = @($colCurrent | Where-Object { $_ -notin $colBaseline })
$colStale = @($colBaseline | Where-Object { $_ -notin $colCurrent })
if ($colAdded.Count -gt 0) {
	throw "New PSHelpTopic violations. Link the function to a topic; do not extend the baseline: $($colAdded -join ', ')"
}
if ($colStale.Count -gt 0) {
	throw "Stale PSHelpTopic baseline entries. Remove them: $($colStale -join ', ')"
}

Write-Output "Help topic rule checks passed: $script:caseCount cases, $($colCurrent.Count) baselined files."
