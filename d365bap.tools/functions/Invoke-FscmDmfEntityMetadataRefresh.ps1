
<#
    .SYNOPSIS
        Refresh all Data Management Framework entity metadata in a Finance and Operations environment.

    .DESCRIPTION
        Invokes the InitializeDataManagement OData action on the DataManagementDefinitionGroups entity, which refreshes all DMF entity metadata in the Finance and Operations environment. The environment must exist. A failed request stops with a warning.

    .PARAMETER EnvironmentId
        Environment name, environment GUID (PPAC), or LCS environment ID. Must not be empty.

    .EXAMPLE
        PS C:\> Invoke-FscmDmfEntityMetadataRefresh -EnvironmentId "ContosoEnv"

        Refreshes all DMF entity metadata in the environment.
        It uses -EnvironmentId "ContosoEnv" to select the environment.

    .NOTES
        Author: Mötz Jensen (@Splaxi)

    .LINK
        about_d365bap.tools.Fscm
#>
function Invoke-FscmDmfEntityMetadataRefresh {
	[CmdletBinding()]
	[OutputType([void])]
	param (
		[Parameter (Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $EnvironmentId
	)

	begin {
		$envObj = Get-Environment -EnvironmentId $EnvironmentId |
		Select-Object -First 1

		$baseUri = $envObj.FnOEnvUri -replace '.com/', '.com'

		$objSecureToken = Get-BapAccessToken -ResourceUrl $baseUri
		$tokenFnoOdataValue = ConvertFrom-SecureString -AsPlainText `
			-SecureString $objSecureToken

		$hashHeadersFnO = @{
			"Authorization" = "Bearer $($tokenFnoOdataValue)"
			"Content-Type"  = "application/json;charset=utf-8"
		}
	}

	process {
		if (Test-PSFFunctionInterrupt) { return }

		$localUri = $baseUri + '/data/DataManagementDefinitionGroups/Microsoft.Dynamics.DataEntities.InitializeDataManagement'

		Write-PSFMessage -Level Verbose `
			-Message "Invoking the DMF InitializeDataManagement OData action."

		Invoke-RestMethod -Method Post `
			-Uri $localUri `
			-Headers $hashHeadersFnO `
			-Body '{}' `
			-ContentType $hashHeadersFnO.'Content-Type' `
			-StatusCodeVariable statusInit > $null 4> $null

		if (-not ($statusInit -like "2*")) {
			$messageString = "Something went wrong while refreshing the DMF entity metadata in the Dynamics 365 ERP environment. HTTP Status Code: <c='em'>$statusInit</c>. Please investigate."
			Write-PSFMessage -Level Warning `
				-Message $messageString

			Stop-PSFFunction -Message "Stopping because the DMF metadata refresh could not be invoked." `
				-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

			return
		}
	}

	end {

	}
}
