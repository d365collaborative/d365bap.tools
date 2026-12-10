<#
    .SYNOPSIS
        Get the lake-side rows behind Link data configurations.

    .DESCRIPTION
        Shows configured tables, generated metadata shortcuts, and history. Fabric rows carry shortcut state and data lake rows carry sync state.

    .PARAMETER EnvironmentId
        Environment name, environment GUID (PPAC), or LCS environment ID.

    .PARAMETER Name
        Filter on table or display label.

        Default: *

    .PARAMETER LakeName
        Filter on lake folder name or unique name.

        Default: *

    .PARAMETER Include
        Adds rows to the configured set.

        Values: Metadata, History.

        Default: None

    .PARAMETER IncludeManaged
        Includes profiles that Maker hides as managed.

    .PARAMETER AsExcelOutput
        Exports the retrieved lake rows to an Excel workbook.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataLakeTable -EnvironmentId "ContosoEnv"

        Lists the lake rows for configured tables.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It adds no extra rows when -Include is omitted.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataLakeTable -EnvironmentId "ContosoEnv" -Include Metadata, History

        Adds generated metadata shortcuts and history rows.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -Include to add the Metadata and History rows.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataLakeTable -EnvironmentId "ContosoEnv" -IncludeManaged

        Includes rows from managed profiles that Maker hides.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -IncludeManaged to add the hidden profiles.
        It adds no extra rows when -Include is omitted.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataLakeTable -EnvironmentId "ContosoEnv" -AsExcelOutput

        Exports the lake rows to an Excel workbook.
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

		[switch] $IncludeManaged,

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

		$includeMetadata = $Include -contains 'Metadata'
		$includeHistory = $Include -contains 'History'
		$hasLakeFilter = $PSBoundParameters.ContainsKey('LakeName')
		$colMetadataTables = @('GlobalOptionsetMetadata', 'OptionsetMetadata', 'StateMetadata', 'StatusMetadata', 'TargetMetadata')

		$hashLinks = @{}
		$hashLinkByFolderId = @{}
		$hashFabricFolders = @{}
		$hashLakeScope = @{}
		foreach ($itemLink in (Get-PpeLinkData -EnvironmentId $EnvironmentId `
					-IncludeManaged:$IncludeManaged)) {
			$hashLinks[$itemLink.LinkProfileId] = $itemLink
			if ($itemLink.LakeFolderId) { $hashLinkByFolderId[$itemLink.LakeFolderId] = $itemLink }
			if (($itemLink.LinkType -eq 'Fabric') `
					-and ($itemLink.LakeFolderId)) {
				$hashFabricFolders[$itemLink.LakeFolderId] = $true
			}

			$matchesLake = (-not $hasLakeFilter) `
				-or (@($itemLink.LakeName, $itemLink.LakeUniqueName) -like $LakeName)

			if ($matchesLake) { $hashLakeScope[$itemLink.LinkProfileId] = $true }
		}

		$colConfigured = @(Get-PpeLinkDataTable -EnvironmentId $EnvironmentId `
				-IncludeManaged:$IncludeManaged)

		$hashConfiguredByTableId = @{}
		$hashConfiguredByEntity = @{}
		foreach ($itemConfigured in $colConfigured) {
			$hashConfiguredByTableId[$itemConfigured.TableId] = $itemConfigured
			$hashConfiguredByEntity[$itemConfigured.EntityName] = $itemConfigured
		}

		$hashStatesByTableId = @{}
		foreach ($itemState in (Get-PpeLinkDataTableState -EnvironmentId $EnvironmentId |
				Sort-Object -Property modifiedon `
					-Descending)) {
			if (-not $hashStatesByTableId.ContainsKey($itemState.TableId)) {
				$hashStatesByTableId[$itemState.TableId] = $itemState
			}
		}

		$hashExternalStates = @{}
		foreach ($itemState in (Get-PpeLinkDataCollection -BaseUri $baseUri `
					-Headers $hashHeadersWebApi `
					-Query 'synapselinkexternaltablestates?$expand=datalakefolder' |
				Sort-Object -Property modifiedon `
					-Descending)) {
			$key = "$($itemState._datalakefolder_value)|$($itemState.entityname)"
			if (-not $hashExternalStates.ContainsKey($key)) { $hashExternalStates[$key] = $itemState }
		}

		$colRows = [System.Collections.Generic.List[object]]::new()

		foreach ($itemConfigured in $colConfigured) {
			if (-not $hashLakeScope.ContainsKey($itemConfigured.LinkProfileId)) { continue }

			$itemLink = $hashLinks[$itemConfigured.LinkProfileId]
			$itemState = $hashStatesByTableId[$itemConfigured.TableId]
			$isFabric = $itemLink.LinkType -eq 'Fabric'

			$colRows.Add([pscustomobject][ordered]@{
					PSTypeName         = 'D365Bap.Tools.PpeLinkDataLakeTable'
					EntityName         = $itemConfigured.EntityName
					DisplayName        = $itemConfigured.Name
					RowType            = 'Configured'
					Kind               = $itemConfigured.Kind
					LinkName           = $itemConfigured.LinkName
					LinkType           = $itemConfigured.LinkType
					SyncStatus         = $itemConfigured.SyncStatus
					LastSynchronizedOn = $itemConfigured.LastSynchronizedOn
					RecordCount        = $itemConfigured.RecordCount
					SourceRecordCount  = $itemConfigured.SourceRecordCount
					FabricStatus       = $itemConfigured.FabricStatus
					ShortcutState      = $isFabric ? ($itemConfigured.FabricStatus ?? 'Missing') : 'NotApplicable'
					SyncState          = $itemState.syncstate
					InitialSyncState   = $itemState.initialsyncstate
					MetadataState      = $itemState.metadatastate
					ErrorDetails       = $itemConfigured.ErrorDetails
					LinkProfileId      = $itemConfigured.LinkProfileId
					TableId            = $itemConfigured.TableId
					StateId            = $itemState.StateId
					LakeName           = $itemLink.LakeName
					LakeUniqueName     = $itemLink.LakeUniqueName
					LakeRowSource      = $isFabric ? 'Shortcut' : 'Sync'
				})
		}

		if ($includeMetadata) {
			foreach ($itemState in $hashExternalStates.Values) {
				if ($itemState.lakehouseshortcutstate -ne 1) { continue }
				if ($itemState.entityname -notin $colMetadataTables) { continue }
				if (-not $itemState._datalakefolder_value) { continue }
				if (-not $hashFabricFolders.ContainsKey($itemState._datalakefolder_value)) { continue }
				if ($hashConfiguredByEntity.ContainsKey($itemState.entityname)) { continue }

				$itemLink = $hashLinkByFolderId[$itemState._datalakefolder_value]
				if (($hasLakeFilter) `
						-and (-not $hashLakeScope.ContainsKey($itemLink.LinkProfileId))) { continue }

				$colRows.Add([pscustomobject][ordered]@{
						PSTypeName         = 'D365Bap.Tools.PpeLinkDataLakeTable'
						EntityName         = $itemState.entityname
						DisplayName        = $itemState.entityname
						RowType            = 'Metadata'
						Kind               = $null
						LinkName           = $itemLink.LinkName
						LinkType           = $itemLink.LinkType
						SyncStatus         = $null
						LastSynchronizedOn = $itemState.lastsynchronizedon
						RecordCount        = $itemState.recordcount
						SourceRecordCount  = $itemState.sourcerecordcount
						FabricStatus       = $itemState.'lakehouseshortcutstate@OData.Community.Display.V1.FormattedValue'
						ShortcutState      = $itemState.'lakehouseshortcutstate@OData.Community.Display.V1.FormattedValue'
						SyncState          = $itemState.lastsyncstate
						InitialSyncState   = $null
						MetadataState      = $null
						ErrorDetails       = $null
						LinkProfileId      = $itemLink.LinkProfileId
						TableId            = $null
						StateId            = $itemState.synapselinkexternaltablestateid
						LakeName           = $itemState.datalakefolder.name
						LakeUniqueName     = $itemState.datalakefolder.datalakefolder_uniquename
						LakeRowSource      = 'Shortcut'
					})
			}
		}

		if ($includeHistory) {
			foreach ($itemState in $hashExternalStates.Values) {
				if ($itemState.lakehouseshortcutstate -ne 3) { continue }

				$itemLink = $hashLinkByFolderId[$itemState._datalakefolder_value]
				if (-not $itemLink) { continue }
				if (($hasLakeFilter) `
						-and (-not $hashLakeScope.ContainsKey($itemLink.LinkProfileId))) { continue }

				$itemConfigured = $hashConfiguredByEntity[$itemState.entityname]

				$colRows.Add([pscustomobject][ordered]@{
						PSTypeName         = 'D365Bap.Tools.PpeLinkDataLakeTable'
						EntityName         = $itemState.entityname
						DisplayName        = $itemConfigured.Name ?? $itemState.entityname
						RowType            = 'History'
						Kind               = $itemConfigured.Kind
						LinkName           = $itemLink.LinkName
						LinkType           = $itemLink.LinkType
						SyncStatus         = $null
						LastSynchronizedOn = $itemState.lastsynchronizedon
						RecordCount        = $itemState.recordcount
						SourceRecordCount  = $itemState.sourcerecordcount
						FabricStatus       = $itemState.'lakehouseshortcutstate@OData.Community.Display.V1.FormattedValue'
						ShortcutState      = $itemState.'lakehouseshortcutstate@OData.Community.Display.V1.FormattedValue'
						SyncState          = $itemState.lastsyncstate
						InitialSyncState   = $null
						MetadataState      = $null
						ErrorDetails       = $null
						LinkProfileId      = $itemLink.LinkProfileId
						TableId            = $itemConfigured.TableId
						StateId            = $itemState.synapselinkexternaltablestateid
						LakeName           = $itemState.datalakefolder.name
						LakeUniqueName     = $itemState.datalakefolder.datalakefolder_uniquename
						LakeRowSource      = 'Shortcut'
					})
			}

			foreach ($itemState in $hashStatesByTableId.Values) {
				if (-not $itemState.LinkProfileId) { continue }
				if (-not $hashLakeScope.ContainsKey($itemState.LinkProfileId)) { continue }
				if ($hashConfiguredByTableId.ContainsKey($itemState.TableId)) { continue }

				$itemLink = $hashLinks[$itemState.LinkProfileId]

				$colRows.Add([pscustomobject][ordered]@{
						PSTypeName         = 'D365Bap.Tools.PpeLinkDataLakeTable'
						EntityName         = $itemState.EntityName
						DisplayName        = $itemState.Name ?? $itemState.EntityName
						RowType            = 'History'
						Kind               = $null
						LinkName           = $itemLink.LinkName
						LinkType           = $itemLink.LinkType
						SyncStatus         = $null
						LastSynchronizedOn = $itemState.LastSyncedDataOn
						RecordCount        = $null
						SourceRecordCount  = $null
						FabricStatus       = $null
						ShortcutState      = 'NotApplicable'
						SyncState          = $itemState.SyncState
						InitialSyncState   = $itemState.InitialSyncState
						MetadataState      = $itemState.MetadataState
						ErrorDetails       = $null
						LinkProfileId      = $itemState.LinkProfileId
						TableId            = $itemState.TableId
						StateId            = $itemState.StateId
						LakeName           = $itemLink.LakeName
						LakeUniqueName     = $itemLink.LakeUniqueName
						LakeRowSource      = 'Sync'
					})
			}
		}

		foreach ($itemRow in $colRows) {
			if ($itemRow.LakeRowSource -eq 'Shortcut') {
				$itemRow.PSTypeNames.Insert(0, 'D365Bap.Tools.PpeLinkDataLakeTable.Shortcut')
			}
			else {
				$itemRow.PSTypeNames.Insert(0, 'D365Bap.Tools.PpeLinkDataLakeTable.Sync')
			}
		}

		$colResult = @(
			$colRows |
			Where-Object { @($_.EntityName, $_.DisplayName) -like $Name } |
			Sort-Object -Property 'EntityName', 'RowType'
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
