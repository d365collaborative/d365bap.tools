
<#
    .SYNOPSIS
        Add a user to a Finance and Operations environment and assign a security role.

    .DESCRIPTION
        Looks up the person in Entra ID, creates or updates the matching account in a Finance and Operations environment, and assigns the requested access. A failed create, update, or assignment stops the command with a warning.

    .PARAMETER EnvironmentId
        Environment name, PPAC GUID, or LCS ID. Stops with an error when no environment matches.

    .PARAMETER User
        The person to add, by user name, user ID, or UPN. Falls back to UPN when mail is empty.

    .PARAMETER Role
        Security role to assign, by name or ID.

        Default: System user

    .PARAMETER RemapExisting
        Remaps an existing account with the same UserId to the new UPN instead of skipping it.

    .EXAMPLE
        PS C:\> Add-FscmUser -EnvironmentId "ContosoEnv" -User "john.doe"

        Adds john.doe to ContosoEnv with the default role.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -User "john.doe" to identify the person.
        It uses the default -Role "System user".
        It leaves -RemapExisting off, so an existing account is skipped.

    .EXAMPLE
        PS C:\> Add-FscmUser -EnvironmentId "ContosoEnv" -User "john.doe" -Role "Sales tax manager"

        Adds john.doe to ContosoEnv and assigns the Sales tax manager role.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -User "john.doe" to identify the person.
        It uses -Role "Sales tax manager" to pick the security role.
        It leaves -RemapExisting off, so an existing account is skipped.

    .EXAMPLE
        PS C:\> Add-FscmUser -EnvironmentId "ContosoEnv" -User "john.doe" -RemapExisting

        Adds john.doe to ContosoEnv and remaps an existing account.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -User "john.doe" to identify the person.
        It uses the default -Role "System user".
        It uses -RemapExisting to remap the account with the same UserId.

    .NOTES
        Author: Mötz Jensen (@Splaxi)

    .LINK
        about_d365bap.tools.Fscm
#>
function Add-FscmUser {
	[Diagnostics.CodeAnalysis.SuppressMessageAttribute("PSUseShouldProcessForStateChangingFunctions", "")]
	[CmdletBinding()]
	[OutputType([void])]
	param (
		[Parameter (Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $EnvironmentId,

		[Parameter (Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $User,

		[string] $Role = "System user",

		[switch] $RemapExisting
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

		$usrObj = Get-GraphUser `
			-User $User

		if ($null -eq $usrObj) {
			$messageString = "The supplied User: <c='em'>$User</c> didn't return any matching user details in Azure AD / Entra ID. Please verify that the User is correct - try running the <c='em'>Get-AzADUser</c> cmdlet."
			Write-PSFMessage -Level Important `
				-Message $messageString

			Stop-PSFFunction -Message "Stopping because user was NOT found based on the UPN." `
				-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

			return
		}

		if (Test-PSFFunctionInterrupt) { return }

		$objSecRole = Get-FscmSecurityRole `
			-EnvironmentId $envObj.PpacEnvId `
			-Name $Role |
		Select-Object -First 1

		if ($null -eq $objSecRole) {
			$messageString = "The supplied Role Name / Id: <c='em'>$Role</c> didn't return any matching Security Role in the Dynamics 365 ERP environment. Please verify that the Role Name / Id is correct - try running the <c='em'>Get-FscmSecurityRole</c> cmdlet."
			Write-PSFMessage -Level Important `
				-Message $messageString

			Stop-PSFFunction -Message "Stopping because Security Role was NOT found based on the Role Name / Id." `
				-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

			return
		}

		if (Test-PSFFunctionInterrupt) { return }

		$colUsers = Get-FscmUser `
			-EnvironmentId $envObj.PpacEnvId
	}

	process {
		if (Test-PSFFunctionInterrupt) { return }

		$objMatchedUser = $colUsers |
		Where-Object {
			($_.Upn -eq $usrObj.userPrincipalName) `
				-or ($_.Upn -eq $usrObj.mail)
		} | Select-Object -First 1

		if ($null -eq $objMatchedUser) {
			$effectiveMail = $usrObj.mail
			if ([System.String]::IsNullOrEmpty($effectiveMail)) {
				$effectiveMail = $usrObj.userPrincipalName
			}

			$tenantExternal = ''
			$tmpId = $effectiveMail.Split('@')[0]

			if (($tmpId -in $colUsers.UserId) `
					-and (-not $RemapExisting)) {
				$messageString = "The user: <c='em'>$($usrObj.userPrincipalName) | $($usrObj.mail)</c> was not found as a user in the Dynamics 365 ERP environment based on the UPN. However, a user with the same UserId: <c='em'>$tmpId</c> exists in the environment. Skipping the user - if you want to remap the existing user to the new UPN, please run the command with the <c='em'>-RemapExisting</c> switch."
				Write-PSFMessage -Level Warning `
					-Message $messageString

				Stop-PSFFunction -Message "Stopping because user with same UserId already exists and -RemapExisting switch was not used." `
					-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

				return
			}

			if ($usrObj.userPrincipalName -ne $effectiveMail) {
				$tenantExternal = $effectiveMail.Split('@')[1] + "/"
			}

			if ($tmpId -in $colUsers.UserId) {
				$payloadUser = [PsCustomObject][ordered]@{
					"NetworkDomain" = 'https://sts.windows.net/{0}' `
						-f $tenantExternal
					"UserName"      = $usrObj.displayName
					"Email"         = $effectiveMail
					"Alias"         = $effectiveMail
					"Enabled"       = $true
				} | ConvertTo-Json

				$hashParmsUser = @{
					Method = "Patch"
					Uri    = $baseUri + "/data/SystemUsers(UserID='$tmpId')"
				}
			}
			else {
				$payloadUser = [PsCustomObject][ordered]@{
					"UserID"            = $effectiveMail.Split('@')[0]
					"NetworkDomain"     = 'https://sts.windows.net/{0}' `
						-f $tenantExternal
					"UserInfo_language" = "en-us"
					"Helplanguage"      = "en-us"
					"UserName"          = $usrObj.displayName
					"Email"             = $effectiveMail
					"Company"           = "DAT"
					"Alias"             = $effectiveMail
					"AccountType"       = "ClaimsUser"
					"Theme"             = "Theme1"
					"Enabled"           = $true
				} | ConvertTo-Json

				$hashParmsUser = @{
					Method = "Post"
					Uri    = $baseUri + "/data/SystemUsers"
				}
			}

			Invoke-RestMethod @hashParmsUser `
				-Headers $hashHeadersFnO `
				-Body $payloadUser `
				-ContentType $hashHeadersFnO.'Content-Type' `
				-StatusCodeVariable statusUser > $null 4> $null

			if (-not ($statusUser -like "2*") ) {
				$messageString = "Something went wrong when creating/updating the user: <c='em'>$($usrObj.userPrincipalName)</c> in the Dynamics 365 ERP environment. HTTP Status Code: <c='em'>$statusUser</c>. Please investigate."
				Write-PSFMessage -Level Warning `
					-Message $messageString

				Stop-PSFFunction -Message "Stopping because user could not be created/updated." `
					-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

				return
			}
		}

		$colUsers = Get-FscmUser `
			-EnvironmentId $envObj.PpacEnvId

		$colAssignedUsers = Get-FscmSecurityRoleMember `
			-EnvironmentId $envObj.PpacEnvId `
			-Role $objSecRole.FscmRoleId

		$objMatchedUser = $colUsers |
		Where-Object {
			($_.Upn -eq $usrObj.userPrincipalName) `
				-or ($_.Upn -eq $usrObj.mail)
		} | Select-Object -First 1

		if ($null -eq $objMatchedUser) {
			$messageString = "The user: <c='em'>$($usrObj.userPrincipalName)</c> was expected to be found as a user in the Dynamics 365 ERP environment based on the UPN after the creation/update, but was not found. Please verify that the user was created/updated successfully and investigate."
			Write-PSFMessage -Level Warning `
				-Message $messageString

			Stop-PSFFunction -Message "Stopping because user was NOT found based on the UPN after creation/update." `
				-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

			return
		}

		if ($objMatchedUser.FscmUserId -in $colAssignedUsers.FscmUserId) {
			return
		}

		if ($objMatchedUser.FscmUserId -eq 'Admin') {
			return
		}

		$payload = [PsCustomObject][ordered]@{
			"SecurityRoleIdentifier" = $objSecRole.FscmRoleId
			"UserId"                 = $objMatchedUser.FscmUserId
			"AssignmentStatus"       = "Enabled"
			"AssignmentMode"         = "Manual"
			"SecurityRoleName"       = $objSecRole.Name
			"UserLicenseType"        = $objSecRole.License
		} | ConvertTo-Json

		Invoke-RestMethod -Method Post `
			-Uri ($baseUri + '/data/SecurityUserRoles') `
			-Headers $hashHeadersFnO `
			-Body $payload `
			-ContentType $hashHeadersFnO.'Content-Type' `
			-StatusCodeVariable statusUserRoleMapping > $null 4> $null

		if (-not ($statusUserRoleMapping -like "2*") ) {
			$messageString = "Something went wrong when assigning the user: <c='em'>$($objMatchedUser.Upn)</c> to the role: <c='em'>$($objSecRole.Name)</c> in the Dynamics 365 ERP environment. HTTP Status Code: <c='em'>$statusUserRoleMapping</c>. Please investigate."
			Write-PSFMessage -Level Warning `
				-Message $messageString

			Stop-PSFFunction -Message "Stopping because user could not be assigned to the role." `
				-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

			return
		}
	}

	end {

	}
}
