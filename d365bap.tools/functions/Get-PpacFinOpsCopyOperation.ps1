<#
    .SYNOPSIS
        Gets Finance and Operations copy operations.

    .DESCRIPTION
        Reads one copy operation for a target environment through the Power Platform API
        and flattens the stage statuses. When no operation id is given, the copy
        operation history of the environment is listed instead.

    .PARAMETER EnvironmentId
        Target environment. Accepts a name, PPAC GUID, or LCS id.

    .PARAMETER OperationId
        Id of the copy operation to read. When omitted, the operation history is listed.

    .PARAMETER AsExcelOutput
        Instructs the function to export the results to an Excel file.

    .EXAMPLE
        PS C:\> Get-PpacFinOpsCopyOperation -EnvironmentId "contoso-sandbox-01" -OperationId "00000000-0000-0000-0000-000000000000"

        Returns the status of one copy operation.
        It uses -EnvironmentId to pick the target environment.
        It uses -OperationId to pick the operation to read.

    .EXAMPLE
        PS C:\> Get-PpacFinOpsCopyOperation -EnvironmentId "contoso-sandbox-01"

        Lists the copy operation history of the environment, newest first.
        It uses -EnvironmentId to pick the target environment.
        It omits -OperationId to list every copy operation.

    .EXAMPLE
        PS C:\> Get-PpacFinOpsCopyOperation -EnvironmentId "contoso-sandbox-01" -AsExcelOutput

        Exports the copy operation history to an Excel file.
        It uses -EnvironmentId to pick the target environment.
        It omits -OperationId to export every copy operation.
        It uses -AsExcelOutput to open the results in Excel.

    .NOTES
        Author: d365bap.tools contributors

    .LINK
        about_d365bap.tools.Operations
#>
function Get-PpacFinOpsCopyOperation {
	[CmdletBinding(DefaultParameterSetName = 'List')]
	[OutputType('D365Bap.Tools.PpacFinOpsCopyOperation[]')]
	param (
		[Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'List')]
		[Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'ById')]
		[Alias('PpacEnvId')]
		[ValidateNotNullOrEmpty()]
		[string] $EnvironmentId,

		[Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'ById')]
		[ValidateNotNullOrEmpty()]
		[string] $OperationId,

		[switch] $AsExcelOutput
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
		$envObj = Get-Environment `
			-EnvironmentId $EnvironmentId `
			-Unified |
		Select-Object -First 1

		if ($PSCmdlet.ParameterSetName -eq 'List') {
			$localUri = '{0}/{1}/operations?api-version={2}' `
				-f $apiBase, `
				$envObj.PpacEnvId, `
				$apiVersion
		}
		else {
			$localUri = '{0}/{1}/operations/{2}?api-version={3}' `
				-f $apiBase, `
				$envObj.PpacEnvId, `
				$OperationId, `
				$apiVersion
		}

		try {
			$operationResult = Invoke-RestMethod -Method Get `
				-Uri $localUri `
				-Headers $hashHeadersPpac
		}
		catch {
			if ($PSCmdlet.ParameterSetName -eq 'List') {
				$messageString = "Failed to list copy operations for environment <c='em'>$($envObj.PpacEnvName)</c>. $($_.Exception.Message)"
			}
			else {
				$messageString = "Failed to read the copy operation <c='em'>$OperationId</c> for environment <c='em'>$($envObj.PpacEnvName)</c>. $($_.Exception.Message)"
			}

			Write-PSFMessage -Level Important `
				-Message $messageString `
				-Exception $_.Exception

			Stop-PSFFunction -Message "Stopping because the copy operation request failed." `
				-Exception $_.Exception

			return
		}

		if ($PSCmdlet.ParameterSetName -eq 'List') {
			$colOperations = @($operationResult.collection) |
			Where-Object { "$($_.name)" -eq 'Copy' }
		}
		else {
			$colOperations = @($operationResult)
		}

		$colRes = @(
			foreach ($itemOperation in $colOperations) {
				if ($null -eq $itemOperation) { continue }

				$tmpStages = @{}
				foreach ($itemStage in @($itemOperation.stageStatuses)) {
					if ($null -eq $itemStage) { continue }
					$tmpStages["$($itemStage.name)"] = $itemStage
				}

				$itemOperation |
				Select-PSFObject -TypeName 'D365Bap.Tools.PpacFinOpsCopyOperation' `
					-ExcludeProperty 'operationId', 'name', 'status', 'startTime', 'endTime', 'errorDetail', 'requestedBy' `
					-Property `
					'operationId as OperationId',
				'name as OperationName',
				'status as Status',
				'startTime as StartedOn',
				'endTime as EndedOn',
				'errorDetail as ErrorDetail',
				'requestedBy.displayName as RequestedBy',
				@{ Name = 'EnvironmentId'; Expression = { "$($envObj.PpacEnvId)" } },
				@{ Name = 'EnvironmentName'; Expression = { "$($envObj.PpacEnvName)" } },
				@{ Name = 'ValidateStatus'; Expression = { "$($tmpStages['Validate'].status)" } },
				@{ Name = 'PrepareStatus'; Expression = { "$($tmpStages['Prepare'].status)" } },
				@{ Name = 'RunStatus'; Expression = { "$($tmpStages['Run'].status)" } },
				@{ Name = 'FinalizeStatus'; Expression = { "$($tmpStages['Finalize'].status)" } },
				'*'
			}
		)

		if ($AsExcelOutput) {
			$colRes |
			Export-Excel -WorksheetName "Get-PpacFinOpsCopyOperation" `
				-WarningAction SilentlyContinue

			return
		}

		$colRes
	}
}
