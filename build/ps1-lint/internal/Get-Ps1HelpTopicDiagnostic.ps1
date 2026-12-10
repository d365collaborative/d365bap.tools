function Get-Ps1TopicSourceFolder {
	param([string] $Path)

	$directory = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($Path))
	while (-not [string]::IsNullOrEmpty($directory)) {
		$candidate = Join-Path `
			-Path $directory `
			-ChildPath 'wiki/topics'
		if (Test-Path `
				-LiteralPath $candidate `
				-PathType Container) { $candidate; return }
		$directory = [IO.Path]::GetDirectoryName($directory)
	}
}

function Get-Ps1HelpTopicParentMap {
	param([string] $Path)

	$sourceFolder = Get-Ps1TopicSourceFolder -Path $Path
	if ($null -eq $sourceFolder) { return }

	$hashParentByTopic = @{}
	$colSource = @(Get-ChildItem `
			-LiteralPath $sourceFolder `
			-Filter '*.md' `
			-File |
		Sort-Object Name)
	foreach ($itemSource in $colSource) {
		$tmpLines = @(Get-Content -LiteralPath $itemSource.FullName)
		if ($tmpLines.Count -eq 0 -or $tmpLines[0] -notmatch '^\s*<!--\s*$') { continue }

		$topicName = ''
		$parentName = ''
		foreach ($itemLine in $tmpLines) {
			if ($itemLine -match '^\s*-->\s*$') { break }
			if ($itemLine -match '^\s*topic:\s*(\S.*?)\s*$') { $topicName = $Matches[1] }
			elseif ($itemLine -match '^\s*parent:\s*(\S.*?)\s*$') { $parentName = $Matches[1] }
		}

		if ([string]::IsNullOrWhiteSpace($topicName)) { continue }
		$hashParentByTopic[$topicName] = $parentName
	}

	if ($hashParentByTopic.Count -eq 0) { return }
	$hashParentByTopic
}

function Get-Ps1HelpTopicBaseline {
	param([string] $Path)

	$directory = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($Path))
	while (-not [string]::IsNullOrEmpty($directory)) {
		$candidate = Join-Path `
			-Path $directory `
			-ChildPath 'build/ps1-lint/baselines/PSHelpTopic.txt'
		if (Test-Path `
				-LiteralPath $candidate `
				-PathType Leaf) {
			@(Get-Content -LiteralPath $candidate |
				Where-Object { $_ -notmatch '^\s*#' -and -not [string]::IsNullOrWhiteSpace($_) } |
				ForEach-Object { $_.Trim() })
			return
		}
		$directory = [IO.Path]::GetDirectoryName($directory)
	}
	@()
}

function Get-Ps1HelpTopicDiagnostic {
	param([hashtable] $Analysis, [switch] $IgnoreBaseline)

	$normalizedPath = "$($Analysis.Path)" -replace '\\', '/'
	if ($normalizedPath -notmatch '(^|/)d365bap\.tools/functions/[^/]+\.ps1$') { return }

	$publicFunction = Get-Ps1PublicHelpFunction $Analysis
	if ($null -eq $publicFunction) { return }

	$hashParentByTopic = Get-Ps1HelpTopicParentMap -Path $Analysis.Path
	if ($null -eq $hashParentByTopic) { return }

	if (-not $IgnoreBaseline) {
		$fileName = [IO.Path]::GetFileName($Analysis.Path)
		if (@(Get-Ps1HelpTopicBaseline -Path $Analysis.Path) -contains $fileName) { return }
	}

	$colGroupIds = @(Get-Ps1PublicHelpGroupId $Analysis $publicFunction)
	$colTopicLinks = [System.Collections.Generic.List[string]]::new()
	foreach ($itemSection in @($Analysis.HelpSections | Where-Object { $_.GroupId -in $colGroupIds -and $_.Name -eq 'LINK' })) {
		foreach ($itemLine in $itemSection.Lines) {
			if ($itemLine -match '^about_([A-Za-z0-9._]+)$') { $colTopicLinks.Add($Matches[1]) }
		}
	}

	if ($colTopicLinks.Count -eq 0) {
		New-Ps1Diagnostic $Analysis.Path 'PSHelpTopic' "Public function $($publicFunction.Name) must link one about_ topic in .LINK, for example about_d365bap.tools.Ppe." $publicFunction.Extent
		return
	}

	$colDistinct = @($colTopicLinks | Sort-Object -Unique)
	if ($colTopicLinks.Count -ne $colDistinct.Count) {
		New-Ps1Diagnostic $Analysis.Path 'PSHelpTopic' "Public function $($publicFunction.Name) links the same about_ topic more than once." $publicFunction.Extent
		return
	}

	if ($colDistinct.Count -gt 1) {
		New-Ps1Diagnostic $Analysis.Path 'PSHelpTopic' "Public function $($publicFunction.Name) links more than one about_ topic ($($colDistinct -join ', ')). Keep one primary topic." $publicFunction.Extent
		return
	}

	$topicName = $colDistinct[0]
	if (-not $hashParentByTopic.ContainsKey($topicName)) {
		New-Ps1Diagnostic $Analysis.Path 'PSHelpTopic' "Public function $($publicFunction.Name) links unknown topic about_$topicName. Add a topic source under wiki/topics." $publicFunction.Extent
		return
	}

	$colVisited = [System.Collections.Generic.HashSet[string]]::new()
	$current = $topicName
	while (-not [string]::IsNullOrWhiteSpace($hashParentByTopic[$current])) {
		if (-not $colVisited.Add($current)) {
			New-Ps1Diagnostic $Analysis.Path 'PSHelpTopic' "Topic '$topicName' has a parent cycle." $publicFunction.Extent
			return
		}
		$parent = $hashParentByTopic[$current]
		if (-not $hashParentByTopic.ContainsKey($parent)) {
			New-Ps1Diagnostic $Analysis.Path 'PSHelpTopic' "Topic '$topicName' has unknown parent '$parent'." $publicFunction.Extent
			return
		}
		$current = $parent
	}
}
