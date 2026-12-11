<#
    .SYNOPSIS
        Waits for a Finance and Operations copy operation.

    .DESCRIPTION
        Polls one copy operation until it succeeds, fails, or times out.
        A timeout stops polling only; the server operation keeps running.

    .PARAMETER EnvironmentId
        Target environment. Accepts a name, PPAC GUID, or LCS id.

    .PARAMETER OperationId
        Id of the copy operation to wait for, as returned when the copy was started.

    .PARAMETER TimeoutMinutes
        Minutes to wait for a final state. Use 0 to wait indefinitely.

        Default: 240

    .PARAMETER PollIntervalSeconds
        Seconds between status checks.

        Default: 900

    .EXAMPLE
        PS C:\> Wait-PpacFinOpsCopyOperation -EnvironmentId "contoso-sandbox-01" -OperationId "00000000-0000-0000-0000-000000000000" -TimeoutMinutes 240 -PollIntervalSeconds 900

        Waits up to 240 minutes and checks every 900 seconds.
        It uses -EnvironmentId to pick the target environment.
        It uses -OperationId to pick the operation to wait for.
        It uses -TimeoutMinutes to bound the wait.
        It uses -PollIntervalSeconds to set the check interval.

    .NOTES
        Author: d365bap.tools contributors

    .LINK
        about_d365bap.tools.Operations
#>
function Wait-PpacFinOpsCopyOperation {
	[CmdletBinding()]
	[OutputType('D365Bap.Tools.PpacFinOpsCopyOperationWaitResult')]
	param (
		[Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
		[Alias('PpacEnvId')]
		[ValidateNotNullOrEmpty()]
		[string] $EnvironmentId,

		[Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $OperationId,

		[ValidateRange(0, 4320)]
		[int] $TimeoutMinutes = 240,

		[ValidateRange(1, 3600)]
		[int] $PollIntervalSeconds = 900
	)

	begin {
		$colFinalStates = 'Succeeded', 'Failed', 'Canceled', 'Cancelled'
	}

	process {
		$envObj = Get-Environment `
			-EnvironmentId $EnvironmentId `
			-Unified |
		Select-Object -First 1

		$startTime = Get-Date
		$pollDeadline = if ($TimeoutMinutes -gt 0) {
			$startTime.AddMinutes($TimeoutMinutes)
		}
		else {
			[datetime]::MaxValue
		}

		$tmpOperation = $null
		$timedOut = $false
		$readFailed = $false

		do {
			$tmpOperation = Get-PpacFinOpsCopyOperation `
				-EnvironmentId $envObj.PpacEnvId `
				-OperationId $OperationId

			if (Test-PSFFunctionInterrupt) { return }

			if ($null -eq $tmpOperation) {
				$readFailed = $true
				break
			}

			$status = "$($tmpOperation.Status)"

			if ($status -in $colFinalStates) { break }

			Write-Progress -Id 1 `
				-Activity "Waiting for copy operation '$OperationId' in '$($envObj.PpacEnvName)'" `
				-Status "Operation status: $status." `
				-PercentComplete -1

			if ((Get-Date) -ge $pollDeadline) {
				$timedOut = $true
				break
			}

			$remainingSeconds = ($pollDeadline - (Get-Date)).TotalSeconds
			$sleepSeconds = [Math]::Min($PollIntervalSeconds, [Math]::Max(1, [Math]::Floor($remainingSeconds)))
			Start-Sleep -Seconds ([int]$sleepSeconds)
		} while ($true)

		Write-Progress -Id 1 `
			-Completed `
			-Activity "Waiting for copy operation '$OperationId' in '$($envObj.PpacEnvName)'"

		$endTime = Get-Date
		$duration = New-TimeSpan -Start $startTime `
			-End $endTime

		$resultStatus = 'NotFound'
		$resultStartedOn = $null
		$resultEndedOn = $null
		$resultError = $null
		$colStages = @()

		if (-not ($null -eq $tmpOperation)) {
			$resultStatus = "$($tmpOperation.Status)"
			$resultStartedOn = $tmpOperation.StartedOn
			$resultEndedOn = $tmpOperation.EndedOn
			$resultError = $tmpOperation.ErrorDetail
			$colStages = @($tmpOperation.stageStatuses)
		}

		$success = $resultStatus -eq 'Succeeded'

		if ($timedOut) {
			$messageString = "Waiting for copy operation <c='em'>$OperationId</c> timed out after <c='em'>$TimeoutMinutes minute(s)</c>. Stopping without cancelling the server operation."

			Write-PSFMessage -Level Warning `
				-Message $messageString
		}

		if ($readFailed) {
			$messageString = "The copy operation <c='em'>$OperationId</c> could not be read from environment <c='em'>$($envObj.PpacEnvName)</c>. Stopping without cancelling the server operation."

			Write-PSFMessage -Level Warning `
				-Message $messageString
		}

		[PSCustomObject][ordered]@{
			PSTypeName      = 'D365Bap.Tools.PpacFinOpsCopyOperationWaitResult'
			EnvironmentId   = "$($envObj.PpacEnvId)"
			EnvironmentName = "$($envObj.PpacEnvName)"
			OperationId     = "$OperationId"
			Status          = $resultStatus
			Success         = $success
			TimedOut        = $timedOut
			StartedOn       = $resultStartedOn
			EndedOn         = $resultEndedOn
			Duration        = $duration
			Stages          = $colStages
			ErrorDetail     = $resultError
		}
	}
}
