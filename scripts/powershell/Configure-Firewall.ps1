<#
.SYNOPSIS
    Configure Azure SQL Server firewall rules

.DESCRIPTION
    Automates firewall rule creation for Azure SQL Server.
    Supports single IP, IP ranges, and bulk rule creation from CSV.

.PARAMETER ServerName
    Azure SQL Server name (without .database.windows.net)

.PARAMETER ResourceGroupName
    Resource group containing the SQL Server

.PARAMETER RuleName
    Name for the firewall rule
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [string]$ServerName,
    
    [Parameter(Mandatory=$true)]
    [string]$ResourceGroupName,
    
    [Parameter(Mandatory=$false)]
    [string]$RuleName,
    
    [Parameter(Mandatory=$false)]
    [string]$StartIP,
    
    [Parameter(Mandatory=$false)]
    [string]$EndIP,
    
    [Parameter(Mandatory=$false)]
    [string]$CSVPath
)

Import-Module Az.Sql

$context = Get-AzContext
if (!$context) {
    Write-Host "Connecting to Azure..." -ForegroundColor Yellow
    Connect-AzAccount
}

Write-Host "`n=== Azure SQL Server Firewall Configuration ===" -ForegroundColor Green
Write-Host "Server: $ServerName" -ForegroundColor Cyan
Write-Host "Resource Group: $ResourceGroupName" -ForegroundColor Cyan

function Add-FirewallRule {
    param($Name, $Start, $End)
    
    try {
        $existingRule = Get-AzSqlServerFirewallRule `
            -ResourceGroupName $ResourceGroupName `
            -ServerName $ServerName `
            -FirewallRuleName $Name `
            -ErrorAction SilentlyContinue
        
        if ($existingRule) {
            Write-Host "  ⚠ Rule '$Name' already exists - Updating..." -ForegroundColor Yellow
            Set-AzSqlServerFirewallRule `
                -ResourceGroupName $ResourceGroupName `
                -ServerName $ServerName `
                -FirewallRuleName $Name `
                -StartIpAddress $Start `
                -EndIpAddress $End | Out-Null
        } else {
            Write-Host "  ✓ Creating rule '$Name' ($Start - $End)" -ForegroundColor Green
            New-AzSqlServerFirewallRule `
                -ResourceGroupName $ResourceGroupName `
                -ServerName $ServerName `
                -FirewallRuleName $Name `
                -StartIpAddress $Start `
                -EndIpAddress $End | Out-Null
        }
        
        return $true
    }
    catch {
        Write-Host "  ✗ Failed to create rule '$Name': $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
}

if ($CSVPath) {
    Write-Host "`nImporting rules from CSV: $CSVPath" -ForegroundColor Cyan
    
    if (!(Test-Path $CSVPath)) {
        Write-Error "CSV file not found: $CSVPath"
        exit 1
    }
    
    $rules = Import-Csv $CSVPath
    $successCount = 0
    $failCount = 0
    
    foreach ($rule in $rules) {
        if (Add-FirewallRule -Name $rule.RuleName -Start $rule.StartIP -End $rule.EndIP) {
            $successCount++
        } else {
            $failCount++
        }
    }
    
    Write-Host "`n=== Summary ===" -ForegroundColor Green
    Write-Host "Successfully created/updated: $successCount rules" -ForegroundColor Green
    Write-Host "Failed: $failCount rules" -ForegroundColor Red
    
} else {
    if (!$RuleName -or !$StartIP -or !$EndIP) {
        Write-Error "When not using CSV, RuleName, StartIP, and EndIP are required"
        exit 1
    }
    
    Write-Host "`nAdding firewall rule..." -ForegroundColor Cyan
    
    if (Add-FirewallRule -Name $RuleName -Start $StartIP -End $EndIP) {
        Write-Host "`n✓ Firewall rule added successfully" -ForegroundColor Green
    } else {
        Write-Host "`n✗ Failed to add firewall rule" -ForegroundColor Red
        exit 1
    }
}
