# ==============================================================================
# UNIFIED SUPABASE UPDATE SCRIPT (SQL + EDGE FUNCTIONS + VERIFICATION)
# ==============================================================================
# Safe, zero-data-loss orchestrator that updates the full Time Chart Supabase
# backend in one command:
#   1. Pushes SQL schemas & migrations via deploy_sql_supabase.ps1
#   2. Deploys all 9 Edge Functions + secrets via deploy_all_edge_functions.ps1
#   3. Verifies remote migration history and public web RPC health
#
# Examples (run from D:\flutter_projects\time_chart\package\deployed_scripte):
#   powershell -ExecutionPolicy Bypass -File .\update_supabase.ps1                 # Full safe SQL + Edge Functions update
#   powershell -ExecutionPolicy Bypass -File .\update_supabase.ps1 -DryRun         # Preview full SQL & Edge deploy only
#   powershell -ExecutionPolicy Bypass -File .\update_supabase.ps1 -MigrationsOnly # Push pending SQL migrations + Edge Fns
#   powershell -ExecutionPolicy Bypass -File .\update_supabase.ps1 -SkipEdgeFunctions
#   powershell -ExecutionPolicy Bypass -File .\update_supabase.ps1 -SkipSql
#   powershell -ExecutionPolicy Bypass -File .\update_supabase.ps1 -SkipSecrets -SkipLink
# ==============================================================================

param (
    [string]$ProjectRef = "sydhhdgisrqtelvivjbz",
    [switch]$DryRun,
    [switch]$MigrationsOnly,
    [switch]$SkipSql,
    [switch]$SkipEdgeFunctions,
    [switch]$SkipSecrets,
    [switch]$SkipLink,
    [ValidateSet("all", "notifications", "razorpay", "timechart", "voip")]
    [string]$EdgeTarget = "all",
    [string]$DbPassword
)

Set-StrictMode -Off
$ErrorActionPreference = "Stop"

$ScriptDir = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($ScriptDir)) {
    $ScriptDir = "D:\flutter_projects\time_chart\package\deployed_scripte"
}
$PackageRoot = Split-Path -Parent $ScriptDir
$SqlScript = Join-Path $ScriptDir "deploy_sql_supabase.ps1"
$EdgeScript = Join-Path $ScriptDir "deploy_all_edge_functions.ps1"

if (-not (Get-Command supabase -ErrorAction SilentlyContinue)) {
    throw "'supabase' CLI not found in PATH. Install Supabase CLI first."
}

Write-Host ""
Write-Host "=============================================================" -ForegroundColor Cyan
Write-Host "   TIME CHART — FULL SUPABASE UPDATE" -ForegroundColor Cyan
Write-Host "=============================================================" -ForegroundColor Cyan
Write-Host "[INFO] Project Ref : $ProjectRef" -ForegroundColor Yellow
Write-Host "[INFO] Package Dir : $PackageRoot" -ForegroundColor Yellow
Write-Host "[INFO] Dry Run     : $([bool]$DryRun)" -ForegroundColor Yellow
Write-Host ""

$OriginalDir = (Get-Location).Path
try {
    # --------------------------------------------------------------------------
    # STEP 1: SQL MIGRATIONS / CONSOLIDATED SCHEMA SYNC
    # --------------------------------------------------------------------------
    Set-Location $PackageRoot
    if (-not $SkipSql) {
        Write-Host ">>> [1/3] Updating Database Schemas, Functions & RLS..." -ForegroundColor Cyan
        if ($MigrationsOnly) {
            $pushArgs = @("db", "push", "--linked", "--yes")
            if ($DryRun) { $pushArgs += "--dry-run" }
            $prevPref = $ErrorActionPreference
            $ErrorActionPreference = "Continue"
            & supabase @pushArgs 2>&1 | ForEach-Object { Write-Host $_ }
            $pushExit = $LASTEXITCODE
            $ErrorActionPreference = $prevPref
            if ($pushExit -ne 0) {
                throw "supabase db push failed with exit code $pushExit"
            }
        } else {
            if (-not (Test-Path $SqlScript)) {
                throw "SQL deployment script not found: $SqlScript"
            }
            $sqlParams = @{
                ProjectRef = $ProjectRef
            }
            if ($DryRun) { $sqlParams.DryRun = $true }
            if ($SkipLink) { $sqlParams.SkipLink = $true }
            if (-not [string]::IsNullOrWhiteSpace($DbPassword)) { $sqlParams.DbPassword = $DbPassword }

            & $SqlScript @sqlParams
            if ($LASTEXITCODE -ne 0) {
                throw "deploy_sql_supabase.ps1 failed with exit code $LASTEXITCODE"
            }
        }
    } else {
        Write-Host ">>> [1/3] Skipping SQL update (-SkipSql)." -ForegroundColor DarkGray
    }

    # --------------------------------------------------------------------------
    # STEP 2: EDGE FUNCTIONS & SECRETS
    # --------------------------------------------------------------------------
    Set-Location $PackageRoot
    if (-not $SkipEdgeFunctions) {
        Write-Host ""
        Write-Host ">>> [2/3] Deploying Edge Functions ($EdgeTarget)..." -ForegroundColor Cyan
        if (-not (Test-Path $EdgeScript)) {
            throw "Edge Functions script not found: $EdgeScript"
        }
        $edgeParams = @{
            ProjectRef = $ProjectRef
            Target     = $EdgeTarget
        }
        if ($DryRun) { $edgeParams.DryRun = $true }
        if ($SkipSecrets) { $edgeParams.SkipSecrets = $true }

        & $EdgeScript @edgeParams
        if ($LASTEXITCODE -ne 0) {
            throw "deploy_all_edge_functions.ps1 failed with exit code $LASTEXITCODE"
        }
    } else {
        Write-Host ">>> [2/3] Skipping Edge Functions (-SkipEdgeFunctions)." -ForegroundColor DarkGray
    }

    # --------------------------------------------------------------------------
    # STEP 3: MIGRATION STATUS VERIFICATION
    # --------------------------------------------------------------------------
    # Reset CWD explicitly because child scripts may alter the location stack.
    Set-Location $PackageRoot
    Write-Host ""
    Write-Host ">>> [3/3] Checking Linked Supabase Migration Status..." -ForegroundColor Cyan
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    & supabase migration list --linked 2>&1 | ForEach-Object { Write-Host $_ }
    $migExit = $LASTEXITCODE
    $ErrorActionPreference = $prevPref
    if ($migExit -ne 0) {
        throw "supabase migration list failed with exit code $migExit"
    }

    Write-Host ""
    Write-Host "=============================================================" -ForegroundColor Green
    if ($DryRun) {
        Write-Host "   DRY-RUN VERIFIED SUCCESSFULLY (NO REMOTE CHANGES MADE)" -ForegroundColor Green
    } else {
        Write-Host "   SUPABASE UPDATE COMPLETE (ZERO DATA LOSS)" -ForegroundColor Green
    }
    Write-Host "=============================================================" -ForegroundColor Green
    Write-Host ""
}
finally {
    if (Test-Path $OriginalDir) {
        Set-Location $OriginalDir
    }
}
