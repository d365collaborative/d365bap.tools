<#
    .SYNOPSIS
        Starts a Finance and Operations partial copy.

    .DESCRIPTION
        Starts a partial copy into a target sandbox and keeps only recent transactions.
        The target environment is overwritten.

    .PARAMETER SourceEnvironmentId
        Environment to copy from. Accepts a name, PPAC GUID, or LCS id.

    .PARAMETER TargetEnvironmentId
        Sandbox environment to overwrite. Accepts a name, PPAC GUID, or LCS id.

    .PARAMETER RetentionDays
        Days of the most recent transaction data to keep. Valid values are 1 to 365.

        Default: 30

    .EXAMPLE
        PS C:\> Start-PpacFinOpsPartialCopy -SourceEnvironmentId "contoso-source-01" -TargetEnvironmentId "contoso-target-01" -RetentionDays 30

        Starts a partial copy and keeps 30 days of transactions.
        It uses -SourceEnvironmentId to pick the environment to copy from.
        It uses -TargetEnvironmentId to pick the sandbox to overwrite.
        It uses -RetentionDays to keep the last 30 days of transactions.

    .EXAMPLE
        PS C:\> Start-PpacFinOpsPartialCopy -SourceEnvironmentId "contoso-source-01" -TargetEnvironmentId "contoso-target-01" -RetentionDays 7 -WhatIf

        Previews the copy without starting it.
        It uses -SourceEnvironmentId to pick the environment to copy from.
        It uses -TargetEnvironmentId to pick the sandbox to overwrite.
        It uses -RetentionDays to keep the last 7 days of transactions.
        It uses -WhatIf to show the action instead of running it.

    .NOTES
        Author: d365bap.tools contributors

    .LINK
        about_d365bap.tools.Operations
#>
function Start-PpacFinOpsPartialCopy {
	[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
	[OutputType('D365Bap.Tools.PpacFinOpsCopyOperation')]
	param (
		[Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $SourceEnvironmentId,

		[Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $TargetEnvironmentId,

		[ValidateRange(1, 365)]
		[int] $RetentionDays = 30
	)

	begin {
		$apiBase = 'https://api.powerplatform.com/environmentmanagement/environments'
		$apiVersion = $script:BapApiVersions.PowerPlatform

		$objSecureToken = Get-BapAccessToken -PowerPlatform
		$tokenValue = ConvertFrom-SecureString -AsPlainText `
			-SecureString $objSecureToken

		$hashHeadersPpac = @{
			"Authorization" = "Bearer $($tokenValue)"
		}
	}

	process {
		$envObjSource = Get-Environment `
			-EnvironmentId $SourceEnvironmentId `
			-Unified `
			-VersionDetails |
		Select-Object -First 1
		$envObjTarget = Get-Environment `
			-EnvironmentId $TargetEnvironmentId `
			-Unified `
			-VersionDetails |
		Select-Object -First 1

		if ($envObjSource.PpacEnvId -eq $envObjTarget.PpacEnvId) {
			$messageString = "The source and target environments are the same (<c='em'>$($envObjSource.PpacEnvName)</c>). Please supply two different environments."

			Write-PSFMessage -Level Important `
				-Message $messageString

			Stop-PSFFunction -Message "Stopping because the source and target environment are identical." `
				-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

			return
		}

		if ((-not [string]::IsNullOrWhiteSpace($envObjTarget.DeployType)) `
				-and ($envObjTarget.DeployType -notmatch 'Sandbox')) {
			$messageString = "The target environment <c='em'>$($envObjTarget.PpacEnvName)</c> is not a sandbox (<c='em'>$($envObjTarget.DeployType)</c>). A partial copy can only overwrite a sandbox."

			Write-PSFMessage -Level Important `
				-Message $messageString

			Stop-PSFFunction -Message "Stopping because the target environment is not a sandbox." `
				-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

			return
		}

		$payload = [PSCustomObject][ordered]@{
			sourceEnvironmentId = "$($envObjSource.PpacEnvId)"
			copyType            = 'Full'
			copyOptions         = [PSCustomObject][ordered]@{
				executeAdvancedCopyForFinanceAndOperations = $true
				transactionDataRetentionDays               = $RetentionDays
			}
		} | ConvertTo-Json -Depth 10

		$localUri = '{0}/{1}/copy?api-version={2}' `
			-f $apiBase, `
			$envObjTarget.PpacEnvId, `
			$apiVersion

		$preview = "Copy '$($envObjSource.PpacEnvName)' to '$($envObjTarget.PpacEnvName)' and keep $RetentionDays days of transactions."
		$shouldAffected = "environment '$($envObjTarget.PpacEnvName)'"
		$shouldLabel = "Overwrite with a partial copy keeping $RetentionDays days of transactions"

		if (-not $PSCmdlet.ShouldProcess($shouldAffected, $shouldLabel)) {
			$preview
			return
		}

		$response = Invoke-WebRequest -Method Post `
			-Uri $localUri `
			-Headers $hashHeadersPpac `
			-ContentType 'application/json' `
			-Body $payload `
			-SkipHttpErrorCheck

		$correlationId = [string]@($response.Headers['x-ms-correlation-id'])[0]
		$location = [string]@($response.Headers['Location'])[0]

		if ($response.StatusCode -ne 202) {
			$errorHint = switch -Regex ([string]$response.Content) {
				'TransactionDataRetentionNotEnabled' { 'Partial copy is not enabled in the environment region yet. Use environments outside the United States region or contact the preview team.' }
				'InvalidTransactionDataRetentionDays' { 'The retention days must be between 1 and 365.' }
				'TransactionDataRetentionRequiresTransactionlessCopy' { 'The advanced Finance and Operations copy option must be enabled.' }
				'401|403' { 'Sign in again and verify that the account can copy environments in the Power Platform admin center.' }
				default { $null }
			}

			$messageString = "The partial copy request was rejected with HTTP <c='em'>$($response.StatusCode)</c>. Correlation id: <c='em'>$correlationId</c>."
			if (-not [string]::IsNullOrWhiteSpace($errorHint)) {
				$messageString = "$messageString $errorHint"
			}

			Write-PSFMessage -Level Important `
				-Message $messageString

			Stop-PSFFunction -Message "Stopping because the partial copy request was rejected." `
				-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

			return
		}

		$operationId = ''
		if (-not [string]::IsNullOrWhiteSpace($location)) {
			$operationId = (($location -split '/operations/')[-1] -split '\?')[0]
		}

		if ([string]::IsNullOrWhiteSpace($operationId)) {
			Write-PSFMessage -Level Warning `
				-Message "The copy was accepted but the operation id could not be read from the Location header: <c='em'>$location</c>."
		}

		$requestedOn = Get-Date

		[PSCustomObject][ordered]@{
			PSTypeName            = 'D365Bap.Tools.PpacFinOpsCopyOperation'
			OperationId           = $operationId
			CorrelationId         = $correlationId
			Status                = 'Accepted'
			EnvironmentId         = "$($envObjTarget.PpacEnvId)"
			EnvironmentName       = "$($envObjTarget.PpacEnvName)"
			SourceEnvironmentId   = "$($envObjSource.PpacEnvId)"
			SourceEnvironmentName = "$($envObjSource.PpacEnvName)"
			RetentionDays         = $RetentionDays
			Location              = $location
			RequestedOn           = $requestedOn
		}
	}
}
