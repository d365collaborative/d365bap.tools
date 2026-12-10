
<#
    .SYNOPSIS
        Add a registered Entra (AAD) application to a Finance and Operations environment.

    .DESCRIPTION
        Registers an Entra (Azure AD) application in a Finance and Operations environment by creating a SysAADClients record. It validates the user and checks for duplicates, warns if registration fails, and returns the app.

    .PARAMETER EnvironmentId
        Environment to register in: name, PPAC GUID or LCS ID. Stops with an error if none matches.

    .PARAMETER ClientId
        The Entra application (client) ID to register. It must not already exist in the environment.

    .PARAMETER Name
        Display name of the registered application. Defaults to the client ID when omitted.

    .PARAMETER MappedUser
        Finance and Operations user to map to: user name, user ID or UPN. Must exist.

    .EXAMPLE
        PS C:\> Add-FscmEntraApplication -EnvironmentId "ContosoEnv" -ClientId "00000000-0000-0000-0000-000000000001" -MappedUser "svc-integration"

        Registers a service account application in ContosoEnv.
        It uses -EnvironmentId "ContosoEnv".
        It uses -ClientId "00000000-0000-0000-0000-000000000001".
        It uses -MappedUser "svc-integration".
        It uses the default -Name, the client ID.

    .EXAMPLE
        PS C:\> Add-FscmEntraApplication -EnvironmentId "ContosoEnv" -ClientId "00000000-0000-0000-0000-000000000001" -MappedUser "svc-integration@contoso.com"

        Registers the application for a user with a UPN.
        It uses -EnvironmentId "ContosoEnv".
        It uses -ClientId "00000000-0000-0000-0000-000000000001".
        It uses -MappedUser "svc-integration@contoso.com".
        It uses the default -Name, the client ID.

    .EXAMPLE
        PS C:\> Add-FscmEntraApplication -EnvironmentId "ContosoEnv" -ClientId "00000000-0000-0000-0000-000000000001" -Name "Contoso Integration App" -MappedUser "svc-integration"

        Registers the application with a display name.
        It uses -EnvironmentId "ContosoEnv".
        It uses -ClientId "00000000-0000-0000-0000-000000000001".
        It uses -Name "Contoso Integration App".
        It uses -MappedUser "svc-integration".

    .NOTES
        Author: Mötz Jensen (@Splaxi)

    .LINK
        about_d365bap.tools.Fscm
#>
function Add-FscmEntraApplication {
	[Diagnostics.CodeAnalysis.SuppressMessageAttribute("PSUseShouldProcessForStateChangingFunctions", "")]
	[CmdletBinding()]
	[OutputType('D365Bap.Tools.FscmEntraApplication')]
	param (
		[Parameter (Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $EnvironmentId,

		[Parameter (Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $ClientId,

		[string] $Name,

		[Parameter (Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $MappedUser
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

		$objUser = Get-FscmUser `
			-EnvironmentId $envObj.PpacEnvId `
			-User $MappedUser | `
			Select-Object -First 1

		if (Test-PSFFunctionInterrupt) { return }

		if ($null -eq $objUser) {
			$messageString = "The supplied MappedUser: <c='em'>$MappedUser</c> is not a user in the Finance and Operations environment. Please verify that the user exists - try running the <c='em'>Get-FscmUser</c> cmdlet."
			Write-PSFMessage -Level Important `
				-Message $messageString

			Stop-PSFFunction -Message "Stopping because user was NOT found based on the supplied value." `
				-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

			return
		}

		$objExistingApp = Get-FscmEntraApplication `
			-EnvironmentId $envObj.PpacEnvId `
			-ClientId $ClientId | `
			Select-Object -First 1

		if (Test-PSFFunctionInterrupt) { return }

		if (-not ($null -eq $objExistingApp)) {
			$messageString = "The supplied ClientId: <c='em'>$ClientId</c> is already registered in the Finance and Operations environment. Please verify that the ClientId is correct - try running the <c='em'>Get-FscmEntraApplication</c> cmdlet."
			Write-PSFMessage -Level Important `
				-Message $messageString

			Stop-PSFFunction -Message "Stopping because Entra application already exists." `
				-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

			return
		}
	}

	process {
		if (Test-PSFFunctionInterrupt) { return }

		if ([string]::IsNullOrEmpty($Name)) {
			$Name = $ClientId
		}

		$payload = [PsCustomObject][ordered]@{
			"AADClientId" = $ClientId
			"UserId"      = $objUser.FscmUserId
			"Name"        = $Name
		} | ConvertTo-Json

		Invoke-RestMethod -Method Post `
			-Uri ($baseUri + '/data/SysAADClients') `
			-Headers $hashHeadersFnO `
			-Body $payload `
			-ContentType $hashHeadersFnO.'Content-Type' `
			-StatusCodeVariable statusAddApp > $null 4> $null

		if (-not ($statusAddApp -like "2*")) {
			$messageString = "Something went wrong when registering the Entra application: <c='em'>$ClientId</c> mapped to user: <c='em'>$($objUser.FscmUserId)</c>. HTTP Status Code: <c='em'>$statusAddApp</c>. Please investigate."
			Write-PSFMessage -Level Warning `
				-Message $messageString
		}

		Get-FscmEntraApplication `
			-EnvironmentId $envObj.PpacEnvId `
			-ClientId $ClientId
	}

	end {

	}
}
