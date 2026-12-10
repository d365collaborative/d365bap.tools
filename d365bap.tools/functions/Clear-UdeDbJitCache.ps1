
<#
    .SYNOPSIS
        Clears the JIT cache for the UDE database.

    .DESCRIPTION
        Removes expired JIT cache entries and their stored SSMS credentials. It can also reset the cache and remove the stored credentials for Spartan jit users.

    .PARAMETER Force
        Resets the JIT cache and removes stored SSMS credentials for Spartan jit users.

    .EXAMPLE
        PS C:\> Clear-UdeDbJitCache

        It removes stored SSMS credentials for expired JIT entries.

    .EXAMPLE
        PS C:\> Clear-UdeDbJitCache -Force

        It uses -Force to reset the JIT cache.
        It removes stored SSMS credentials for Spartan jit users.

    .NOTES
        Author: Mötz Jensen (@Splaxi)

    .LINK
        about_d365bap.tools.Ude
#>
function Clear-UdeDbJitCache {
	[CmdletBinding()]
	[OutputType([void])]
	param (
		[switch] $Force
	)

	begin {
		if ($null -eq (Get-Module TUN.CredentialManager -ListAvailable)) {
			Write-PSFMessage -Level Important `
				-Message "This cmdlet needs the <c='em'>TUN.CredentialManager</c> module. Please install it from the PowerShell Gallery with <c='em'>Install-Module -Name TUN.CredentialManager</c> and try again."

			Stop-PSFFunction -Message "Stopping because the TUN.CredentialManager module is not available."

			return
		}

		if (Test-PSFFunctionInterrupt) { return }

		Import-Module TUN.CredentialManager
	}

	process {
		if (Test-PSFFunctionInterrupt) { return }

		if ($Force) {
			Set-PSFConfig -FullName "d365bap.tools.ude.dbjit.cache" `
				-Value @{}

			Register-PSFConfig -FullName "d365bap.tools.ude.dbjit.cache" `
				-Scope UserDefault

			$colCreds = (Get-StoredCredential -AsCredentialObject) |
			Where-Object TargetName -like '*SSMS*'
			foreach ($itemCred in $colCreds) {
				if ((-not ($itemCred.TargetName -like "*spartan*"))) { continue }
				if ((-not ($itemCred.UserName -like "jit*"))) { continue }

				Remove-StoredCredential -Target $itemCred.TargetName > $null
			}
			return
		}

		$now = Get-Date

		$hashCredentials = [hashtable](Get-PSFConfigValue -FullName "d365bap.tools.ude.dbjit.cache")
		$colCreds = (Get-StoredCredential -AsCredentialObject) |
		Where-Object TargetName -like '*SSMS*'

		$colKeys = @(
			foreach ($itemCredential in $hashCredentials.GetEnumerator()) {
				if ($itemCredential.Value.Expiration -lt $now) {

					$tmpRemove = @(
						$colCreds |
						Where-Object UserName -eq $($itemCredential.Value.Username) |
						Select-Object -ExpandProperty TargetName
					)

					foreach ($itemTarget in $tmpRemove) {
						Remove-StoredCredential -Target $itemTarget > $null
					}

					$itemCredential.Key
				}
			}
		)

		foreach ($itemKey in $colKeys) {
			$hashCredentials.Remove($itemKey) > $null
		}

		Set-PSFConfig -FullName "d365bap.tools.ude.dbjit.cache" `
			-Value $hashCredentials

		Register-PSFConfig -FullName "d365bap.tools.ude.dbjit.cache" `
			-Scope UserDefault
	}
}
