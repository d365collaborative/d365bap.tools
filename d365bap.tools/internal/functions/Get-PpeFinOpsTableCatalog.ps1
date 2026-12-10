<#
    .SYNOPSIS
        Get the finance and operations table catalog.

    .DESCRIPTION
        Calls the Athena fnoTables endpoint and returns every catalog row.

    .PARAMETER Environment
        Environment object from Get-Environment, with the organization URL and cluster island.

    .PARAMETER IncludeSelected
        Asks the catalog for already selected tables as well.

    .EXAMPLE
        PS C:\> Get-PpeFinOpsTableCatalog -Environment $envObj

        Returns the FnO table catalog.
        It uses -Environment to read the organization URL and island.

    .EXAMPLE
        PS C:\> Get-PpeFinOpsTableCatalog -Environment $envObj -IncludeSelected

        Returns the catalog with selected tables included.
        It uses -Environment for the organization details.
        It uses -IncludeSelected to include selected tables.

    .NOTES
        Author: Mötz Jensen (@Splaxi)
#>
function Get-PpeFinOpsTableCatalog {
	[CmdletBinding()]
	[OutputType([PSCustomObject[]])]
	param (
		[Parameter(Mandatory = $true)]
		[PSObject] $Environment,

		[switch] $IncludeSelected
	)

	$orgUrl = "$($Environment.PpacEnvUri)".TrimEnd('/')
	if ([string]::IsNullOrWhiteSpace($orgUrl)) {
		throw 'The environment does not expose an organization URL.'
	}

	$island = "$($Environment.PpacClusterIsland)".Trim().TrimEnd('/')

	if ($island -like '*.powerapps.com') {
		$island = $island -replace '\.powerapps\.com$', ''
	}

	if ($island -like 'eu-il*') {
		$island = 'weu-' + $island.Substring(3)
	}

	$athenaBase = 'https://athenawebservice.{0}.powerapps.com' `
		-f $island

	$athenaResource = '7f15f9d9-cad0-44f1-bbba-d36650e07765'

	$objSecureToken = Get-BapAccessToken -ResourceUrl $athenaResource
	$tokenAthenaValue = ConvertFrom-SecureString -AsPlainText `
		-SecureString $objSecureToken

	$hashHeadersAthena = @{
		"Authorization" = "Bearer $($tokenAthenaValue)"
		"Accept"        = "application/json"
	}

	$selectedValue = if ($IncludeSelected) {
		'true'
	}
	else {
		'false'
	}

	$localUri = '{0}/fnoTables?organizationUrl={1}&retrieveComoSelectedFnOTables={2}' `
		-f $athenaBase,
	[uri]::EscapeDataString($orgUrl + '/'),
	$selectedValue

	$resRaw = Invoke-RestMethod -Method Get `
		-Uri $localUri `
		-Headers $hashHeadersAthena `
		-ErrorAction Stop 4> $null

	if ($null -eq $resRaw) { return }

	if ($resRaw -is [array]) {
		$resRaw
	}
	elseif (-not ($null -eq $resRaw.value)) {
		$resRaw.value
	}
	elseif (-not ($null -eq $resRaw.tables)) {
		$resRaw.tables
	}
	else {
		$resRaw
	}
}
