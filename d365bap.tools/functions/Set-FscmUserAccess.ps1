
<#
    .SYNOPSIS
        Enable or disable user access in a Dynamics 365 Finance & Operations environment

    .DESCRIPTION
        Updates the access flag for accounts in the SystemUsers OData endpoint of a Dynamics 365 Finance & Operations (FSCM) environment.

        Each account is matched by FscmUserId, UPN, alias, email address, or display name.

    .PARAMETER EnvironmentId
        The id of the environment to update.

        Get valid ids from Get-BapEnvironment.

    .PARAMETER User
        One or more users. Each value matches FscmUserId, UPN, alias, email, or name, in that order.

    .PARAMETER Enabled
        Switch to enable the account.

        Omit it (default) to disable the account.

    .EXAMPLE
        PS C:\> Set-FscmUserAccess -EnvironmentId "eec2c631-a3ec-4b02-8ebc-b67f89e77ba0" -User "john.doe@contoso.com" -Enabled

        Enables the account in the specified environment.
        It uses -EnvironmentId eec2c631-a3ec-4b02-8ebc-b67f89e77ba0.
        It uses -User john.doe@contoso.com.
        It uses -Enabled to grant access.

    .EXAMPLE
        PS C:\> Set-FscmUserAccess -EnvironmentId "eec2c631-a3ec-4b02-8ebc-b67f89e77ba0" -User "john.doe@contoso.com"

        Disables the account in the specified environment.
        It uses -EnvironmentId eec2c631-a3ec-4b02-8ebc-b67f89e77ba0.
        It uses -User john.doe@contoso.com.
        It omits -Enabled, so the account is disabled.

    .EXAMPLE
        PS C:\> Set-FscmUserAccess -EnvironmentId "eec2c631-a3ec-4b02-8ebc-b67f89e77ba0" -User "john.doe@contoso.com","jane.doe@contoso.com" -Enabled

        Enables two accounts in the specified environment.
        It uses -EnvironmentId eec2c631-a3ec-4b02-8ebc-b67f89e77ba0.
        It uses -User for both accounts.
        It uses -Enabled to grant access.

    .NOTES
        Author: Mötz Jensen (@Splaxi)

    .LINK
        about_d365bap.tools.Fscm
#>
function Set-FscmUserAccess {
	[Diagnostics.CodeAnalysis.SuppressMessageAttribute("PSUseShouldProcessForStateChangingFunctions", "")]
	[CmdletBinding()]
	[OutputType([void])]
	param (
		[Parameter (Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $EnvironmentId,

		[Parameter (Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string[]] $User,

		[switch] $Enabled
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

		$colUsers = Get-FscmUser `
			-EnvironmentId $envObj.PpacEnvId
	}

	process {
		if (Test-PSFFunctionInterrupt) { return }

		foreach ($itemUpn in $User) {
			$tmpMatchedUser = $colUsers |
			Where-Object {
				($_.FscmUserId -eq $itemUpn) `
					-or ($_.Upn -eq $itemUpn) `
					-or ($_.Alias -eq $itemUpn) `
					-or ($_.Email -eq $itemUpn) `
					-or ($_.Name -eq $itemUpn)
			} | Select-Object -First 1

			if ($null -eq $tmpMatchedUser) {
				$messageString = "The supplied User: <c='em'>$itemUpn</c> didn't return any matching user details in the Dynamics 365 ERP environment. Please verify that the User is correct - try running the <c='em'>Get-FscmUser</c> cmdlet."
				Write-PSFMessage -Level Important `
					-Message $messageString

				continue
			}

			$tmpId = $tmpMatchedUser.UserId

			$payloadUser = [PsCustomObject][ordered]@{
				"Enabled" = [bool]$Enabled
			} | ConvertTo-Json

			$tmpParmsUser = @{
				Method = "Patch"
				Uri    = $baseUri + "/data/SystemUsers(UserID='$tmpId')"
			}

			Invoke-RestMethod @tmpParmsUser `
				-Headers $hashHeadersFnO `
				-Body $payloadUser `
				-ContentType $hashHeadersFnO.'Content-Type' `
				-StatusCodeVariable statusUser > $null 4> $null

			if (-not ($statusUser -like "2*") ) {
				$messageString = "Something went wrong when updating the user: <c='em'>$itemUpn</c> in the Dynamics 365 ERP environment. HTTP Status Code: <c='em'>$statusUser</c>. Please investigate."
				Write-PSFMessage -Level Warning `
					-Message $messageString

				Stop-PSFFunction -Message "Stopping because user could not be updated." `
					-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

				return
			}
		}
	}

	end {

	}
}
