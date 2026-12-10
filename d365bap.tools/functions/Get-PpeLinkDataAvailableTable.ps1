<#
    .SYNOPSIS
        Get the tables that can be linked to Fabric or a data lake.

    .DESCRIPTION
        Lists linkable tables from Dataverse metadata or the finance and operations catalog. Rows share one base shape so consumers can read either source.

    .PARAMETER EnvironmentId
        Environment name, environment GUID (PPAC), or LCS environment ID.

    .PARAMETER Kind
        Chooses the Dataverse metadata catalog or the finance and operations table catalog.

    .PARAMETER Name
        Filter on table, collection, or display label.

        Default: *

    .PARAMETER FullCatalog
        Returns every Dataverse metadata definition, not only link candidates.

    .PARAMETER AsExcelOutput
        Exports the retrieved tables to an Excel workbook.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataAvailableTable -EnvironmentId "ContosoEnv" -Kind Dataverse

        Lists Dataverse tables that can be linked.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -Kind to read the Dataverse catalog.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataAvailableTable -EnvironmentId "ContosoEnv" -Kind FinOps

        Lists finance and operations tables that can be linked.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -Kind to read the finance and operations catalog.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataAvailableTable -EnvironmentId "ContosoEnv" -Kind Dataverse -FullCatalog

        Lists every Dataverse metadata definition.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -Kind to read the Dataverse catalog.
        It uses -FullCatalog to include tables that cannot be linked.

    .NOTES
        Author: Mötz Jensen (@Splaxi)
#>
function Get-PpeLinkDataAvailableTable {
	[CmdletBinding(DefaultParameterSetName = 'Standard')]
	[OutputType('D365Bap.Tools.PpeLinkDataAvailableTable[]')]
	param (
		[Parameter(Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $EnvironmentId,

		[Parameter(Mandatory = $true)]
		[ValidateSet('Dataverse', 'FinOps')]
		[ValidateNotNullOrEmpty()]
		[string] $Kind,

		[SupportsWildcards()]
		[string] $Name = "*",

		[Parameter(ParameterSetName = 'FullCatalog')]
		[switch] $FullCatalog,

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

		if (($FullCatalog) `
				-and ($Kind -ne 'Dataverse')) {
			throw 'FullCatalog is only supported for the Dataverse kind.'
		}

		$hashLinked = @{}
		foreach ($itemLinked in (Get-PpeLinkDataTable -EnvironmentId $EnvironmentId `
					-Kind $Kind)) {
			$hashLinked[$itemLinked.EntityName] = $true
		}

		$typeName = if ($FullCatalog) {
			'D365Bap.Tools.PpeLinkDataAvailableTable.FullCatalog'
		}
		else {
			'D365Bap.Tools.PpeLinkDataAvailableTable'
		}

		$colResult = if ($Kind -eq 'Dataverse') {
			@(
				Get-PpeLinkDataCollection -BaseUri $baseUri `
					-Headers $hashHeadersWebApi `
					-Query 'EntityDefinitions?$select=LogicalName,EntitySetName,DisplayName,ChangeTrackingEnabled' |
				Where-Object {
					$isCandidate = ($FullCatalog) `
						-or ($_.ChangeTrackingEnabled) `
						-or ($hashLinked.ContainsKey($_.LogicalName))

					$matchesName = (-not $PSBoundParameters.ContainsKey('Name')) `
						-or (@($_.LogicalName, $_.EntitySetName, $_.DisplayName.UserLocalizedLabel.Label) -like $Name)

					($isCandidate) `
						-and ($matchesName)
				} | Sort-Object -Property 'LogicalName' |
				Select-PSFObject -TypeName $typeName `
					-ExcludeProperty "@odata.etag", "LogicalName", "EntitySetName", "DisplayName", "ChangeTrackingEnabled" `
					-Property "LogicalName as EntityName",
				@{ Name = "DisplayName"; Expression = { $_.DisplayName.UserLocalizedLabel.Label } },
				@{ Name = "Kind"; Expression = { 'Dataverse' } },
				@{ Name = "IsLinked"; Expression = { $hashLinked.ContainsKey($_.LogicalName) } },
				@{ Name = "CanBeLinked"; Expression = { [bool] $_.ChangeTrackingEnabled } },
				@{ Name = "UnavailableReason"; Expression = {
						if (-not $_.ChangeTrackingEnabled) { 'Change tracking is not enabled' }
					}
				},
				"EntitySetName as CollectionName",
				"ChangeTrackingEnabled as ChangeTrackingEnabled",
				*
			)
		}
		else {
			@(
				Get-PpeFinOpsTableCatalog -Environment $envObj |
				Where-Object {
					(-not $PSBoundParameters.ContainsKey('Name')) `
						-or (@($_.LogicalName, $_.DisplayName) -like $Name)
				} | Sort-Object -Property 'LogicalName' |
				Select-PSFObject -TypeName $typeName `
					-ExcludeProperty "LogicalName", "DisplayName" `
					-Property "LogicalName as EntityName",
				@{ Name = "DisplayName"; Expression = { $_.DisplayName } },
				@{ Name = "Kind"; Expression = { 'FinOps' } },
				@{ Name = "IsLinked"; Expression = { $hashLinked.ContainsKey($_.LogicalName) } },
				@{ Name = "CanBeLinked"; Expression = { -not $_.IsDisabled } },
				@{ Name = "UnavailableReason"; Expression = {
						if ($_.IsDisabled) { $_.ReasonIfDisabled ?? 'Disabled in the F&O catalog' }
					}
				},
				*
			)
		}

		if ($AsExcelOutput) {
			$colResult |
			Export-Excel -WorksheetName "Get-PpeLinkDataAvailableTable"
			return
		}

		$colResult
	}

	end {

	}
}
