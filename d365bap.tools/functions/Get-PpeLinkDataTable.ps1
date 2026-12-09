<#
    .SYNOPSIS
        Get configured tables for Fabric and data lake links.

    .DESCRIPTION
        Returns one row per configured profile membership with sync and shortcut status.

        Dataverse tables use entity metadata. Finance and operations tables use the FnO table catalog when it is reachable.

    .PARAMETER EnvironmentId
        Environment name, environment GUID (PPAC), or LCS environment ID.

    .PARAMETER Name
        Filter on entity, profile entity, or unique name.

        Default: *

    .PARAMETER LinkProfileId
        Limits the results to one link profile.

    .PARAMETER Kind
        Limits results to Dataverse or FinOps. The default includes both.

    .PARAMETER IncludeManaged
        Includes memberships on managed profiles.

    .PARAMETER AsExcelOutput
        Exports the retrieved tables to an Excel workbook.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataTable -EnvironmentId "ContosoEnv"

        Lists every linked table in the environment.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It includes both kinds when -Kind is omitted.

    .EXAMPLE
        PS C:\> Get-PpeLinkData -EnvironmentId "ContosoEnv" | Get-PpeLinkDataTable

        Lists the tables for every configured link.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It includes both kinds when -Kind is omitted.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataTable -EnvironmentId "ContosoEnv" -Name "systemuser"

        Finds one linked table by exact name.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -Name "systemuser" to match one table.
        It includes both kinds when -Kind is omitted.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataTable -EnvironmentId "ContosoEnv" -Name "msdyn_*"

        Finds linked tables with a wildcard filter.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -Name "msdyn_*" to match many tables.
        It includes both kinds when -Kind is omitted.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataTable -EnvironmentId "ContosoEnv" -AsExcelOutput

        Exports every linked table to an Excel workbook.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -AsExcelOutput to write the rows to a workbook.
        It includes both kinds when -Kind is omitted.

    .NOTES
        Author: Mötz Jensen (@Splaxi)
#>
function Get-PpeLinkDataTable {
	[CmdletBinding()]
	[OutputType('D365Bap.Tools.PpeLinkDataTable[]')]
	param (
		[Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $EnvironmentId,

		[SupportsWildcards()]
		[string] $Name = "*",

		[Parameter(ValueFromPipelineByPropertyName = $true)]
		[guid] $LinkProfileId,

		[ValidateSet('Dataverse', 'FinOps')]
		[string] $Kind,

		[switch] $IncludeManaged,

		[switch] $AsExcelOutput
	)

	begin {
		$hashEnvironmentContext = @{}
	}

	process {
		if (-not $hashEnvironmentContext.ContainsKey($EnvironmentId)) {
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

			$hashEnvironmentContext[$EnvironmentId] = @{
				Environment = $envObj
				BaseUri     = $baseUri
				Headers     = $hashHeadersWebApi
			}
		}

		$envObj = $hashEnvironmentContext[$EnvironmentId].Environment
		$baseUri = $hashEnvironmentContext[$EnvironmentId].BaseUri
		$hashHeadersWebApi = $hashEnvironmentContext[$EnvironmentId].Headers

		$hashProfilesById = @{}
		$hasProfileFilter = $PSBoundParameters.ContainsKey('LinkProfileId')
		$includeManagedProfiles = ($IncludeManaged) `
			-or ($hasProfileFilter)

		$colProfiles = @(Get-PpeLinkData -EnvironmentId $EnvironmentId `
				-IncludeManaged:$includeManagedProfiles)

		foreach ($itemProfile in $colProfiles) {
			$hashProfilesById[$itemProfile.LinkProfileId] = $itemProfile
		}

		$hashKindCodes = @{ Dataverse = 0; FinOps = 1 }
		$colTables = @(
			Get-PpeLinkDataCollection -BaseUri $baseUri `
				-Headers $hashHeadersWebApi `
				-Query 'synapselinkprofileentities' |
			Where-Object {
				$matchesProfile = (-not $hasProfileFilter) `
					-or ($_._profile_value -eq "$LinkProfileId")

				$matchesKind = (-not $Kind) `
					-or ($_.entitysource -eq $hashKindCodes[$Kind])

				($_.enabled -eq $true) `
					-and ($_._profile_value) `
					-and ($hashProfilesById.ContainsKey($_._profile_value)) `
					-and ($matchesProfile) `
					-and ($matchesKind) `
					-and (@($_.entityname, $_.name, $_.uniquename) -like $Name)
			}
		)

		$hashStates = @{}
		$hashExternalStates = @{}
		$hashExternalByTableId = @{}
		$hashTableDetails = @{}
		$hashDisplayNames = @{}
		$hashFinOpsDisplayNames = @{}
		if ($colTables.Count) {
			$colDataverseNames = @(
				$colTables |
				Where-Object { $_.entitysource -eq 0 } |
				ForEach-Object 'entityname' |
				Sort-Object -Unique
			)

			for ($index = 0; $index -lt $colDataverseNames.Count; $index += 100) {
				$tmpColBatch = $colDataverseNames[$index..([Math]::Min($index + 99, $colDataverseNames.Count - 1))]
				$filter = ($tmpColBatch |
					ForEach-Object { "LogicalName eq '$($_ -replace "'", "''")'" }) -join ' or '
				$query = 'EntityDefinitions?$select=LogicalName,DisplayName&$filter=' + [uri]::EscapeDataString($filter)

				foreach ($itemDefinition in (Get-PpeLinkDataCollection -BaseUri $baseUri `
							-Headers $hashHeadersWebApi `
							-Query $query)) {
					$displayName = $itemDefinition.DisplayName.UserLocalizedLabel.Label
					if (-not [string]::IsNullOrWhiteSpace($displayName)) {
						$hashDisplayNames[$itemDefinition.LogicalName] = $displayName
					}
				}
			}

			$colFinOpsNames = @(
				$colTables |
				Where-Object { $_.entitysource -eq 1 } |
				ForEach-Object 'entityname' |
				Sort-Object -Unique
			)

			if ($colFinOpsNames.Count) {
				try {
					foreach ($itemCatalog in (Get-PpeFinOpsTableCatalog -Environment $envObj)) {
						if ([string]::IsNullOrWhiteSpace($itemCatalog.DisplayName)) { continue }
						$hashFinOpsDisplayNames[$itemCatalog.LogicalName] = $itemCatalog.DisplayName
					}
				}
				catch {
					Write-PSFMessage -Level Verbose `
						-Message "Could not resolve the finance and operations table labels: $($_.Exception.Message)"
				}
			}

			$colStates = @(Get-PpeLinkDataCollection -BaseUri $baseUri `
					-Headers $hashHeadersWebApi `
					-Query 'synapselinkprofileentitystates' |
				Sort-Object -Property modifiedon `
					-Descending)

			foreach ($itemState in $colStates) {
				if (($itemState._profileentity_value) `
						-and (-not $hashStates.ContainsKey($itemState._profileentity_value))) {
					$hashStates[$itemState._profileentity_value] = $itemState
				}
			}

			$colExternalStates = @(Get-PpeLinkDataCollection -BaseUri $baseUri `
					-Headers $hashHeadersWebApi `
					-Query 'synapselinkexternaltablestates' |
				Sort-Object -Property modifiedon `
					-Descending)

			foreach ($itemState in $colExternalStates) {
				$key = "$($itemState._datalakefolder_value)|$($itemState.entityname)"
				if (-not $hashExternalStates.ContainsKey($key)) { $hashExternalStates[$key] = $itemState }
			}

			foreach ($itemTable in $colTables) {
				$folderId = $hashProfilesById[$itemTable._profile_value].LakeFolderId
				if ($folderId) {
					$hashExternalByTableId[$itemTable.synapselinkprofileentityid] = $hashExternalStates["$folderId|$($itemTable.entityname)"]
				}

				if (-not $itemTable.extendedproperties) { continue }
				try {
					$hashTableDetails[$itemTable.synapselinkprofileentityid] = ConvertFrom-Json -InputObject $itemTable.extendedproperties `
						-AsHashtable `
						-ErrorAction Stop
				}
				catch {
					Write-PSFMessage -Level Verbose `
						-Message "Could not read the extended properties for table '$($itemTable.entityname)'."
				}
			}
		}

		$colResult = @(
			$colTables |
			Sort-Object -Property 'entityname' |
			Select-PSFObject -TypeName "D365Bap.Tools.PpeLinkDataTable" `
				-ExcludeProperty "entityname", "name", "uniquename", "entitysource", "entitytype", "enabled", "generateparquet", "partitionstrategy", "createdon", "modifiedon", "extendedproperties" `
				-Property "entityname as EntityName",
			@{ Name = "Name"; Expression = {
					if ($_.entitysource -eq 1) { $hashFinOpsDisplayNames[$_.entityname] ?? $_.entityname }
					elseif ($hashDisplayNames.ContainsKey($_.entityname)) { $hashDisplayNames[$_.entityname] }
					else { $_.entityname }
				}
   },
			@{ Name = "SyncStatus"; Expression = {
					$tableId = $_.synapselinkprofileentityid
					$itemExternal = $hashExternalByTableId[$tableId]
					switch ("$($itemExternal.lastsyncstate)") {
						1 { 'Active'; break }
						4 { 'Initial sync in progress'; break }
						default {
							$itemExternal.'lastsyncstate@OData.Community.Display.V1.FormattedValue' ??
							$hashStates[$tableId].'syncstate@OData.Community.Display.V1.FormattedValue'
						}
					}
				}
   },
			@{ Name = "LastSynchronizedOn"; Expression = { $hashExternalByTableId[$_.synapselinkprofileentityid].lastsynchronizedon ?? $hashStates[$_.synapselinkprofileentityid].lastsynceddatatime } },
			@{ Name = "RecordCount"; Expression = { $hashExternalByTableId[$_.synapselinkprofileentityid].recordcount } },
			@{ Name = "Kind"; Expression = { if ($_.entitysource -eq 0) { 'Dataverse' } elseif ($_.entitysource -eq 1) { 'FinOps' } } },
			@{ Name = "FabricStatus"; Expression = { $hashExternalByTableId[$_.synapselinkprofileentityid].'lakehouseshortcutstate@OData.Community.Display.V1.FormattedValue' } },
			"uniquename as UniqueName",
			"synapselinkprofileentityid as TableId",
			"_profile_value as LinkProfileId",
			@{ Name = "EnvironmentId"; Expression = { $envObj.EnvId } },
			"entitytype as EntityType",
			"enabled as Enabled",
			"appendonlymode as AppendOnly",
			"generateparquet as GenerateParquet",
			"partitionstrategy as PartitionStrategy",
			"recordcountperblock as RecordsPerBlock",
			"statecode as State",
			"statuscode as Status",
			"createdon as CreatedOn",
			"modifiedon as ModifiedOn",
			"extendedproperties as ExtendedProperties",
			@{ Name = "LinkName"; Expression = { $hashProfilesById[$_._profile_value].LinkName } },
			@{ Name = "LinkType"; Expression = { $hashProfilesById[$_._profile_value].LinkType } },
			@{ Name = "IsConfigured"; Expression = { $true } },
			@{ Name = "NameSource"; Expression = {
					if (($_.entitysource -eq 1) `
							-and ($hashFinOpsDisplayNames.ContainsKey($_.entityname))) { 'FinOps' }
					elseif (($_.entitysource -eq 0) `
							-and ($hashDisplayNames.ContainsKey($_.entityname))) { 'Dataverse' }
					else { 'LogicalName' }
				}
   },
			@{ Name = "SourceRecordCount"; Expression = { $hashExternalByTableId[$_.synapselinkprofileentityid].sourcerecordcount } },
			@{ Name = "LastSyncState"; Expression = { $hashExternalByTableId[$_.synapselinkprofileentityid].lastsyncstate } },
			@{ Name = "LakehouseShortcutState"; Expression = { $hashExternalByTableId[$_.synapselinkprofileentityid].lakehouseshortcutstate } },
			@{ Name = "InitialSyncState"; Expression = { $hashStates[$_.synapselinkprofileentityid].initialsyncstate } },
			@{ Name = "SyncState"; Expression = { $hashStates[$_.synapselinkprofileentityid].syncstate } },
			@{ Name = "MetadataState"; Expression = { $hashStates[$_.synapselinkprofileentityid].metadatastate } },
			@{ Name = "InitialSyncCompletedOn"; Expression = { $hashStates[$_.synapselinkprofileentityid].initialsyncprocesscompletedtime } },
			@{ Name = "ExternalStateId"; Expression = { $hashExternalByTableId[$_.synapselinkprofileentityid].synapselinkexternaltablestateid } },
			@{ Name = "ErrorDetails"; Expression = { $hashTableDetails[$_.synapselinkprofileentityid].ErrorDetails } },
			*
		)

		if ($AsExcelOutput) {
			$colResult |
			Export-Excel -WorksheetName "Get-PpeLinkDataTable"
			return
		}

		$colResult
	}

	end {

	}
}
