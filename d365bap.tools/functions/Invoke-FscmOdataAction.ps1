
<#
    .SYNOPSIS
        Invokes an OData action in Finance and Supply Chain Management (FSCM).

    .DESCRIPTION
        Posts to the FSCM OData endpoint (/data) and returns the action result.
        The binding and argument namespace come from live metadata.
        A missing environment stops with an error; a non-2xx response stops with a warning.

    .PARAMETER EnvironmentId
        Environment name, GUID, or LCS id to target.
        Stops with an error when nothing matches.

    .PARAMETER Entity
        OData entity Name or EntitySetName, e.g. DataManagementEntity.

    .PARAMETER Name
        OData action Name to invoke, e.g. GetApplicationBuildVersion.

    .PARAMETER EntityKey
        Entity instance key, e.g. DataAreaId='USMF'.
        Ignored for entity-set actions.

    .PARAMETER Parameters
        Action input as a hashtable; cannot be combined with Payload.

    .PARAMETER Payload
        Raw JSON body, e.g. '{"executionId":"ABC123"}'.
        Cannot be combined with Parameters.

    .PARAMETER CrossCompany
        Append cross-company=true so the action runs across legal entities.

    .EXAMPLE
        PS C:\> Invoke-FscmOdataAction -EnvironmentId "ContosoEnv" -Entity "DataManagementEntities" -Name "GetApplicationBuildVersion"

        Calls GetApplicationBuildVersion on the DataManagementEntities entity set with no input.
        It uses -EnvironmentId to select the target environment.
        It uses -Entity to select the entity set.
        It uses -Name to select the action.

    .EXAMPLE
        PS C:\> (Invoke-FscmOdataAction -EnvironmentId "ContosoEnv" -Entity "DataManagementEntity" -Name "GetPlatformBuildVersion").value

        Calls GetPlatformBuildVersion and reads the version from the OData wrapper.
        It uses -EnvironmentId to select the target environment.
        It uses -Entity to accept the entity Name instead of the set name.
        It uses -Name to select the action.

    .EXAMPLE
        PS C:\> Invoke-FscmOdataAction -EnvironmentId "ContosoEnv" -Entity "DataManagementDefinitionGroups" -Name "GetExecutionSummaryPageUrl" -Parameters @{ executionId = "ABC123" }

        It uses -EnvironmentId to select the target environment.
        It uses -Entity to select the entity set.
        It uses -Name to select the action.
        It uses -Parameters to send executionId as a hashtable.

    .EXAMPLE
        PS C:\> Invoke-FscmOdataAction -EnvironmentId "ContosoEnv" -Entity "DataManagementDefinitionGroups" -Name "GetExecutionSummaryPageUrl" -Payload '{"executionId":"ABC123"}'

        It uses -EnvironmentId to select the target environment.
        It uses -Entity to select the entity set.
        It uses -Name to select the action.
        It uses -Payload to send the JSON body unchanged.

    .NOTES
        Author: Mötz Jensen (@Splaxi)

    .LINK
        about_d365bap.tools.Fscm
#>
function Invoke-FscmOdataAction {
	[CmdletBinding()]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $EnvironmentId,

		[Parameter(Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $Entity,

		[Parameter(Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $Name,

		[string] $EntityKey,

		[hashtable] $Parameters,

		[string] $Payload,

		[switch] $CrossCompany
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
			"Accept"        = "application/json"
		}
	}

	process {
		if (Test-PSFFunctionInterrupt) { return }

		if (($PSBoundParameters.ContainsKey('Parameters')) `
				-and (-not [string]::IsNullOrWhiteSpace($Payload))) {
			$messageString = "The <c='em'>Parameters</c> and <c='em'>Payload</c> parameters cannot be combined. Supply the action input either as a hashtable or as raw JSON."
			Write-PSFMessage -Level Important `
				-Message $messageString

			Stop-PSFFunction -Message "Stopping because both Parameters and Payload were supplied." `
				-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

			return
		}

		$localUri = $baseUri + '/metadata/PublicEntities'
		$colMetadataRaw = Invoke-RestMethod -Method Get `
			-Uri $localUri `
			-Headers $hashHeadersFnO |
		Select-Object -ExpandProperty value

		$objEntity = $colMetadataRaw |
		Where-Object {
			($_.Name -eq $Entity) `
				-or ($_.EntitySetName -eq $Entity)
		} | Select-Object -First 1

		if ($null -eq $objEntity) {
			$messageString = "The supplied Entity: <c='em'>$Entity</c> didn't match any published OData entity (Name or CollectionName). Try running the <c='em'>Get-FscmOdataAction</c> cmdlet to discover the available entities and actions."
			Write-PSFMessage -Level Important `
				-Message $messageString

			Stop-PSFFunction -Message "Stopping because the entity was NOT found based on the id." `
				-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

			return
		}

		$objAction = @($objEntity.Actions) |
		Where-Object {
			$_.Name -eq $Name
		} | Select-Object -First 1

		if ($null -eq $objAction) {
			$availableNames = (@($objEntity.Actions) |
				Select-Object -ExpandProperty Name |
				Sort-Object) -join ", "

			if ([string]::IsNullOrEmpty($availableNames)) { $availableNames = "(no actions)" }
			$messageString = "The supplied action Name: <c='em'>$Name</c> was NOT found on the entity <c='em'>$($objEntity.Name)</c> ($($objEntity.EntitySetName)). Available actions: <c='em'>$availableNames</c>."
			Write-PSFMessage -Level Important `
				-Message $messageString

			Stop-PSFFunction -Message "Stopping because the OData action was NOT found on the entity." `
				-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

			return
		}

		$bindingKind = "$($objAction.BindingKind)"
		$collectionName = "$($objEntity.EntitySetName)"

		$objBindingParam = @($objAction.Parameters) |
		Select-Object -First 1
		$namespace = "Microsoft.Dynamics.DataEntities"

		if ((-not ($null -eq $objBindingParam)) `
				-and (-not [string]::IsNullOrEmpty($objBindingParam.Type.TypeName)) `
				-and ($objBindingParam.Type.TypeName.Contains('.'))) {
			$namespace = $objBindingParam.Type.TypeName.Substring(0, $objBindingParam.Type.TypeName.LastIndexOf('.'))
		}

		$qualifiedAction = "$namespace.$($objAction.Name)"

		if ($bindingKind -eq "BoundToEntityInstance") {
			if ([string]::IsNullOrWhiteSpace($EntityKey)) {
				$messageString = "The action <c='em'>$($objAction.Name)</c> is bound to an entity instance (BindingKind BoundToEntityInstance) and requires the <c='em'>EntityKey</c> parameter, e.g. -EntityKey 'DataAreaId=''USMF'',JournalNumber=''123'''."
				Write-PSFMessage -Level Important `
					-Message $messageString

				Stop-PSFFunction -Message "Stopping because EntityKey is required for entity-instance-bound actions." `
					-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

				return
			}

			$localUri = "$baseUri/data/$collectionName($EntityKey)/$qualifiedAction"
		}
		else {
			if (-not [string]::IsNullOrWhiteSpace($EntityKey)) {
				Write-PSFMessage -Level Verbose `
					-Message "The EntityKey parameter is ignored because the action $($objAction.Name) is bound to the entity set ($bindingKind)."
			}

			$localUri = "$baseUri/data/$collectionName/$qualifiedAction"
		}

		if ($CrossCompany) {
			$localUri += "?cross-company=true"
		}

		if (-not [string]::IsNullOrWhiteSpace($Payload)) {
			$body = $Payload
		}
		elseif ($PSBoundParameters.ContainsKey('Parameters')) {
			$body = $Parameters |
			ConvertTo-Json -Depth 10 `
				-Compress
		}
		else {
			$body = '{}'
		}

		$resStatusCode = $null

		$resService = Invoke-RestMethod -Method Post `
			-Uri $localUri `
			-Headers $hashHeadersFnO `
			-ContentType 'application/json;charset=utf-8' `
			-Body $body `
			-StatusCodeVariable 'resStatusCode' `
			-SkipHttpErrorCheck

		if (-not ("$resStatusCode" -like "2*")) {
			$messageString = "Invoking the FSCM OData action <c='em'>$($objAction.Name)</c> on <c='em'>$collectionName</c> failed with status code <c='em'>$resStatusCode</c>."
			Write-PSFMessage -Level Warning `
				-Message $messageString

			Stop-PSFFunction -Message "Stopping because the OData action call failed." `
				-Exception $([System.Exception]::new($($messageString -replace '<[^>]+>', '')))

			return
		}

		$resService
	}

	end {

	}
}
