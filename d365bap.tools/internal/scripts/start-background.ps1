if (-not $script:BapParallelWorker) {
	Start-ProvisioningCacheRefresh
	Start-ProvisioningCatalogPreload
	Start-BapTokenPreload
	Start-FinOpsVersionPreload
	Start-BapRbacRolePreload

	[AppDomain]::CurrentDomain.SetData('d365bap.tools.ParentImported', $true)
}
