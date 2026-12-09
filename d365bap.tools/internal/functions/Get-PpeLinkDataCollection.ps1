<#
    .SYNOPSIS
        Get a paginated Dataverse collection.

    .DESCRIPTION
        Reads every page of a Dataverse Web API request and follows the continuation links.
        It refuses a continuation URL that leaves the environment.

    .PARAMETER BaseUri
        Base URL of the Dataverse environment.

    .PARAMETER Headers
        Request headers, including the authorization header.

    .PARAMETER Query
        Web API query relative to /api/data/v9.2/.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataCollection -BaseUri $baseUri -Headers $hashHeaders -Query "synapselinkprofiles"

        Returns every Synapse Link profile record.
        It uses -BaseUri to select the Dataverse environment.
        It uses -Headers for the authenticated request.
        It uses -Query to select the collection.

    .NOTES
        Author: Mötz Jensen (@Splaxi)
#>
function Get-PpeLinkDataCollection {
	[CmdletBinding()]
	[OutputType([PSCustomObject])]
	param (
		[string] $BaseUri,

		[hashtable] $Headers,

		[string] $Query
	)

	$baseAddress = [uri] $BaseUri
	$nextUri = [uri] ($BaseUri + '/api/data/v9.2/' + $Query)
	while ($nextUri) {
		if (($nextUri.Scheme -ne $baseAddress.Scheme) `
				-or ($nextUri.Authority -ne $baseAddress.Authority)) {
			throw 'Dataverse returned a continuation URL outside the environment.'
		}

		$page = Invoke-RestMethod -Method Get `
			-Uri $nextUri `
			-Headers $Headers `
			-ErrorAction Stop 4> $null

		$page.value
		$nextUri = if ($page.'@odata.nextLink') { [uri]::new($nextUri, $page.'@odata.nextLink') }
	}
}
