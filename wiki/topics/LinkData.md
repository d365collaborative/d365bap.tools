<!--
topic: d365bap.tools.Ppe.LinkData
parent: d365bap.tools.Ppe
keywords: link data, fabric, synapse, data lake, dataverse, finance and operations, shortcuts
-->

# Link data

Link data is the Maker page that connects an environment to Fabric or a data lake. These cmdlets read that configuration without changing it.

## The ladder

- Get-PpeLinkData - the configured links, with their workspace or storage destination.
- Get-PpeLinkDataTable - the tables configured in the links, with sync and Fabric status.
- Get-PpeLinkDataLakeTable - what exists in the lake: configured rows, generated metadata, and history.
- Get-PpeLinkDataAvailableTable - tables that can be linked, from Dataverse or finance and operations.
- Get-PpeLinkDataTableState - advanced raw sync state.
- Get-PpeLinkDataSchedule - the sync schedule behind each profile.
- Get-PpeDataLakeFolder - the lake folders and their attached databases.

## Generations

Fabric links use a workspace and lakehouse and write shortcuts. Data lake links write to ADLS. AccessType Legacy marks the legacy data lake links; the Export to Data Lake add-in is retired and the UI warns about its shutdown, while Azure Synapse Link is unaffected.

## Example

```pwsh
Get-PpeLinkData -EnvironmentId "ContosoEnv"
Get-PpeLinkData -EnvironmentId "ContosoEnv" | Get-PpeLinkDataTable
Get-PpeLinkDataLakeTable -EnvironmentId "ContosoEnv" -Include Metadata, History
Get-PpeLinkDataAvailableTable -EnvironmentId "ContosoEnv" -Kind FinOps
```
