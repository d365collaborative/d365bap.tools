
<#
    .SYNOPSIS
        Assigns one or more security roles to a member in a Dynamics 365 ERP environment.

    .DESCRIPTION
        Adds a member to security roles in a Dynamics 365 ERP environment. Invalid names and failed assignments are skipped with a message.

    .PARAMETER EnvironmentId
        Environment name, GUID (PPAC), or LCS id. Stops when no environment matches.

    .PARAMETER User
        UPN or Dynamics 365 ERP user id of the person to assign.

    .PARAMETER Role
        One or more security role names. Each name must exist in the environment.

    .EXAMPLE
        PS C:\> Add-FscmSecurityRoleMember -EnvironmentId "env-123" -User "alice" -Role "Sales Clerk"

        Assigns alice to the Sales Clerk security role.
        It uses -EnvironmentId to pick the target environment.
        It uses -User to match a person by UPN or user id.
        It uses -Role to name the security role to assign.

    .EXAMPLE
        PS C:\> Add-FscmSecurityRoleMember -EnvironmentId "env-123" -User "alice@contoso.com" -Role "Sales Clerk", "Sales Manager"

        Assigns one person to two security roles.
        It uses -EnvironmentId to pick the target environment.
        It uses -User to match a person by UPN or user id.
        It uses -Role with several names to assign each one.

    .NOTES
        Author: Mötz Jensen (@Splaxi)

    .LINK
        about_d365bap.tools.Fscm
#>
function Add-FscmSecurityRoleMember {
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

		[Parameter (Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string[]] $Role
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

		$colSecurityRoles = Get-FscmSecurityRole `
			-EnvironmentId $envObj.PpacEnvId

		if (Test-PSFFunctionInterrupt) { return }

		$objUser = Get-FscmUser `
			-EnvironmentId $envObj.PpacEnvId `
			-User $User | `
			Select-Object -First 1

		if (Test-PSFFunctionInterrupt) { return }

		if ($null -eq $objUser) {
			$messageString = "The supplied User: <c='em'>$User</c> is not an user in the Dynamics 365 ERP environment. Please verify that the user exists in the environment - try running the <c='em'>Get-FscmUser</c> cmdlet."
			Write-PSFMessage -Level Important `
				-Message $messageString

			Stop-PSFFunction -Message "Stopping because user was NOT found based on the UPN." `
				-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

			return
		}
	}

	process {
		if (Test-PSFFunctionInterrupt) { return }

		foreach ($itemRoleName in $role) {
			$tmpRoleObj = $colSecurityRoles | `
				Where-Object Name -eq $itemRoleName | `
				Select-Object -First 1

			if ($null -eq $tmpRoleObj) {
				$messageString = "The supplied RoleName: <c='em'>$itemRoleName</c> is not a valid Security Role in the Dynamics 365 ERP environment. Please verify that the role exists in the environment - try running the <c='em'>Get-FscmSecurityRole</c> cmdlet."
				Write-PSFMessage -Level Important `
					-Message $messageString

				continue
			}

			$tmpColAssignedUsers = Get-FscmSecurityRoleMember `
				-EnvironmentId $envObj.PpacEnvId `
				-Role $tmpRoleObj.FscmRoleId

			if ($objUser.FscmUserId -in $tmpColAssignedUsers.FscmUserId) {
				continue
			}

			if ($objUser.FscmUserId -eq 'Admin') {
				continue
			}

			$payload = [PsCustomObject][ordered]@{
				"SecurityRoleIdentifier" = $tmpRoleObj.FscmRoleId
				"UserId"                 = $objUser.FscmUserId
				"AssignmentStatus"       = "Enabled"
				"AssignmentMode"         = "Manual"
				"SecurityRoleName"       = $tmpRoleObj.Name
				"UserLicenseType"        = $tmpRoleObj.License
			} | ConvertTo-Json

			Invoke-RestMethod -Method Post `
				-Uri ($baseUri + '/data/SecurityUserRoles') `
				-Headers $hashHeadersFnO `
				-Body $payload `
				-ContentType $hashHeadersFnO.'Content-Type' `
				-StatusCodeVariable statusUserRoleMapping > $null 4> $null

			if (-not ($statusUserRoleMapping -like "2*") ) {
				$messageString = "Something went wrong when assigning the user: <c='em'>$($objUser.FscmUserId) - $($objUser.Upn)</c> to the role: <c='em'>$($tmpRoleObj.Name)</c> in the Dynamics 365 ERP environment. HTTP Status Code: <c='em'>$statusUserRoleMapping</c>. Please investigate."
				Write-PSFMessage -Level Warning `
					-Message $messageString

				continue
			}
		}
	}

	end {

	}
}
