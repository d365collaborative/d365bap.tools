<#
    .SYNOPSIS
        Get the lake-side shortcut rows behind Link data configurations.

    .DESCRIPTION
        Shows which tables have shortcuts in the lake, including optional metadata shortcuts and deleted records.

    .PARAMETER EnvironmentId
        Environment name, environment GUID (PPAC), or LCS environment ID.

    .PARAMETER Name
        Filter on table, entity, or state record name.

        Default: *

    .PARAMETER LakeName
        Filter on lake folder name or unique name.

        Default: *

    .PARAMETER Include
        Adds rows to the configured set.

        Values: Metadata, History.

        Default: None

    .PARAMETER AsExcelOutput
        Exports the retrieved lake tables to an Excel workbook.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataLakeTable -EnvironmentId "ContosoEnv"

        Lists lake rows for configured tables in the environment.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It adds no extra rows when -Include is omitted.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataLakeTable -EnvironmentId "ContosoEnv" -Include Metadata, History

        Includes generated metadata shortcuts and deleted shortcut records.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -Include to add the Metadata and History rows.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataLakeTable -EnvironmentId "ContosoEnv" -LakeName "cds2_*"

        Finds lake rows for one lake folder.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -LakeName "cds2_*" to match one lake folder.
        It adds no extra rows when -Include is omitted.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataLakeTable -EnvironmentId "ContosoEnv" -Name "Cust*" -LakeName "cds2_*"

        Finds lake rows with combined filters.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -Name "Cust*" to match many tables.
        It uses -LakeName "cds2_*" to match one lake folder.
        It adds no extra rows when -Include is omitted.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataLakeTable -EnvironmentId "ContosoEnv" -AsExcelOutput

        Exports lake rows for configured tables to an Excel workbook.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -AsExcelOutput to write the rows to a workbook.
        It adds no extra rows when -Include is omitted.

    .NOTES
        Author: Mötz Jensen (@Splaxi)
#>
function Get-PpeLinkDataLakeTable {
	[CmdletBinding()]
	[OutputType('D365Bap.Tools.PpeLinkDataLakeTable[]')]
	param (
		[Parameter(Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $EnvironmentId,

		[SupportsWildcards()]
		[string] $Name = "*",

		[SupportsWildcards()]
		[string] $LakeName = "*",

		[ValidateSet('Metadata', 'History')]
		[string[]] $Include = @(),

		[switch] $AsExcelOutput
	)

	begin {
		$envObj = Get-Environment -EnvironmentId $EnvironmentId |
		Select-Object -First 1

		$baseUri = $envObj.PpacEnvUri.TrimEnd('/')

		$objSecureToken = Get-BapAccessToken -ResourceUrl $baseUri
		$tokenWebApiValue = ConvertFrom-SecureString -AsPlainText `
			-SecureString $objSecureToken

		$hashHeadersWebApi = @{
			"Authorization" = "Bearer $($tokenWebApiValue)"
			"Prefer"        = 'odata.include-annotations="OData.Community.Display.V1.FormattedValue"'
		}
	}

	process {
		if (Test-PSFFunctionInterrupt) { return }

		$hashProfiles = @{}
		$hashFabricFolders = @{}
		foreach ($itemProfile in (Get-PpeLinkData -EnvironmentId $EnvironmentId)) {
			$hashProfiles[$itemProfile.LinkProfileId] = $itemProfile
			if (($itemProfile.LinkType -eq 'Fabric') `
					-and ($itemProfile.LakeFolderId)) {
				$hashFabricFolders[$itemProfile.LakeFolderId] = $true
			}
		}

		$hashConfigured = @{}
		if ($hashProfiles.Count) {
			$colMemberships = @(Get-PpeLinkDataCollection -BaseUri $baseUri `
					-Headers $hashHeadersWebApi `
					-Query 'synapselinkprofileentities?$select=_profile_value,entityname,enabled')

			foreach ($itemMembership in $colMemberships) {
				if ((-not $itemMembership.enabled) `
						-or (-not $itemMembership._profile_value)) { continue }

				$folderId = $hashProfiles[$itemMembership._profile_value].LakeFolderId
				if ($folderId) { $hashConfigured["$folderId|$($itemMembership.entityname)"] = $true }
			}
		}

		$colMetadataTables = @('GlobalOptionsetMetadata', 'OptionsetMetadata', 'StateMetadata', 'StatusMetadata', 'TargetMetadata')
		$hasLakeFilter = $PSBoundParameters.ContainsKey('LakeName')
		$includeMetadata = $Include -contains 'Metadata'
		$includeHistory = $Include -contains 'History'

		$colResult = @(
			Get-PpeLinkDataCollection -BaseUri $baseUri `
				-Headers $hashHeadersWebApi `
				-Query 'synapselinkexternaltablestates?$expand=datalakefolder' |
			Where-Object {
				$matchesLake = (-not $hasLakeFilter) `
					-or (@($_.datalakefolder.datalakefolder_uniquename, $_.datalakefolder.name, $_.datalakefoldername) -like $LakeName)

				$isVisible = if ($_.lakehouseshortcutstate -eq 3) {
					$includeHistory
				}
				elseif ($hashConfigured.ContainsKey("$($_._datalakefolder_value)|$($_.entityname)")) {
					$true
				}
				else {
					($includeMetadata) `
						-and ($_._datalakefolder_value) `
						-and ($hashFabricFolders.ContainsKey($_._datalakefolder_value)) `
						-and ($_.lakehouseshortcutstate -eq 1) `
						-and ($_.entityname -in $colMetadataTables)
				}
				($isVisible) `
					-and ($matchesLake) `
					-and (@($_.name, $_.entityname) -like $Name)
			} | Sort-Object -Property 'entityname' |
			Select-PSFObject -TypeName "D365Bap.Tools.PpeLinkDataLakeTable" `
				-ExcludeProperty "entityname", "name", "tablestate", "tablestatev2", "trinostate", "lakehouseshortcutstate", "lastsynchronizedon", "lastsyncstate", "recordcount", "sourcerecordcount", "createdon", "modifiedon" `
				-Property "entityname as EntityName",
			@{ Name = "RowType"; Expression = {
					if ($_.lakehouseshortcutstate -eq 3) { 'History' }
					elseif ($_.entityname -in $colMetadataTables) { 'Metadata' }
					else { 'Configured' }
				}
   },
			"name as Name",
			"synapselinkexternaltablestateid as TableStateId",
			@{ Name = "LakeUniqueName"; Expression = { "$($_.datalakefolder.datalakefolder_uniquename)" } },
			@{ Name = "LakeName"; Expression = { "$($_.datalakefolder.name)" } },
			@{ Name = "LakeFolderName"; Expression = { $_.datalakefolder.name ?? $_.datalakefoldername } },
			"synapsedatabasename as DatabaseName",
			"synapseworkspacename as WorkspaceName",
			"tablestate as TableState",
			"tablestatev2 as TableStateV2",
			"trinostate as TrinoState",
			"lakehouseshortcutstate as LakehouseShortcutState",
			@{ Name = "FabricStatus"; Expression = { $_.'lakehouseshortcutstate@OData.Community.Display.V1.FormattedValue' } },
			"lastsynchronizedon as LastSynchronizedOn",
			"lastsyncstate as LastSyncState",
			"recordcount as RecordCount",
			"sourcerecordcount as SourceRecordCount",
			"statecode as State",
			"statuscode as Status",
			"createdon as CreatedOn",
			"modifiedon as ModifiedOn",
			*
		)

		if ($AsExcelOutput) {
			$colResult |
			Export-Excel -WorksheetName "Get-PpeLinkDataLakeTable"
			return
		}

		$colResult
	}

	end {

	}
}
