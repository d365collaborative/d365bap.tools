@{
	# Script module or binary module file associated with this manifest
	RootModule        = 'd365bap.tools.psm1'

	# Version number of this module.
	ModuleVersion     = '0.5.0'

	# ID used to uniquely identify this module
	GUID              = 'adfc3aa2-1269-4648-a3d6-0342d5ef00bf'

	# Author of this module
	Author            = 'Mötz Jensen'

	# Company or vendor of this module
	CompanyName       = 'Essence Solutions'

	# Copyright statement for this module
	Copyright         = 'Copyright (c) 2024 Mötz Jensen'

	# Description of the functionality provided by this module
	Description       = 'Tools used for Business Application Platform, One Dynamics One Platform - D365FO + Dataverse'

	# The bundled Power Platform SDK requires the .NET 10 runtime in PowerShell 7.6.
	PowerShellVersion = '7.6'
	CompatiblePSEditions = @('Core')

	# Modules that must be imported into the global environment prior to importing
	# this module
	RequiredModules   = @(
		@{ ModuleName = 'PSFramework'; ModuleVersion = '1.9.310' }
		, @{ ModuleName = 'ImportExcel'; ModuleVersion = '7.8.6' }
		, @{ ModuleName = 'Az.Accounts'; ModuleVersion = '2.17.0' }
	)

	# Assemblies that must be loaded prior to importing this module
	# RequiredAssemblies = @('bin\d365bap.tools.dll')

	# Type files (.ps1xml) to be loaded when importing this module
	# TypesToProcess = @('xml\d365bap.tools.Types.ps1xml')

	# Format files (.ps1xml) to be loaded when importing this module
	# Do not use FormatsToProcess. Each entry is a nested module load (limit 10),
	# and RequiredModules already consume that budget — views never register.
	# Table then List are loaded from internal/scripts/load-formatdata.ps1.
	# FormatsToProcess = @(
	#     'xml\d365bap.tools.Table.Format.ps1xml'
	#     , 'xml\d365bap.tools.List.Format.ps1xml'
	# )

	# Runs in the caller's session before the module body (no extra nesting).
	ScriptsToProcess  = @(
		'internal\scripts\load-formatdata.ps1'
	)

	# Functions to export from this module
	FunctionsToExport = @(
		'Add-FscmEntraApplication'
		, 'Add-FscmSecurityRoleMember'
		, 'Add-FscmUser'
		, 'Add-FscmUserFromSecurityGroup'

		, 'Add-PpacAdminManagementApplication'
		, 'Add-PpacApplicationUser'
		, 'Add-PpacEnvironmentAcpPolicyAssignment'
		, 'Add-PpacEnvironmentGroupAcpPolicyAssignment'
		, 'Add-PpacEnvironmentGroupRbacRoleMember'
		, 'Add-PpacEnvironmentGroupRuleBasedPolicyAssignment'
		, 'Add-PpacEnvironmentRbacRoleMember'
		, 'Add-PpacEnvironmentRuleBasedPolicyAssignment'

		, 'Add-PpacSecurityRoleMember'
		, 'Add-PpacTeamOnSecurityGroup'
		, 'Add-PpacUser'

		, 'Add-PpePublisher'
		, 'Add-PpeSolution'

		, 'Add-UdeWindowsDefenderRules'

		, 'Clear-UdeCredentialCache'
		, 'Clear-UdeDbJitCache'
		, 'Clear-UdeOrphanedConfig'

		, 'Compare-BapEnvironmentD365App'
		, 'Compare-BapEnvironmentUser'
		, 'Compare-BapEnvironmentVirtualEntity'

		, 'Confirm-BapEnvironmentIntegration'
		, 'Confirm-UdeVs2022Installation'

		, 'Export-UdeModelLabel'

		, 'Get-BapEnvironment'
		, 'Get-BapEnvironmentD365App'
		, 'Get-BapEnvironmentLinkEnterprisePolicy'
		, 'Get-BapEnvironmentOperation'
		, 'Get-BapEnvironmentPowerApp'
		, 'Get-BapEnvironmentVirtualEntity'

		, 'Get-BapTenant'
		, 'Get-BapTenantDetail'
		, 'Get-BapToolsAuthProvider'

		, 'Get-FscmDmfEntity'
		, 'Get-FscmEntraApplication'
		, 'Get-FscmEnvironmentVersion'
		, 'Get-FscmInstalledModel'
		, 'Get-FscmOdata'
		, 'Get-FscmOdataAction'
		, 'Get-FscmOdataEntity'
		, 'Get-FscmOdataToken'
		, 'Get-FscmRestService'
		, 'Get-FscmSecurityRole'
		, 'Get-FscmSecurityRoleMember'
		, 'Get-FscmUser'

		, 'Get-GraphGroupMember'

		, 'Get-PpacAdminManagementApplication'
		, 'Get-PpacApplicationUser'
		, 'Get-PpacD365App'
		, 'Get-PpacD365OperationHistory'
		, 'Get-PpacD365PlatformUpdate'
		, 'Get-PpacD365Properties'
		, 'Get-PpacD365Version'
		, 'Get-PpacDeployLocation'
		, 'Get-PpacEnvironment'
		, 'Get-PpacEnvironmentAcpPolicy'
		, 'Get-PpacEnvironmentConnection'
		, 'Get-PpacEnvironmentConnector'
		, 'Get-PpacEnvironmentDlpPolicy'
		, 'Get-PpacEnvironmentGroup'
		, 'Get-PpacEnvironmentGroupAcpPolicy'
		, 'Get-PpacEnvironmentGroupRbacRoleMember'
		, 'Get-PpacEnvironmentGroupRuleBasedPolicy'
		, 'Get-PpacEnvironmentRbacRoleAssignment'
		, 'Get-PpacEnvironmentRbacRoleMember'
		, 'Get-PpacEnvironmentRuleBasedPolicy'
		, 'Get-PpacFinOpsAsset'
		, 'Get-PpacFinOpsBuild'
		, 'Get-PpacFinOpsCopyOperation'
		, 'Get-PpacFinOpsPlatform'
		, 'Get-PpacFinOpsVersion'
		, 'Get-PpacRbacRole'
		, 'Get-PpacRbacRoleAssignment'
		, 'Get-PpacRbacRoleMember'

		, 'Get-PpacSecurityRole'
		, 'Get-PpacSecurityRoleMember'
		, 'Get-PpacSecurityRoleTable'
		, 'Get-PpacTable'
		, 'Get-PpacTeam'
		, 'Get-PpacTenantAcpPolicy'
		, 'Get-PpacTenantCapacity'
		, 'Get-PpacTenantConnector'
		, 'Get-PpacTenantDlpPolicy'
		, 'Get-PpacTenantEntitlement'
		, 'Get-PpacTenantRuleBasedPolicy'
		, 'Get-PpacUser'

		, 'Get-PpeOdata'
		, 'Get-PpeOdataEntity'
		, 'Get-PpeOperation'
		, 'Get-PpeCustomApi'
		, 'Get-PpeDataLakeFolder'
		, 'Get-PpeLinkData'
		, 'Get-PpeLinkDataAvailableTable'
		, 'Get-PpeLinkDataLakeTable'
		, 'Get-PpeLinkDataSchedule'
		, 'Get-PpeLinkDataTable'
		, 'Get-PpeLinkDataTableState'

		, 'Get-PpePublisher'

		, 'Get-PpeSolution'
		, 'Get-PpeSolutionHistory'

		, 'Get-UdeConfig'
		, 'Get-UdeConnection'
		, 'Get-UdeCredentialCache'
		, 'Get-UdeDbJit'
		, 'Get-UdeDbJitCache'
		, 'Get-UdeDeveloperFile'
		, 'Get-UdeEnvironment'
		, 'Get-UdeEnvironmentModel'
		, 'Get-UdeNuget'
		, 'Get-UdePackageLocalDirectory'
		, 'Get-UdePackageModel'
		, 'Get-UdeVsPackageDeploy'
		, 'Get-UdeVsPowerPlatformExtensionHistory'
		, 'Get-UdeXrefDb'

		, 'Get-UnifiedEnvironment'
		, 'Get-UnifiedEnvironmentModule'
		, 'Get-UnifiedEnvironmentOperationError'
		, 'Get-UnifiedEnvironmentPackage'

		, 'Import-PpeSolution'

		, 'Invoke-BapEnvironmentInstallD365App'
		, 'Invoke-BapInstallAzCopy'
		, 'Invoke-BapInstallAzCli'

		, 'Invoke-FscmDmfEntityMetadataRefresh'
		, 'Invoke-FscmOdataAction'
		, 'Invoke-FscmRestService'

		, 'Invoke-PpacD365AppInstall'
		, 'Invoke-PpacD365PlatformUpdate'
		, 'Invoke-PpacD365VersionUpdate'

		, 'Invoke-PpePublishAllCustomizations'

		, 'Invoke-UdeDbQuery'

		, 'Install-UdeModel'

		, 'New-PpacEnvironmentDlpPolicy'
		, 'New-PpacSecurityRole'
		, 'New-PpacTenantAcpPolicy'
		, 'New-PpacTenantDlpPolicy'
		, 'New-PpacTenantRuleBasedPolicy'

		, 'New-UnifiedEnvironment'
		, 'New-UnifiedEnvironmentV2'

		, 'Remove-BapTenantDetail'
		, 'Remove-FscmUser'
		, 'Remove-PpacEnvironmentDlpPolicy'
		, 'Remove-PpacEnvironmentGroupRbacRoleMember'
		, 'Remove-PpacEnvironmentRbacRoleMember'
		, 'Remove-PpacRbacRoleMember'
		, 'Remove-PpacTenantAcpPolicyRuleSet'
		, 'Remove-PpacTenantDlpPolicy'
		, 'Remove-PpacTenantRuleBasedPolicyRuleSet'
		, 'Remove-PpacUser'
		, 'Remove-PpeSolution'
		, 'Remove-UdeEnvironmentModel'

		, 'Remove-UnifiedEnvironmentModule'
		, 'Remove-UnifiedEnvironmentPackage'

		, 'Remove-UnifiedEnvironment'

		, 'Set-BapAzCopyPath'

		, 'Set-BapEnvironmentLinkEnterprisePolicy'
		, 'Set-BapEnvironmentVirtualEntity'
		, 'Set-BapTenantDetail'
		, 'Set-BapToolsAuthProvider'

		, 'Set-FscmUserAccess'

		, 'Set-PpacAdminMode'
		, 'Set-PpacEnvironmentDlpPolicy'

		, 'Add-PpacRbacRoleMember'

		, 'Set-PpacSecurityGroup'
		, 'Set-PpacSecurityRoleTable'
		, 'Set-PpacTeamSecurityRole'
		, 'Set-PpacTenantAcpPolicy'
		, 'Set-PpacTenantDlpPolicy'
		, 'Set-PpacTenantRuleBasedPolicy'

		, 'Set-UdeConfig'
		, 'Set-UdeDbJitCache'
		, 'Set-UdeEnvironmentInSession'

		, 'Start-PpacFinOpsPartialCopy'
		, 'Start-UdeDatabaseRefresh'
		, 'Start-UdeDbSsms'

		, 'Switch-BapTenant'

		, 'Update-BapEnvironmentVirtualEntityMetadata'

		, 'Wait-PpacD365Operation'
		, 'Wait-PpacFinOpsCopyOperation'
		# BEGIN SDK EXPORTS
		, 'Get-UnifiedEnvironmentMaintenance'
		, 'Set-UnifiedEnvironmentMaintenance'
		, 'Get-PpacTenantD365App'
		, 'Get-PpacTenantProvisioningDefault'
		# END SDK EXPORTS

	)

	# Cmdlets to export from this module
	CmdletsToExport   = ''

	# Variables to export from this module
	VariablesToExport = ''

	# Aliases to export from this module
	AliasesToExport   = ''

	# List of all modules packaged with this module
	ModuleList        = @()

	# List of all files packaged with this module
	FileList          = @()

	# Private data to pass to the module specified in ModuleToProcess. This may also contain a PSData hashtable with additional module metadata used by PowerShell.
	PrivateData       = @{

		#Support for PowerShellGet galleries.
		PSData = @{

			# Tags applied to this module. These help with module discovery in online galleries.
			# Tags = @()

			# A URL to the license for this module.
			# LicenseUri = ''

			# A URL to the main website for this project.
			# ProjectUri = ''

			# A URL to an icon representing this module.
			# IconUri = ''

			# ReleaseNotes of this module
			# ReleaseNotes = ''

		} # End of PSData hashtable

	} # End of PrivateData hashtable
}
