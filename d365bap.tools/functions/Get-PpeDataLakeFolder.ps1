<#
    .SYNOPSIS
        Get data lake folders from a Dataverse environment.

    .DESCRIPTION
        Reads datalakefolders with attached Synapse databases. Each row shows lake endpoints and database counts.

    .PARAMETER EnvironmentId
        Environment name, environment GUID (PPAC), or LCS environment ID.

    .PARAMETER Name
        Filter on folder name or unique name.

        Default: *

    .PARAMETER AsExcelOutput
        Exports the retrieved folders to an Excel workbook.

    .EXAMPLE
        PS C:\> Get-PpeDataLakeFolder -EnvironmentId "ContosoEnv"

        Lists every lake folder in the environment.
        It uses -EnvironmentId to select the "ContosoEnv" environment.

    .EXAMPLE
        PS C:\> Get-PpeDataLakeFolder -EnvironmentId "ContosoEnv" -Name "cds_*"

        Finds lake folders with a wildcard filter.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -Name "cds_*" to match many folders.

    .EXAMPLE
        PS C:\> Get-PpeDataLakeFolder -EnvironmentId "ContosoEnv" -AsExcelOutput

        Exports every lake folder to an Excel workbook.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -AsExcelOutput to write the rows to a workbook.

    .NOTES
        Author: Mötz Jensen (@Splaxi)
#>
function Get-PpeDataLakeFolder {
	[CmdletBinding()]
	[OutputType('D365Bap.Tools.PpeDataLakeFolder[]')]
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

		$localUri = $baseUri + '/api/data/v9.2/datalakefolders?$expand=synapsedatabases'

		$colFoldersRaw = [System.Collections.Generic.List[object]]::new()
		$nextUri = $localUri

		do {
			$tmpPage = Invoke-RestMethod -Method Get `
				-Uri $nextUri `
				-Headers $hashHeadersWebApi 4> $null

			$colFoldersRaw.AddRange(@($tmpPage.value))
			$nextUri = $tmpPage.'@odata.nextLink'
		} while (-not [string]::IsNullOrEmpty($nextUri))

		$colResult = @(
			$colFoldersRaw |
			Where-Object {
				(@($_.name, $_.datalakefolder_uniquename) -like $Name)
			} | Sort-Object -Property 'name' |
			Select-PSFObject -TypeName "D365Bap.Tools.PpeDataLakeFolder" `
				-ExcludeProperty "name", "path", "containerendpoint", "cdmpath", "createdon", "modifiedon" `
				-Property "name as Name",
			"datalakefolder_uniquename as UniqueName",
			"datalakefolderid as FolderId",
			"path as Path",
			"containerendpoint as ContainerEndpoint",
			"cdmpath as CdmPath",
			"synchronizeschematosynapsedb as SyncSchemaToDatabase",
			@{ Name = "DatabaseCount"; Expression = { ($_.synapsedatabases ?? @()).Count } },
			@{ Name = "DatabaseNames"; Expression = { ($_.synapsedatabases.name) -join ", " } },
			"statecode as State",
			"statuscode as Status",
			"createdon as CreatedOn",
			"modifiedon as ModifiedOn",
			*
		)

		if ($AsExcelOutput) {
			$colResult |
			Export-Excel -WorksheetName "Get-PpeDataLakeFolder"
			return
		}

		$colResult
	}

	end {

	}
}
