<#
.SYNOPSIS
    Starts all deallocated lab VMs in Azure and displays the lab endpoints.
.DESCRIPTION
    Starts the Frontend and Backend VMs. Docker containers (restart: unless-stopped)
    resume automatically once each VM boots.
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

Write-Host "[start-lab] Looking up VMs in Resource Group '$ResourceGroup'..." -ForegroundColor Cyan
$vms = az vm list --resource-group $ResourceGroup --query "[].name" -o tsv

if (-not $vms) {
    throw "No VMs found in '$ResourceGroup'."
}

foreach ($vm in $vms) {
    Write-Host "[start-lab] Starting VM '$vm'..." -ForegroundColor Yellow
    az vm start --resource-group $ResourceGroup --name $vm --no-wait | Out-Null
}

Write-Host "[start-lab] Waiting for all VMs to reach 'VM running'..." -ForegroundColor Cyan
foreach ($vm in $vms) {
    az vm wait --resource-group $ResourceGroup --name $vm --custom "instanceView.statuses[?code=='PowerState/running']" | Out-Null
    $state = az vm get-instance-view --resource-group $ResourceGroup --name $vm --query "instanceView.statuses[?starts_with(code, 'PowerState/')].displayStatus" -o tsv
    Write-Host "  - $vm : $state" -ForegroundColor Green
}

Write-Host "`n[start-lab] VMs are running. Allow ~30-60s for Docker containers to finish starting." -ForegroundColor Green
Write-Host "[start-lab] Lab endpoints:" -ForegroundColor Cyan
$hasTfOutput = $false
if (Get-Command terraform -ErrorAction SilentlyContinue) {
    $feUrl = (terraform -chdir="$labRoot" output -raw frontend_url 2>$null)
    if ($LASTEXITCODE -eq 0 -and $feUrl) {
        $hasTfOutput = $true
        terraform -chdir="$labRoot" output frontend_url
        terraform -chdir="$labRoot" output juice_shop_url
        terraform -chdir="$labRoot" output dvwa_url
        terraform -chdir="$labRoot" output fastapi_url
    }
}

if (-not $hasTfOutput) {
    az vm list-ip-addresses --resource-group $ResourceGroup --output table
}
