
<#
    .SYNOPSIS
        Creates users from an Entra group and assigns them a security role.

    .DESCRIPTION
        Creates users in the selected Dynamics 365 ERP environment from the members of an Entra group, then grants them access.

        The environment lookup stops with an error when no environment matches.

    .PARAMETER EnvironmentId
        Environment name, GUID (PPAC id), or LCS environment id.

    .PARAMETER SecurityGroup
        Name or id of the Entra group to read members from.

    .PARAMETER Role
        Name or id of the security role to assign.

        Default: System user

    .PARAMETER RemapExisting
        Remap an existing user with the same UserId to the new UPN.

    .EXAMPLE
        PS C:\> Add-FscmUserFromSecurityGroup -EnvironmentId "env-123" -SecurityGroup "Contoso Sales Team" -Role "Sales Clerk"

        It creates users from the group members.
        It uses -EnvironmentId to select the environment.
        It uses -SecurityGroup to select the Entra group.
        It uses -Role to assign the "Sales Clerk" role.
        It skips remapping because -RemapExisting is not set.

    .EXAMPLE
        PS C:\> Add-FscmUserFromSecurityGroup -EnvironmentId "env-123" -SecurityGroup "Contoso Sales Team" -Role "Sales Clerk" -RemapExisting

        It creates users from the group members.
        It uses -EnvironmentId to select the environment.
        It uses -SecurityGroup to select the Entra group.
        It uses -Role to assign the "Sales Clerk" role.
        It remaps an existing user when -RemapExisting is set.

    .NOTES
        Author: Mötz Jensen (@Splaxi)

    .LINK
        about_d365bap.tools.Fscm
#>
function Add-FscmUserFromSecurityGroup {
	[Diagnostics.CodeAnalysis.SuppressMessageAttribute("PSUseShouldProcessForStateChangingFunctions", "")]
	[CmdletBinding()]
	[OutputType([void])]
	param (
		[Parameter (Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $EnvironmentId,

		[Parameter (Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $SecurityGroup,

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

		$secGrp = Get-GraphGroup `
			-Group $SecurityGroup

		if (Test-PSFFunctionInterrupt) { return }

		$colMembers = Get-GraphGroupMember `
			-Group $secGrp.id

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

		foreach ($itemUsr in $colMembers) {
			$tmpMatchedUser = $colUsers |
			Where-Object {
				($_.Upn -eq $itemUsr.userPrincipalName) `
					-or ($_.Upn -eq $itemUsr.mail)
			} | Select-Object -First 1

			if ($null -eq $tmpMatchedUser) {
				$tenantExternal = ''
				$tmpMail = ''

				if ($null -eq $itemUsr.mail) {
					$tmpId = $itemUsr.userPrincipalName.Split('@')[0]
					$tmpMail = $itemUsr.userPrincipalName
				}
				else {
					$tmpId = $itemUsr.mail.Split('@')[0]
					$tmpMail = $itemUsr.mail
				}

				if (($tmpId -in $colUsers.UserId) `
						-and (-not $RemapExisting)) {
					$messageString = "The member: <c='em'>$($itemUsr.userPrincipalName) | $($itemUsr.mail)</c> from the Security Group: <c='em'>$($secGrp.displayName)</c> was not found as a user in the Dynamics 365 ERP environment based on the UPN. However, a user with the same UserId: <c='em'>$tmpId</c> exists in the environment. Skipping the user - if you want to remap the existing user to the new UPN, please run the command with the <c='em'>-RemapExisting</c> switch."
					Write-PSFMessage -Level Warning `
						-Message $messageString

					continue
				}

				if ((-not [System.String]::IsNullOrEmpty($itemUsr.mail)) `
						-and ($itemUsr.mail -ne $itemUsr.userPrincipalName)) {

					$tenantExternal = $itemUsr.mail.Split('@')[1] + "/"
				}

				if ($tmpId -in $colUsers.UserId) {
					$payloadUser = [PsCustomObject][ordered]@{
						"NetworkDomain" = 'https://sts.windows.net/{0}' `
							-f $tenantExternal
						"UserName"      = $itemUsr.displayName
						"Email"         = $tmpMail
						"Alias"         = $tmpMail
						"Enabled"       = $true
					} | ConvertTo-Json

					$tmpParmsUser = @{
						Method = "Patch"
						Uri    = $baseUri + "/data/SystemUsers(UserID='$tmpId')"
					}
				}
				else {
					$payloadUser = [PsCustomObject][ordered]@{
						"UserID"            = $tmpMail.Split('@')[0]
						"NetworkDomain"     = 'https://sts.windows.net/{0}' `
							-f $tenantExternal
						"UserInfo_language" = "en-us"
						"Helplanguage"      = "en-us"
						"UserName"          = $itemUsr.displayName
						"Email"             = $tmpMail
						"Company"           = "DAT"
						"Alias"             = $tmpMail
						"AccountType"       = "ClaimsUser"
						"Theme"             = "Theme1"
						"Enabled"           = $true
					} | ConvertTo-Json

					$tmpParmsUser = @{
						Method = "Post"
						Uri    = $baseUri + "/data/SystemUsers"
					}
				}

				Invoke-RestMethod @tmpParmsUser `
					-Headers $hashHeadersFnO `
					-Body $payloadUser `
					-ContentType $hashHeadersFnO.'Content-Type' `
					-StatusCodeVariable statusUser > $null 4> $null

				if (-not ($statusUser -like "2*") ) {
					$messageString = "Something went wrong when creating/updating the user: <c='em'>$tmpMail</c> in the Dynamics 365 ERP environment. HTTP Status Code: <c='em'>$statusUser</c>. Please investigate."
					Write-PSFMessage -Level Warning `
						-Message $messageString

					continue
				}
			}
		}

		$colUsers = Get-FscmUser `
			-EnvironmentId $envObj.PpacEnvId

		$colAssignedUsers = Get-FscmSecurityRoleMember `
			-EnvironmentId $envObj.PpacEnvId `
			-Role $objSecRole.FscmRoleId

		foreach ($itemUsr in $colMembers) {
			$tmpMatchedUser = $colUsers |
			Where-Object {
				($_.Upn -eq $itemUsr.userPrincipalName) `
					-or ($_.Upn -eq $itemUsr.mail)
			} | Select-Object -First 1

			if ($null -eq $tmpMatchedUser) {
				continue
			}

			if ($tmpMatchedUser.FscmUserId -in $colAssignedUsers.FscmUserId) {
				continue
			}

			if ($tmpMatchedUser.FscmUserId -eq 'Admin') {
				continue
			}

			$payload = [PsCustomObject][ordered]@{
				"SecurityRoleIdentifier" = $objSecRole.FscmRoleId
				"UserId"                 = $tmpMatchedUser.FscmUserId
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
				$messageString = "Something went wrong when assigning the user: <c='em'>$($tmpMatchedUser.Upn)</c> to the role: <c='em'>$($objSecRole.Name)</c> in the Dynamics 365 ERP environment. HTTP Status Code: <c='em'>$statusUserRoleMapping</c>. Please investigate."
				Write-PSFMessage -Level Warning `
					-Message $messageString

				continue
			}
		}
	}

	end {

	}
}
