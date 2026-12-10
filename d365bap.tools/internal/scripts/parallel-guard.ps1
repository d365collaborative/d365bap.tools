$script:BapParallelWorker = [runspace]::DefaultRunspace.Name -like 'PSTask:*'

if (($script:BapParallelWorker) `
		-and (-not [AppDomain]::CurrentDomain.GetData('d365bap.tools.ParentImported'))) {
	throw "d365bap.tools was imported inside ForEach-Object -Parallel before the parent session imported it. Parallel first imports race inside PSFramework and PowerShell, which can fail the import or hang the process when it exits. Run 'Import-Module d365bap.tools' in the parent session before ForEach-Object -Parallel."
}
