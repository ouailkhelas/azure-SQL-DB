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

.PARAMETER StartIP
    Start IP address for the rule

.PARAMETER EndIP
    End IP address for the rule (same as StartIP for single IP)

.PARAMETER CSV
Path to CSV file with columns: RuleName,StartIP,EndIP

.EXAMPLE
    # Add single IP
    .\Configure-Firewall.ps1 -ServerName "prod-sql" -ResourceGroupName "rg-sql" `
        -RuleName "AppServer1" -StartIP "40.112.10.5" -EndIP "40.112.10.5"

.EXAMPLE
    # Add IP range
    .\Configure-Firewall.ps1 -ServerName "prod-sql" -ResourceGroupName "rg-sql" `
        -RuleName "AppServers" -StartIP "40.112.10.1" -EndIP "40.112.10.50"

.EXAMPLE
    # Bulk import from CSV
    .\Configure-Firewall.ps1 -ServerName "prod-sql" -ResourceGroupName "rg-sql" -CSVPath "firewall-rules.csv"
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

# Import required module
Import-Module Az.Sql

# Connect to Azure (if not already connected)
$context = Get-AzContext
if (!$context) {
    Write-Host "Connecting to Azure..." -ForegroundColor Yellow
    Connect-AzAccount
}

Write-Host "`n=== Azure SQL Server Firewall Configuration ===" -ForegroundColor Green
Write-Host "Server: $ServerName" -ForegroundColor Cyan
Write-Host "Resource Group: $ResourceGroupName" -ForegroundColor Cyan

# Function to add firewall rule
function Add-FirewallRule {
    param($Name, $Start, $End)
    
    try {
        # Check if rule already exists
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

# Process based on input type
if ($CSVPath) {
    # Bulk import from CSV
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
    # Single rule creation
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

# List all current firewall rules
Write-Host "`n=== Current Firewall Rules ===" -ForegroundColor Cyan
$currentRules = Get-AzSqlServerFirewallRule `
    -ResourceGroupName $ResourceGroupName `
    -ServerName $ServerName

$currentRules | Format-Table FirewallRuleName, StartIpAddress, EndIpAddress -AutoSize

Write-Host "`nTotal rules: $($currentRules.Count)" -ForegroundColor White
Write-Host "`nNote: It may take 1-2 minutes for changes to propagate" -ForegroundColor Yellow
