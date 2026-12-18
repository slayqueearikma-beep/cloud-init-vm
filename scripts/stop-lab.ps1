<#
.SYNOPSIS
    Stops (deallocates) all lab VMs in Azure to stop VM compute billing while preserving the lab.
.DESCRIPTION
    Uses `az vm deallocate` (not `az vm stop`) so Azure stops charging for VM compute.
    Small charges for OS disks and static Public IPs (~cents/day) still apply until `terraform destroy`.
#>
[CmdletBinding()]
param(
    [string]$ResourceGroup
)

$ErrorActionPreference = "Stop"
$labRoot = Split-Path -Parent $PSScriptRoot

if (-not $ResourceGroup) {
    $ResourceGroup = (terraform -chdir="$labRoot" output -raw resource_group_name 2>$null)
    if (-not $ResourceGroup) {
        throw "Could not read resource_group_name from terraform output in '$labRoot'. Pass -ResourceGroup <name>."
    }
}

Write-Host "[stop-lab] Looking up VMs in Resource Group '$ResourceGroup'..." -ForegroundColor Cyan
$vms = az vm list --resource-group $ResourceGroup --query "[].name" -o tsv

if (-not $vms) {
    Write-Host "[stop-lab] No VMs found in '$ResourceGroup'." -ForegroundColor Yellow
    exit 0
}

foreach ($vm in $vms) {
    Write-Host "[stop-lab] Deallocating VM '$vm' (stops compute billing)..." -ForegroundColor Yellow
    az vm deallocate --resource-group $ResourceGroup --name $vm --no-wait | Out-Null
}

Write-Host "[stop-lab] Waiting for all VMs to reach 'VM deallocated'..." -ForegroundColor Cyan
foreach ($vm in $vms) {
    az vm wait --resource-group $ResourceGroup --name $vm --custom "instanceView.statuses[?code=='PowerState/deallocated']" | Out-Null
    $state = az vm get-instance-view --resource-group $ResourceGroup --name $vm --query "instanceView.statuses[?starts_with(code, 'PowerState/')].displayStatus" -o tsv
    Write-Host "  - $vm : $state" -ForegroundColor Green
}

Write-Host "`n[stop-lab] Compute billing is now stopped." -ForegroundColor Green
Write-Host "Note: Small storage/static-IP charges (~cents/day) continue until you run 'terraform destroy'." -ForegroundColor DarkGray
