<#
    .SYNOPSIS
        Get the sync schedules behind Link data profiles.

    .DESCRIPTION
        Lists one row per schedule with its type, interval, unit, and state. Schedules belong to the link profile, not to individual tables.

    .PARAMETER EnvironmentId
        Environment name, environment GUID (PPAC), or LCS environment ID.

    .PARAMETER LinkProfileId
        Limits the results to one link profile.

    .PARAMETER IncludeManaged
        Includes profiles that Maker hides as managed.

    .PARAMETER AsExcelOutput
        Exports the retrieved schedules to an Excel workbook.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataSchedule -EnvironmentId "ContosoEnv"

        Lists the schedules for the visible links.
        It uses -EnvironmentId to select the "ContosoEnv" environment.

    .EXAMPLE
        PS C:\> Get-PpeLinkData -EnvironmentId "ContosoEnv" | Get-PpeLinkDataSchedule

        Lists the schedules for every configured link.
        It uses -EnvironmentId to select the "ContosoEnv" environment.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataSchedule -EnvironmentId "ContosoEnv" -IncludeManaged

        Includes schedules from managed profiles that Maker hides.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -IncludeManaged to add the hidden profiles.

    .EXAMPLE
        PS C:\> Get-PpeLinkDataSchedule -EnvironmentId "ContosoEnv" -AsExcelOutput

        Exports the schedules to an Excel workbook.
        It uses -EnvironmentId to select the "ContosoEnv" environment.
        It uses -AsExcelOutput to write the rows to a workbook.

    .NOTES
        Author: Mötz Jensen (@Splaxi)
#>
function Get-PpeLinkDataSchedule {
	[CmdletBinding()]
	[OutputType('D365Bap.Tools.PpeLinkDataSchedule[]')]
	param (
		[Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
		[ValidateNotNullOrEmpty()]
		[string] $EnvironmentId,

		[Parameter(ValueFromPipelineByPropertyName = $true)]
		[guid] $LinkProfileId,

		[switch] $IncludeManaged,

		[switch] $AsExcelOutput
	)

	begin {
		$hashEnvironmentContext = @{}
	}

	process {
		if (-not $hashEnvironmentContext.ContainsKey($EnvironmentId)) {
			$envObj = Get-Environment -EnvironmentId $EnvironmentId |
			Select-Object -First 1

			$baseUri = $envObj.PpacEnvUri.TrimEnd('/')

			$objSecureToken = Get-BapAccessToken -ResourceUrl $baseUri
			$tokenWebApiValue = ConvertFrom-SecureString -AsPlainText `
				-SecureString $objSecureToken

			$hashHeadersWebApi = @{
				"Authorization" = "Bearer $($tokenWebApiValue)"
				"Prefer"        = 'odata.include-annotations="OData.Community.Display.V1.FormattedValue"'
			}

			$hashEnvironmentContext[$EnvironmentId] = @{
				Environment = $envObj
				BaseUri     = $baseUri
				Headers     = $hashHeadersWebApi
			}
		}

		$baseUri = $hashEnvironmentContext[$EnvironmentId].BaseUri
		$hashHeadersWebApi = $hashEnvironmentContext[$EnvironmentId].Headers

		$hashProfilesById = @{}
		$hasProfileFilter = $PSBoundParameters.ContainsKey('LinkProfileId')
		$includeManagedProfiles = ($IncludeManaged) `
			-or ($hasProfileFilter)

		foreach ($itemProfile in (Get-PpeLinkData -EnvironmentId $EnvironmentId `
					-IncludeManaged:$includeManagedProfiles)) {
			$hashProfilesById[$itemProfile.LinkProfileId] = $itemProfile
		}

		$colSchedules = @(
			Get-PpeLinkDataCollection -BaseUri $baseUri `
				-Headers $hashHeadersWebApi `
				-Query 'synapselinkschedules' |
			Where-Object {
				($hashProfilesById.ContainsKey($_._profile_value)) `
					-and ((-not $hasProfileFilter) `
						-or ($_._profile_value -eq "$LinkProfileId"))
			}
		)

		$colResult = @(
			$colSchedules |
			Sort-Object -Property { $hashProfilesById[$_._profile_value].LinkName }, 'type' |
			Select-PSFObject -TypeName "D365Bap.Tools.PpeLinkDataSchedule" `
				-ExcludeProperty "name", "recurrenceinterval", "recurrenceunit", "starttime", "createdon", "modifiedon" `
				-Property @{ Name = "EnvironmentId"; Expression = { $EnvironmentId } },
			@{ Name = "LinkProfileId"; Expression = { $_._profile_value } },
			@{ Name = "LinkName"; Expression = { $hashProfilesById[$_._profile_value].LinkName } },
			@{ Name = "LinkType"; Expression = { $hashProfilesById[$_._profile_value].LinkType } },
			"synapselinkscheduleid as ScheduleId",
			@{ Name = "ScheduleName"; Expression = { $_.name } },
			@{ Name = "ScheduleType"; Expression = {
					$label = $_.'type@OData.Community.Display.V1.FormattedValue'
					if (-not $label) {
						if ($_.type -eq 1) { $label = 'IncrementalUpdate' }
						else { $label = 'Snapshot' }
					}
					$label
				}
			},
			@{ Name = "Interval"; Expression = { $_.recurrenceinterval } },
			@{ Name = "Unit"; Expression = {
					$label = $_.'recurrenceunit@OData.Community.Display.V1.FormattedValue'
					if ((-not $label) `
							-and ($_.recurrenceunit -eq 1)) { $label = 'Minute' }

					$label
				}
			},
			@{ Name = "State"; Expression = { $_.'statecode@OData.Community.Display.V1.FormattedValue' } },
			@{ Name = "Status"; Expression = { $_.'statuscode@OData.Community.Display.V1.FormattedValue' } },
			"starttime as StartTime",
			"createdon as CreatedOn",
			"modifiedon as ModifiedOn",
			*
		)

		if ($AsExcelOutput) {
			$colResult |
			Export-Excel -WorksheetName "Get-PpeLinkDataSchedule"
			return
		}

		$colResult
	}

	end {

	}
}
