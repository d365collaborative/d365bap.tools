<#
    .SYNOPSIS
        Get configured Fabric and data lake links for a Power Platform environment.

    .DESCRIPTION
        Lists configured links with their destination identifiers and sync settings.

        Fabric links resolve the workspace display name when the Fabric API is available.

    .PARAMETER EnvironmentId
        Environment name, environment GUID (PPAC), or LCS environment ID.

    .PARAMETER LinkType
        Limits the results to Fabric, data lake, or managed links.

    .PARAMETER ExpandLakehouse
        Resolves the Fabric lakehouse name and the OneLake tables path.

    .PARAMETER IncludeManaged
        Includes managed profiles that Maker hides.

    .EXAMPLE
        PS C:\> Get-PpeLinkData -EnvironmentId "ContosoEnv"

        Lists the configured links in the environment.
        It uses -EnvironmentId to select the "ContosoEnv" environment.

    .EXAMPLE
        PS C:\> Get-PpeLinkData -EnvironmentId "ContosoEnv" -LinkType Fabric

        Lists only Fabric links.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -LinkType to filter the links.

    .EXAMPLE
        PS C:\> Get-PpeLinkData -EnvironmentId "ContosoEnv" -ExpandLakehouse

        Resolves Fabric names for the configured links.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -ExpandLakehouse to read the workspace and lakehouse metadata.

    .NOTES
        Author: Mötz Jensen (@Splaxi)
#>
function Get-PpeLinkData {
	[CmdletBinding()]
	[OutputType('D365Bap.Tools.PpeLinkData')]
	param (
		[Parameter(Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $EnvironmentId,

		[ValidateSet('Fabric', 'DataLake', 'Managed')]
		[string] $LinkType,

		[switch] $ExpandLakehouse,

		[switch] $IncludeManaged
	)

	process {
		$colProfiles = @(
			Get-PpeSynapseLinkProfile -EnvironmentId $EnvironmentId |
			Where-Object {
				(($IncludeManaged) `
					-or ($LinkType -eq 'Managed') `
					-or ($_.LinkType -ne 'Managed')) `
					-and ((-not $LinkType) `
						-or ($_.LinkType -eq $LinkType))
			}
		)

		$hashWorkspaces = @{}
		$hashLakehouses = @{}
		$colFabricProfiles = @(
			$colProfiles |
			Where-Object {
				($_.LinkType -eq 'Fabric') `
					-and ($_.FabricWorkspaceId)
			}
		)

		$objSecureToken = $null
		if ($colFabricProfiles.Count) {
			try {
				$objSecureToken = Get-BapAccessToken -ResourceUrl 'https://api.fabric.microsoft.com'
				foreach ($itemProfile in $colFabricProfiles) {
					$workspaceId = [guid] $itemProfile.FabricWorkspaceId
					if ($hashWorkspaces.ContainsKey($workspaceId)) { continue }

					$workspaceUri = 'https://api.fabric.microsoft.com/v1/workspaces/{0}' `
						-f $workspaceId

					$hashWorkspaces[$workspaceId] = Invoke-RestMethod -Method Get `
						-Uri $workspaceUri `
						-Authentication Bearer `
						-Token $objSecureToken `
						-ErrorAction Stop 4> $null
				}
			}
			catch {
				Write-PSFMessage -Level Verbose `
					-Message "Could not resolve the Fabric workspace names: $($_.Exception.Message)"
			}

			if (($ExpandLakehouse) `
					-and ($objSecureToken)) {
				foreach ($itemProfile in $colFabricProfiles) {
					if (-not $itemProfile.FabricLakehouseId) { continue }

					$workspaceId = [guid] $itemProfile.FabricWorkspaceId
					$lakehouseId = [guid] $itemProfile.FabricLakehouseId
					$lakehouseUri = 'https://api.fabric.microsoft.com/v1/workspaces/{0}/lakehouses/{1}' `
						-f $workspaceId,
					$lakehouseId

					$hashLakehouses[$itemProfile.ProfileId] = Invoke-RestMethod -Method Get `
						-Uri $lakehouseUri `
						-Authentication Bearer `
						-Token $objSecureToken `
						-ErrorAction Stop 4> $null
				}
			}
		}

		$colProfiles |
		Select-PSFObject -TypeName "D365Bap.Tools.PpeLinkData" `
			-ExcludeProperty "ProfileId", "EnvironmentId" `
			-Property @{ Name = "EnvironmentId"; Expression = { $_.EnvironmentId } },
		@{ Name = "LinkProfileId"; Expression = { $_.ProfileId } },
		@{ Name = "LinkName"; Expression = { if ($_.LinkType -eq 'Fabric') { 'Link to Fabric' } else { $_.Name } } },
		@{ Name = "WorkspaceName"; Expression = { if ($_.FabricWorkspaceId) { $hashWorkspaces[[guid] $_.FabricWorkspaceId].displayName } } },
		@{ Name = "Destination"; Expression = {
				if ($_.FabricWorkspaceId) { $hashWorkspaces[[guid] $_.FabricWorkspaceId].displayName ?? $_.FabricWorkspaceId }
				else { $_.StorageEndpoint }
			}
  },
		@{ Name = "LakehouseName"; Expression = { $hashLakehouses[$_.ProfileId].displayName } },
		@{ Name = "OneLakeTablesPath"; Expression = { $hashLakehouses[$_.ProfileId].properties.oneLakeTablesPath } },
		*
	}
}
