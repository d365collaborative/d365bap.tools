<#
    .SYNOPSIS
        Get Synapse Link and Fabric profiles from a Dataverse environment.

    .DESCRIPTION
        Reads Synapse Link profiles and their lake mappings. Each row shows profile state and the Fabric, Delta Lake, and incremental update settings recorded on the profile.

    .PARAMETER EnvironmentId
        Environment name, environment GUID (PPAC), or LCS environment ID.

    .PARAMETER Name
        Filter on profile name or unique name.

        Default: *

    .PARAMETER AsExcelOutput
        Exports the retrieved profiles to an Excel workbook.

    .EXAMPLE
        PS C:\> Get-PpeSynapseLinkProfile -EnvironmentId "ContosoEnv"

        Lists every Synapse Link profile in the environment.
        It uses -EnvironmentId to select the "ContosoEnv" environment.

    .EXAMPLE
        PS C:\> Get-PpeSynapseLinkProfile -EnvironmentId "ContosoEnv" -Name "cds_*"

        Finds profiles with a wildcard filter.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -Name "cds_*" to match many profiles.

    .EXAMPLE
        PS C:\> Get-PpeSynapseLinkProfile -EnvironmentId "ContosoEnv" -AsExcelOutput

        Exports every profile to an Excel workbook.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -AsExcelOutput to write the rows to a workbook.

    .NOTES
        Author: Mötz Jensen (@Splaxi)
#>
function Get-PpeSynapseLinkProfile {
	[CmdletBinding()]
	[OutputType('D365Bap.Tools.PpeSynapseLinkProfile[]')]
	param (
		[Parameter(Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $EnvironmentId,

		[SupportsWildcards()]
		[string] $Name = "*",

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

		$colProfiles = @(
			Get-PpeLinkDataCollection -BaseUri $baseUri `
				-Headers $hashHeadersWebApi `
				-Query 'synapselinkprofiles?$expand=datalakefolder($select=name,datalakefolder_uniquename,isexternallake,containerendpoint,accesstype;$expand=synapsedatabases($select=lakehouseworkspaceid,lakehouseid,lakehouseconnectionid))' |
			Where-Object {
				(@($_.name, $_.uniquename) -like $Name)
			} | Sort-Object -Property 'name'
		)

		$hashProfileFlags = @{}
		foreach ($itemProfile in $colProfiles) {
			if (-not $itemProfile.extendedproperties) { continue }

			try {
				$hashProfileFlags[$itemProfile.synapselinkprofileid] = ConvertFrom-Json -InputObject $itemProfile.extendedproperties `
					-AsHashtable `
					-ErrorAction Stop
			}
			catch {
				Write-PSFMessage -Level Verbose `
					-Message "Could not read the extended properties for profile '$($itemProfile.synapselinkprofileid)'."
			}
		}

		$colResult = @(
			$colProfiles |
			Select-PSFObject -TypeName "D365Bap.Tools.PpeSynapseLinkProfile" `
				-ExcludeProperty "name", "uniquename", "profilestate", "profiletype", "createdon", "modifiedon", "activationtime", "profileversion", "destinationsyncstate", "extendedproperties", "datalakefolder" `
				-Property "name as Name",
			"uniquename as UniqueName",
			"synapselinkprofileid as ProfileId",
			@{ Name = "EnvironmentId"; Expression = { $envObj.EnvId } },
			"profilestate as ProfileState",
			"profiletype as ProfileType",
			"_datalakefolder_value as LakeFolderId",
			@{ Name = "LakeUniqueName"; Expression = { "$($_.datalakefolder.datalakefolder_uniquename)" } },
			@{ Name = "LakeName"; Expression = { "$($_.datalakefolder.name)" } },
			@{ Name = "StorageEndpoint"; Expression = { $_.datalakefolder.containerendpoint } },
			@{ Name = "FabricWorkspaceId"; Expression = { (@($_.datalakefolder.synapsedatabases))[0].lakehouseworkspaceid } },
			@{ Name = "FabricLakehouseId"; Expression = { (@($_.datalakefolder.synapsedatabases))[0].lakehouseid } },
			@{ Name = "FabricConnectionId"; Expression = { (@($_.datalakefolder.synapsedatabases))[0].lakehouseconnectionid } },
			@{ Name = "LinkType"; Expression = {
					if ($hashProfileFlags[$_.synapselinkprofileid].LinkedToFabric -eq $true) { 'Fabric' }
					elseif (($_.datalakefolder.isexternallake) `
							-or ($_.datalakefolder.containerendpoint)) { 'DataLake' }
					else { 'Managed' }
				}
   },
			@{ Name = "AccessType"; Expression = { "$($_.datalakefolder.accesstype)" } },
			@{ Name = "IsLegacy"; Expression = { "$($_.datalakefolder.accesstype)" -eq 'Legacy' } },
			@{ Name = "CreatedBy"; Expression = { $_.'_createdby_value@OData.Community.Display.V1.FormattedValue' } },
			"statecode as State",
			"statuscode as Status",
			"createdon as CreatedOn",
			"modifiedon as ModifiedOn",
			"activationtime as ActivationTime",
			"profileversion as ProfileVersion",
			"destinationsyncstate as DestinationSyncState",
			"extendedproperties as ExtendedProperties",
			@{ Name = "LinkedToFabric"; Expression = { $hashProfileFlags[$_.synapselinkprofileid].LinkedToFabric } },
			@{ Name = "EnabledForDeltaLake"; Expression = { $hashProfileFlags[$_.synapselinkprofileid].EnabledForDeltaLake } },
			@{ Name = "EnabledForIncrementalUpdate"; Expression = { $hashProfileFlags[$_.synapselinkprofileid].EnabledForIncrementalUpdate } },
			*
		)

		if ($AsExcelOutput) {
			$colResult |
			Export-Excel -WorksheetName "Get-PpeSynapseLinkProfile"
			return
		}

		$colResult
	}

	end {

	}
}
