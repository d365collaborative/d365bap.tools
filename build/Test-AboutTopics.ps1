<#
.SYNOPSIS
    Tests the about topic generator.

.DESCRIPTION
    Runs the generator against a fixture topic tree and checks the parent,
    child and command index. Then generates the repository topics and checks
    that every topic source produces one file.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$repositoryRoot = Split-Path $PSScriptRoot -Parent
$generatorPath = Join-Path $PSScriptRoot 'generate-about-topics.ps1'

function New-TopicFixture {
	param(
		[string] $Root,
		[string] $Name,
		[string] $Topic,
		[string] $Parent
	)

	$folder = Join-Path $Root 'wiki/topics'
	$null = New-Item -ItemType Directory -Path $folder -Force
	$header = "<!--`ntopic: $Topic`n"
	if ($Parent) { $header += "parent: $Parent`n" }
	$header += "keywords: $($Topic.ToLowerInvariant())`n-->`n`n# $Name`n`nThe $Name topic.`n"
	[IO.File]::WriteAllText((Join-Path $folder "$Name.md"), $header.Replace("`r`n", "`n"))
}

function New-FunctionFixture {
	param(
		[string] $Root,
		[string] $Name,
		[string] $Topic
	)

	$folder = Join-Path $Root 'd365bap.tools/functions'
	$null = New-Item -ItemType Directory -Path $folder -Force
	$source = @"
function $Name {
<#
.SYNOPSIS
    Runs $Name.

.LINK
    about_$Topic
#>
    [CmdletBinding()]
    param()
}
"@
	[IO.File]::WriteAllText((Join-Path $folder "$Name.ps1"), $source.Replace("`r`n", "`n"))
}

$fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ('about-topics-' + [guid]::NewGuid().ToString('N'))
$outputRoot = Join-Path $fixtureRoot 'output'
$null = New-Item -ItemType Directory -Path $fixtureRoot -Force

New-TopicFixture -Root $fixtureRoot -Name 'Root' -Topic 'd365bap.tools'
New-TopicFixture -Root $fixtureRoot -Name 'Child' -Topic 'd365bap.tools.Ppe' -Parent 'd365bap.tools'
New-TopicFixture -Root $fixtureRoot -Name 'Grand' -Topic 'd365bap.tools.Ppe.LinkData' -Parent 'd365bap.tools.Ppe'
New-FunctionFixture -Root $fixtureRoot -Name 'Get-ChildData' -Topic 'd365bap.tools.Ppe'
New-FunctionFixture -Root $fixtureRoot -Name 'Get-GrandData' -Topic 'd365bap.tools.Ppe.LinkData'

& $generatorPath `
	-SourceFolder (Join-Path $fixtureRoot 'wiki/topics') `
	-OutputFolder $outputRoot `
	-FunctionsFolder (Join-Path $fixtureRoot 'd365bap.tools/functions')

$colOutput = @(Get-ChildItem -LiteralPath $outputRoot -Filter 'about_*.help.txt' -File)
if ($colOutput.Count -ne 3) {
	throw "Fixture: expected 3 generated topics, got $($colOutput.Count)."
}

$rootText = Get-Content -LiteralPath (Join-Path $outputRoot 'about_d365bap.tools.help.txt') -Raw
$childText = Get-Content -LiteralPath (Join-Path $outputRoot 'about_d365bap.tools.Ppe.help.txt') -Raw
$grandText = Get-Content -LiteralPath (Join-Path $outputRoot 'about_d365bap.tools.Ppe.LinkData.help.txt') -Raw

if ($rootText -notmatch 'about_d365bap\.tools\.Ppe') { throw 'Fixture: the root must list its child topic.' }
if ($rootText -match 'about_d365bap\.tools\.Ppe\.LinkData') { throw 'Fixture: the root must list direct children only.' }
if ($childText -notmatch 'about_d365bap\.tools\b') { throw 'Fixture: the child must list its parent topic.' }
if ($childText -notmatch 'about_d365bap\.tools\.Ppe\.LinkData') { throw 'Fixture: the child must list its child topic.' }
if ($grandText -notmatch 'about_d365bap\.tools\.Ppe\b') { throw 'Fixture: the grandchild must list its parent topic.' }
if ($childText -notmatch 'Get-ChildData') { throw 'Fixture: the child topic must list its linked command.' }
if ($grandText -notmatch 'Get-GrandData') { throw 'Fixture: the grandchild topic must list its linked command.' }
if ($rootText -match 'Get-ChildData') { throw 'Fixture: a command must appear only in its linked topic.' }

# A parent cycle must stop generation.
$cycleRoot = Join-Path ([IO.Path]::GetTempPath()) ('about-topics-cycle-' + [guid]::NewGuid().ToString('N'))
New-TopicFixture -Root $cycleRoot -Name 'A' -Topic 'd365bap.tools.A' -Parent 'd365bap.tools.B'
New-TopicFixture -Root $cycleRoot -Name 'B' -Topic 'd365bap.tools.B' -Parent 'd365bap.tools.A'
$cycleThrew = $false
try {
	& $generatorPath -SourceFolder (Join-Path $cycleRoot 'wiki/topics') -OutputFolder (Join-Path $cycleRoot 'output')
}
catch {
	$cycleThrew = $true
}
if (-not $cycleThrew) { throw 'Fixture: expected a parent cycle to stop generation.' }

# The repository topics must all generate within the line budget.
$repositoryOutput = Join-Path ([IO.Path]::GetTempPath()) ('about-topics-repo-' + [guid]::NewGuid().ToString('N'))
& $generatorPath -OutputFolder $repositoryOutput

$sourceCount = @(Get-ChildItem -LiteralPath (Join-Path $repositoryRoot 'wiki/topics') -Filter '*.md' -File).Count
$generatedCount = @(Get-ChildItem -LiteralPath $repositoryOutput -Filter 'about_*.help.txt' -File).Count
if ($sourceCount -ne $generatedCount) {
	throw "Repository: $sourceCount topic sources produced $generatedCount files."
}

Write-Output "About topic checks passed: fixture tree, cycle guard, $generatedCount repository topics."
