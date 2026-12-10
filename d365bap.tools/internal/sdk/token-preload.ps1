$script:BapTokenPreloadResources = @(
	'https://service.powerapps.com/'
	'https://api.powerplatform.com'
	'https://graph.microsoft.com/'
	'065d9450-1e87-434e-ac2f-69af271549ed'
)

function Get-BapTokenPreloadCachePath {
	[CmdletBinding()]
	param ()

	$base = if ($env:APPDATA) {
		$env:APPDATA
	}
	else {
		Join-Path $HOME '.config'
	}
	Join-Path (Join-Path $base 'd365bap.tools') 'token-preload.json'
}

function Start-BapTokenPreload {
	<#
        .SYNOPSIS
            Warms the Azure token cache in the background.

        .DESCRIPTION
            Starts a throttled background job that mints the static resource set, so the first cmdlet call skips sequential minting. The job shares no module state, so the auth provider is passed in. Failures stay Verbose.

        .PARAMETER MaxAgeMinutes
            Maximum age in minutes of the last preload before minting again.

            Default: 45

        .EXAMPLE
            PS C:\> Start-BapTokenPreload

            Mints the static resource set when the last preload is older than 45 minutes.
            It uses -MaxAgeMinutes 45 to keep the last preload for 45 minutes.
    #>
	[Diagnostics.CodeAnalysis.SuppressMessageAttribute("PSUseShouldProcessForStateChangingFunctions", "")]
	[Diagnostics.CodeAnalysis.SuppressMessageAttribute("PSUseUsingScopeModifierInNewRunspaces", "", Justification = "Start-Job binds values through ArgumentList, the using scope modifier is not supported there.")]
	[CmdletBinding()]
	param (
		[int] $MaxAgeMinutes = 45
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
					-Message 'Token preload skipped: no Az login detected.'

				return
			}
		}

		$userPath = Get-BapTokenPreloadCachePath
		if (Test-Path -LiteralPath $userPath) {
			try {
				$state = Get-Content -LiteralPath $userPath `
					-Raw `
					-Encoding utf8 |
				ConvertFrom-Json -AsHashtable `
					-ErrorAction Stop

				if ($state.ContainsKey('refreshedUtc')) {
					$refreshed = [datetime]$state['refreshedUtc']
					if (([datetime]::UtcNow - $refreshed.ToUniversalTime()).TotalMinutes -lt $MaxAgeMinutes) { return }
				}
			}
			catch {
				Write-PSFMessage -Level Verbose `
					-Message "Ignoring unreadable token preload state at $userPath : $($_.Exception.Message)"
			}
		}

		$runningPreload = Get-Job -Name 'd365bap.tools.token.preload' `
			-ErrorAction SilentlyContinue |
		Where-Object State -eq 'Running'

		if ($runningPreload) { return }

		Get-Job -Name 'd365bap.tools.token.preload' `
			-ErrorAction SilentlyContinue |
		Remove-Job -Force `
			-ErrorAction SilentlyContinue

		$authProvider = Get-PSFConfigValue -FullName 'd365bap.tools.auth.provider' `
			-Fallback 'AzAccount'

		Start-Job -Name 'd365bap.tools.token.preload' `
			-ScriptBlock {
			param ([string] $CachePath, [string] $AuthProvider, [string] $ModuleRoot, [string[]] $Resources)

			try {
				if ($AuthProvider -eq 'AzAccount') {
					Import-Module Az.Accounts -ErrorAction Stop
					if (-not (Get-AzContext -ErrorAction SilentlyContinue)) { return }
				}

				if (-not (Get-Command Get-BapAccessToken -ErrorAction SilentlyContinue)) {
					$helperPath = Join-Path $ModuleRoot 'internal/functions/Get-BapAccessToken.ps1'
					if (Test-Path -LiteralPath $helperPath) { . $helperPath }
					else { return }
				}

				foreach ($itemResource in $Resources) {
					try {
						Get-BapAccessToken -ResourceUrl $itemResource > $null
					}
					catch {
						Write-PSFMessage -Level Verbose `
							-Message "Token preload: skipping resource '$itemResource'."
					}
				}

				New-Item -ItemType Directory `
					-Path (Split-Path -Parent $CachePath) `
					-Force `
					-ErrorAction Stop > $null

				@{ refreshedUtc = [datetime]::UtcNow.ToString('o') } |
				ConvertTo-Json -ErrorAction Stop |
				Set-Content -LiteralPath $CachePath `
					-Encoding utf8 `
					-ErrorAction Stop
			}
			catch {
				Write-PSFMessage -Level Verbose `
					-Message 'Token preload: background probe failed, keeping the previous state.'
			}
		} `
			-ArgumentList @((Get-BapTokenPreloadCachePath), $authProvider, $script:ModuleRoot, $script:BapTokenPreloadResources) > $null
	}
	catch {
		Write-PSFMessage -Level Verbose `
			-Message "Token preload was skipped: $($_.Exception.Message)"
	}
}
