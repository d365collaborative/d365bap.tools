function Start-FinOpsVersionPreload {
	<#
        .SYNOPSIS
            Warms the FinOps version cache in the background.

        .DESCRIPTION
            Starts a throttled background job that fetches the catalog. Results assign directly, never wrapped, as Invoke-RestMethod emits arrays non-enumerated. Failures stay silent.

        .PARAMETER MaxAgeHours
            Maximum cache age in hours before refetching.

            Default: 24

        .EXAMPLE
            PS C:\> Start-FinOpsVersionPreload

            Refreshes the cache when older than a day.
            It uses -MaxAgeHours 24 to keep the cache for one day.

        .NOTES
            Author: Mötz Jensen (@Splaxi)
    #>
	[Diagnostics.CodeAnalysis.SuppressMessageAttribute("PSUseShouldProcessForStateChangingFunctions", "")]
	[Diagnostics.CodeAnalysis.SuppressMessageAttribute("PSUseUsingScopeModifierInNewRunspaces", "", Justification = "Start-Job binds values through ArgumentList, the using scope modifier is not supported there.")]
	[CmdletBinding()]
	param (
		[int] $MaxAgeHours = 24
	)

	try {
		$azContext = Get-AzContext -ErrorAction SilentlyContinue
		if (-not $azContext) {
			$azCommand = Get-Command az -ErrorAction SilentlyContinue
			$azLoggedIn = $false
			if (-not ($null -eq $azCommand)) {
				$previousExitCode = $global:LASTEXITCODE
				try {
					& az account show -o json 2>$null > $null
					if ($LASTEXITCODE -eq 0) { $azLoggedIn = $true }
				}
				finally {
					$global:LASTEXITCODE = $previousExitCode
				}
			}
			if (-not $azLoggedIn) {
				Write-PSFMessage -Level Verbose `
					-Message 'FinOps version preload skipped: no Az login detected.'

				return
			}
		}

		$objCachedCatalog = Get-FinOpsVersionCache -MaxAgeHours $MaxAgeHours `
			-ErrorAction SilentlyContinue

		$cacheComplete = $false

		if ((-not ($null -eq $objCachedCatalog)) `
				-and (-not ($null -eq $objCachedCatalog.versions)) `
				-and (-not ($null -eq $objCachedCatalog.builds))) {
			$cacheComplete = $true

			foreach ($itemCatalogEntry in @($objCachedCatalog.versions)) {
				$entryTrack = if (-not ($null -eq $itemCatalogEntry.AppBuild)) {
					"$($itemCatalogEntry.AppBuild)"
				}
				else {
					"$($itemCatalogEntry.appBuild)"
				}

				if (([string]::IsNullOrWhiteSpace($entryTrack)) `
						-or ($null -eq $objCachedCatalog.builds."$entryTrack") `
						-or (@($objCachedCatalog.builds."$entryTrack").Count -eq 0)) {
					$cacheComplete = $false
					break
				}
			}
		}

		if ($cacheComplete) { return }

		$runningPreload = Get-Job -Name 'd365bap.tools.finopsversion.preload' `
			-ErrorAction SilentlyContinue |
		Where-Object State -eq 'Running'

		if ($runningPreload) { return }
		Get-Job -Name 'd365bap.tools.finopsversion.preload' `
			-ErrorAction SilentlyContinue |
		Remove-Job -Force `
			-ErrorAction SilentlyContinue

		$authProvider = Get-PSFConfigValue -FullName 'd365bap.tools.auth.provider' `
			-Fallback 'AzAccount'

		Start-Job -Name 'd365bap.tools.finopsversion.preload' `
			-ScriptBlock {
			param ([string] $CachePath, [string] $AuthProvider, [string] $ApiVersion)

			try {
				if ($AuthProvider -eq 'AzCli') {
					$probe = & az account show -o json 2>$null
					if (($LASTEXITCODE -ne 0) `
							-or ([string]::IsNullOrWhiteSpace($probe))) { return }
				}
				else {
					Import-Module Az.Accounts -ErrorAction Stop
					if (-not (Get-AzContext -ErrorAction SilentlyContinue)) { return }
				}

				$bapToken = $null
				$tenantId = ''
				$accountId = ''

				if ($AuthProvider -eq 'AzCli') {
					$tokenRaw = & az account get-access-token --resource 'https://service.powerapps.com/' --query accessToken -o tsv 2>$null
					if (($LASTEXITCODE -eq 0) `
							-and (-not ([string]::IsNullOrWhiteSpace($tokenRaw)))) { $bapToken = "$tokenRaw".Trim() }

					$accountRaw = & az account show --query '{user:user.name, tenant:tenantId}' -o json 2>$null
					if (($LASTEXITCODE -eq 0) `
							-and (-not ([string]::IsNullOrWhiteSpace($accountRaw)))) {
						$accountObj = "$accountRaw" |
						ConvertFrom-Json -ErrorAction Stop
						$accountId = "$($accountObj.user)"
						$tenantId = "$($accountObj.tenant)"
					}
				}
				else {
					$bapTokenResult = Get-AzAccessToken -ResourceUrl 'https://service.powerapps.com/' `
						-ErrorAction Stop

					$bapToken = if ($bapTokenResult.Token -is [securestring]) {
						[Net.NetworkCredential]::new('', $bapTokenResult.Token).Password
					}
					else {
						$bapTokenResult.Token
					}
					$jobContext = Get-AzContext -ErrorAction SilentlyContinue
					if (-not ($null -eq $jobContext)) {
						$accountId = "$($jobContext.Account.Id)"
						$tenantId = "$($jobContext.Tenant.Id)"
					}
				}

				if ([string]::IsNullOrWhiteSpace($bapToken)) { return }

				$environmentsUrl = 'https://api.bap.microsoft.com/providers/Microsoft.BusinessAppPlatform/scopes/admin/environments?api-version={0}' `
					-f $ApiVersion

				$hashBapHeaders = @{ Authorization = "Bearer $bapToken" }

				$envs = Invoke-RestMethod -Method Get `
					-Uri $environmentsUrl `
					-Headers $hashBapHeaders `
					-ConnectionTimeoutSeconds 60 |
				Select-Object -ExpandProperty value

				$colFinopsEnvs = @(
					$envs |
					Where-Object { -not ($null -eq $_.properties.linkedAppMetadata.type) } |
					Sort-Object { $_.properties.displayName }
				)

				if ($colFinopsEnvs.Count -eq 0) { return }

				$authEnvUri = ("$($colFinopsEnvs[0].properties.linkedEnvironmentMetadata.instanceUrl)" -replace 'com/', 'com').TrimEnd('/') + '/'

				$dataverseToken = $null

				if ($AuthProvider -eq 'AzCli') {
					$dvRaw = & az account get-access-token --resource $authEnvUri --query accessToken -o tsv 2>$null
					if (($LASTEXITCODE -eq 0) `
							-and (-not ([string]::IsNullOrWhiteSpace($dvRaw)))) { $dataverseToken = "$dvRaw".Trim() }
				}
				else {
					$dvResult = Get-AzAccessToken -ResourceUrl $authEnvUri `
						-ErrorAction Stop

					$dataverseToken = if ($dvResult.Token -is [securestring]) {
						[Net.NetworkCredential]::new('', $dvResult.Token).Password
					}
					else {
						$dvResult.Token
					}
				}

				if ([string]::IsNullOrWhiteSpace($dataverseToken)) { return }

				$hashDevHeaders = @{
					Correlationid           = [guid]::NewGuid().ToString()
					Dataverseenvironmenturi = $authEnvUri.TrimEnd('/')
					Authorization           = "Bearer $dataverseToken"
					'Odata-Maxversion'      = '4.0'
					'Odata-Version'         = '4.0'
					Accept                  = 'application/json'
				}

				$colVersions = Invoke-RestMethod -Method Get `
					-Uri 'https://developertools.powerplatform.microsoft.com/api/clientmetadata/finopsversions' `
					-Headers $hashDevHeaders `
					-ConnectionTimeoutSeconds 60

				if (($null -eq $colVersions) `
						-or (@($colVersions).Count -eq 0)) { return }

				$hashBuilds = @{}

				foreach ($itemEntry in $colVersions) {
					try {
						$trackDashed = "$($itemEntry.appBuild)".Replace('.', '-')
						$buildsUrl = 'https://developertools.powerplatform.microsoft.com/api/clientmetadata/finopsbuilds?version={0}' `
							-f $trackDashed

						$trackBuilds = Invoke-RestMethod -Method Get `
							-Uri $buildsUrl `
							-Headers $hashDevHeaders `
							-ConnectionTimeoutSeconds 60

						if ((-not ($null -eq $trackBuilds)) `
								-and (@($trackBuilds).Count -gt 0)) { $hashBuilds["$($itemEntry.appBuild)"] = @($trackBuilds) }
					}
					catch { $_.Exception.Message > $null }
				}

				$hashPayload = [ordered]@{
					refreshedUtc = [datetime]::UtcNow.ToString('o')
					tenantId     = "$tenantId"
					accountId    = "$accountId"
					versions     = $colVersions
					builds       = $hashBuilds
					platforms    = @{}
				}

				New-Item -ItemType Directory `
					-Path (Split-Path -Parent $CachePath) `
					-Force `
					-ErrorAction Stop > $null

				$hashPayload |
				ConvertTo-Json -Depth 6 `
					-ErrorAction Stop |
				Set-Content -LiteralPath $CachePath `
					-Encoding utf8 `
					-ErrorAction Stop
			}
			catch { $_.Exception.Message > $null }
		} `
			-ArgumentList @((Get-FinOpsVersionCachePath), $authProvider, $script:BapApiVersions.EnvironmentScopes) > $null
	}
	catch {
		Write-PSFMessage -Level Verbose `
			-Message "FinOps version preload was skipped: $($_.Exception.Message)"
	}
}
