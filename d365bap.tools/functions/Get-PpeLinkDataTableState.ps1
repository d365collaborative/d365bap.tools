<#
    .SYNOPSIS
        Get the raw sync state rows for Link data tables.

    .DESCRIPTION
        Returns every table state row, including older rows that the table cmdlet collapses to the newest.

    .PARAMETER EnvironmentId
        Environment name, environment GUID (PPAC), or LCS environment ID.

    .PARAMETER Name
        Filter on entity or state record name.

        Default: *

    .PARAMETER AsExcelOutput
        Exports the retrieved table states to an Excel workbook.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataTableState -EnvironmentId "ContosoEnv"

        Lists sync state for every linked table.
        It uses -EnvironmentId to select the "ContosoEnv" environment.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataTableState -EnvironmentId "ContosoEnv" -Name "systemuser"

        Finds sync state for one linked table.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -Name "systemuser" to match one table.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataTableState -EnvironmentId "ContosoEnv" -AsExcelOutput

        Exports every table state to an Excel workbook.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -AsExcelOutput to write the rows to a workbook.

    .NOTES
        Author: Mötz Jensen (@Splaxi)
#>
function Get-PpeLinkDataTableState {
	[CmdletBinding()]
	[OutputType('D365Bap.Tools.PpeLinkDataTableState[]')]
	param (
		[Parameter(Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $EnvironmentId,

		[SupportsWildcards()]
		[string] $Name = "*",

		[switch] $AsExcelOutput
	)

	begin {
		$envObj = Get-Environment -EnvironmentId $EnvironmentId |
		Select-Object -First 1

		$baseUri = $envObj.PpacEnvUri.TrimEnd('/')

		$objSecureToken = Get-BapAccessToken -ResourceUrl $baseUri
		$tokenWebApiValue = ConvertFrom-SecureString -AsPlainText `
			-SecureString $objSecureToken

		$hashHeadersWebApi = @{
			"Authorization" = "Bearer $($tokenWebApiValue)"
		}
	}

	process {
		if (Test-PSFFunctionInterrupt) { return }

		$localUri = $baseUri + '/api/data/v9.2/synapselinkprofileentitystates'

		$colStatesRaw = [System.Collections.Generic.List[object]]::new()
		$nextUri = $localUri

		do {
			$tmpPage = Invoke-RestMethod -Method Get `
				-Uri $nextUri `
				-Headers $hashHeadersWebApi 4> $null

			$colStatesRaw.AddRange(@($tmpPage.value))
			$nextUri = $tmpPage.'@odata.nextLink'
		} while (-not [string]::IsNullOrEmpty($nextUri))

		$colResult = @(
			$colStatesRaw |
			Where-Object {
				(@($_.entityname, $_.name) -like $Name)
			} | Sort-Object -Property 'entityname' |
			Select-PSFObject -TypeName "D365Bap.Tools.PpeLinkDataTableState" `
				-ExcludeProperty "entityname", "name", "syncstate", "initialsyncstate", "metadatastate", "createdon", "modifiedon" `
				-Property "entityname as EntityName",
			"name as Name",
			"synapselinkprofileentitystateid as StateId",
			"_profile_value as LinkProfileId",
			"_profileentity_value as TableId",
			"syncstate as SyncState",
			"initialsyncstate as InitialSyncState",
			"metadatastate as MetadataState",
			"synapsetablecreationstate as TableCreationState",
			"initialsyncprocesscompletedtime as InitialSyncCompletedOn",
			"initialsyncdatacompletedtime as InitialDataCompletedOn",
			"lastsynceddatatime as LastSyncedDataOn",
			"statecode as State",
			"statuscode as Status",
			"createdon as CreatedOn",
			"modifiedon as ModifiedOn",
			*
		)

		if ($AsExcelOutput) {
			$colResult |
			Export-Excel -WorksheetName "Get-PpeLinkDataTableState"
			return
		}

		$colResult
	}

	end {

	}
}
