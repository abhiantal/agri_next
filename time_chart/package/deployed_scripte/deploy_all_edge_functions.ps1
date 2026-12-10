# =============================================================
# SUPABASE EDGE FUNCTIONS DEPLOYMENT - TIME CHART
# =============================================================
# Deploys all 4 function groups (9 functions total):
#   notifications/ : send-notification, task-scheduler, test-fcm
#   razorpay/      : create-razorpay-order, verify-razorpay-payment, razorpay-webhook
#   timechart/     : timechart (Universal Web Gateway & Deep Link Router)
#   voip/          : get-ice-servers, send-call-push
#   Secrets        : FCM_SERVICE_ACCOUNT_KEY, RAZORPAY_KEY_ID, RAZORPAY_KEY_SECRET,
#                    RAZORPAY_WEBHOOK_SECRET, TURN_SERVER_URLS, TURN_CREDENTIAL
# =============================================================

param (
    [string]$ProjectRef = "sydhhdgisrqtelvivjbz",
    [ValidateSet("all", "notifications", "razorpay", "timechart", "voip")]
    [string]$Target = "all",
    [string]$EnvFilePath,
    [string]$ServiceAccountPath,
    [switch]$SkipSecrets,
    [switch]$DryRun
)

Set-StrictMode -Off
# Never turn native CLI stderr warnings (e.g. Docker config warnings) into terminating exceptions
$ErrorActionPreference = "Continue"

$ScriptDir = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($ScriptDir)) {
    $ScriptDir = "D:\flutter_projects\time_chart\package\deployed_scripte"
}
$PackageRoot = Split-Path -Parent $ScriptDir
if (-not (Test-Path $PackageRoot)) {
    $PackageRoot = "D:\flutter_projects\time_chart\package"
}
$ProjectRoot = Split-Path -Parent $PackageRoot
if (-not (Test-Path $ProjectRoot)) {
    $ProjectRoot = "D:\flutter_projects\time_chart"
}

if ([string]::IsNullOrWhiteSpace($EnvFilePath)) {
    $EnvFilePath = Join-Path $ProjectRoot ".env"
}
if ([string]::IsNullOrWhiteSpace($ServiceAccountPath)) {
    $ServiceAccountPath = Join-Path $PackageRoot "terminal_key\service_account.json"
}

$EdgeFunctionsDir = Join-Path $PackageRoot "supabase_edge_functions"
$NotifSourceDir = Join-Path $EdgeFunctionsDir "notifications"
$RazorpaySourceDir = Join-Path $EdgeFunctionsDir "razorpay"
$TimechartSourceDir = Join-Path $EdgeFunctionsDir "timechart"
$VoipSourceDir = Join-Path $EdgeFunctionsDir "voip"

$DeployWorkDir = $PackageRoot
$FunctionsDir = Join-Path $PackageRoot "supabase\functions"

$IsScriptFile = -not [string]::IsNullOrWhiteSpace($PSScriptRoot)

function Invoke-DeployEdgeFunctions {
    param (
        [string]$ProjectRef,
        [string]$Target,
        [string]$EnvFilePath,
        [string]$ServiceAccountPath,
        [bool]$SkipSecrets,
        [bool]$DryRun,
        [bool]$IsScriptFile
    )

try {
    Write-Host ""
    Write-Host "=============================================================" -ForegroundColor Cyan
    Write-Host "   SUPABASE EDGE FUNCTIONS DEPLOYMENT (TIME CHART)"           -ForegroundColor Cyan
    Write-Host "=============================================================" -ForegroundColor Cyan
    Write-Host "[INFO] Project Ref : $ProjectRef"                              -ForegroundColor Yellow
    Write-Host "[INFO] Target      : $Target"                                  -ForegroundColor Yellow
    Write-Host "[INFO] Functions   : $EdgeFunctionsDir"                        -ForegroundColor Yellow

    # -------------------------------------------------------
    # STEP 1 - CHECK PREREQUISITES
    # -------------------------------------------------------
    if (-not (Get-Command supabase -ErrorAction SilentlyContinue)) {
        throw "'supabase' CLI not found. Install it and ensure it is in your PATH."
    }

    # -------------------------------------------------------
    # STEP 2 - LINK PROJECT
    # -------------------------------------------------------
    Write-Host ""
    Write-Host "[STEP 1] Linking Supabase project ($ProjectRef)..." -ForegroundColor Cyan
    Push-Location $DeployWorkDir

    $tempDir = Join-Path $DeployWorkDir "supabase\.temp"
    $tempRefPath = Join-Path $tempDir "project-ref"

    if (-not (Test-Path $tempRefPath)) {
        $sqlTempRef = Join-Path $PackageRoot "supabase\.temp\project-ref"
        if (Test-Path $sqlTempRef) {
            New-Item -ItemType Directory -Force -Path $tempDir | Out-Null
            Copy-Item -Path $sqlTempRef -Destination $tempRefPath -Force
        }
    }

    $isLinked = $false

    if (Test-Path $tempRefPath) {
        $existing = (Get-Content $tempRefPath -ErrorAction SilentlyContinue).Trim()
        if ($existing -eq $ProjectRef) {
            $isLinked = $true
            Write-Host "   [OK] Already linked to: $ProjectRef" -ForegroundColor Green
        }
    }

    if (-not $isLinked) {
        if (-not $DryRun) {
            supabase link --project-ref $ProjectRef
            if ($LASTEXITCODE -ne 0) {
                Write-Host "   [WARN] Link returned non-zero. Will use --project-ref flag for each command." -ForegroundColor Yellow
            }
            else {
                Write-Host "   [OK] Project linked." -ForegroundColor Green
            }
        }
        else {
            Write-Host "   [DRY-RUN] Simulating deployment for project ref: $ProjectRef" -ForegroundColor Green
        }
    }

    # -------------------------------------------------------
    # STEP 3 - SET SECRETS
    # -------------------------------------------------------
    if (-not $SkipSecrets) {
        Write-Host ""
        Write-Host "[STEP 2] Configuring Secrets..." -ForegroundColor Cyan

        # A. FCM
        if ($Target -in @("all", "notifications", "voip")) {
            Write-Host "   Checking FCM Service Account..." -ForegroundColor White
            if (Test-Path $ServiceAccountPath) {
                try {
                    $bytes = [System.IO.File]::ReadAllBytes($ServiceAccountPath)
                    $base64 = [System.Convert]::ToBase64String($bytes)
                    if (-not $DryRun) {
                        supabase secrets set FCM_SERVICE_ACCOUNT_KEY="$base64" --project-ref $ProjectRef
                        if ($LASTEXITCODE -eq 0) {
                            Write-Host "   [OK] FCM secret set." -ForegroundColor Green
                        }
                        else {
                            Write-Host "   [WARN] Could not set FCM secret." -ForegroundColor Yellow
                        }
                    } else {
                        Write-Host "   [DRY-RUN] FCM service account found and valid ($ServiceAccountPath)." -ForegroundColor Green
                    }
                }
                catch {
                    Write-Host "   [ERROR] FCM encode failed: $($_.Exception.Message)" -ForegroundColor Red
                }
            }
            else {
                Write-Host "   [WARN] Service account not found: $ServiceAccountPath" -ForegroundColor Yellow
            }
        }

        # B. Razorpay
        if ($Target -in @("all", "razorpay")) {
            Write-Host "   Checking Razorpay credentials..." -ForegroundColor White
            $rpKeyId = ""
            $rpSecret = ""
            $rpWebhook = ""

            if (Test-Path $EnvFilePath) {
                $dq = '"'
                Get-Content $EnvFilePath | ForEach-Object {
                    $line = $_.Trim()
                    if ($line -match '^RAZORPAY_KEY_ID\s*=\s*(.+)$')         { $rpKeyId   = $Matches[1].Trim().Trim($dq).Trim("'") }
                    if ($line -match '^RAZORPAY_KEY_SECRET\s*=\s*(.+)$')     { $rpSecret  = $Matches[1].Trim().Trim($dq).Trim("'") }
                    if ($line -match '^RAZORPAY_WEBHOOK_SECRET\s*=\s*(.+)$') { $rpWebhook = $Matches[1].Trim().Trim($dq).Trim("'") }
                }
            }

            if ([string]::IsNullOrWhiteSpace($rpWebhook) -and -not [string]::IsNullOrWhiteSpace($rpSecret)) {
                $rpWebhook = $rpSecret
            }

            if (-not [string]::IsNullOrWhiteSpace($rpKeyId) -and -not [string]::IsNullOrWhiteSpace($rpSecret)) {
                if (-not $DryRun) {
                    supabase secrets set RAZORPAY_KEY_ID="$rpKeyId" RAZORPAY_KEY_SECRET="$rpSecret" RAZORPAY_WEBHOOK_SECRET="$rpWebhook" --project-ref $ProjectRef
                    if ($LASTEXITCODE -eq 0) {
                        Write-Host "   [OK] Razorpay secrets set." -ForegroundColor Green
                    }
                    else {
                        Write-Host "   [WARN] Could not set Razorpay secrets." -ForegroundColor Yellow
                    }
                } else {
                    Write-Host "   [DRY-RUN] Razorpay credentials found in $EnvFilePath." -ForegroundColor Green
                }
            }
            else {
                Write-Host "   [INFO] Razorpay credentials not found in $EnvFilePath - configure in Dashboard." -ForegroundColor Yellow
            }
        }

        # C. WebRTC / TURN Credentials (Optional)
        if ($Target -in @("all", "voip") -and (Test-Path $EnvFilePath)) {
            $turnUrls = ""
            $turnUser = ""
            $turnPass = ""
            $meteredKey = ""
            $dq = '"'
            Get-Content $EnvFilePath | ForEach-Object {
                $line = $_.Trim()
                if ($line -match '^TURN_SERVER_URLS\s*=\s*(.+)$') { $turnUrls   = $Matches[1].Trim().Trim($dq).Trim("'") }
                if ($line -match '^TURN_USERNAME\s*=\s*(.+)$')    { $turnUser   = $Matches[1].Trim().Trim($dq).Trim("'") }
                if ($line -match '^TURN_CREDENTIAL\s*=\s*(.+)$')  { $turnPass   = $Matches[1].Trim().Trim($dq).Trim("'") }
                if ($line -match '^METERED_API_KEY\s*=\s*(.+)$')  { $meteredKey = $Matches[1].Trim().Trim($dq).Trim("'") }
            }
            if (-not [string]::IsNullOrWhiteSpace($turnUrls) -and -not [string]::IsNullOrWhiteSpace($turnUser) -and -not [string]::IsNullOrWhiteSpace($turnPass)) {
                if (-not $DryRun) {
                    & supabase secrets set "TURN_SERVER_URLS=$turnUrls" "TURN_USERNAME=$turnUser" "TURN_CREDENTIAL=$turnPass" --project-ref $ProjectRef
                    if ($LASTEXITCODE -eq 0) {
                        Write-Host "   [OK] TURN secrets set." -ForegroundColor Green
                    }
                    else {
                        Write-Host "   [WARN] Could not set TURN secrets." -ForegroundColor Yellow
                    }
                } else {
                    Write-Host "   [DRY-RUN] Custom TURN credentials detected." -ForegroundColor Green
                }
            }
        }
    }
    else {
        Write-Host "[STEP 2] Skipping secrets (-SkipSecrets)." -ForegroundColor Yellow
    }

    # -------------------------------------------------------
    # STEP 4 - VERIFY FOLDER STRUCTURE
    # -------------------------------------------------------
    Write-Host ""
    Write-Host "[STEP 2.5] Verifying 4-Folder Structure..." -ForegroundColor Cyan
    Write-Host "   notifications/ : send-notification, task-scheduler, test-fcm" -ForegroundColor Gray
    Write-Host "   razorpay/      : create-razorpay-order, verify-razorpay-payment, razorpay-webhook" -ForegroundColor Gray
    Write-Host "   timechart/     : timechart (Universal Web Gateway & Deep Link Router)" -ForegroundColor Gray
    Write-Host "   voip/          : get-ice-servers, send-call-push" -ForegroundColor Gray

    # -------------------------------------------------------
    # STEP 5 - BUILD DEPLOY LIST
    # -------------------------------------------------------
    $defs = [System.Collections.Generic.List[hashtable]]::new()

    if ($Target -in @("all", "notifications")) {
        $defs.Add(@{ Name = "send-notification"; NoJwt = $false; Desc = "FCM Notification Dispatcher" })
        $defs.Add(@{ Name = "task-scheduler"; NoJwt = $false; Desc = "Background Queue & Cron Sweeper" })
        $defs.Add(@{ Name = "test-fcm"; NoJwt = $false; Desc = "FCM Diagnostic & Test Utility" })
    }

    if ($Target -in @("all", "razorpay")) {
        $defs.Add(@{ Name = "create-razorpay-order"; NoJwt = $false; Desc = "Razorpay Order Creation" })
        $defs.Add(@{ Name = "verify-razorpay-payment"; NoJwt = $false; Desc = "Payment Signature Verification" })
        $defs.Add(@{ Name = "razorpay-webhook"; NoJwt = $true; Desc = "Razorpay Webhook Handler" })
    }

    if ($Target -in @("all", "timechart")) {
        $defs.Add(@{ Name = "timechart"; NoJwt = $true; Desc = "Universal Web Gateway & Deep Link Router" })
    }

    if ($Target -in @("all", "voip")) {
        $defs.Add(@{ Name = "get-ice-servers"; NoJwt = $false; Desc = "WebRTC STUN/TURN Discovery Endpoint" })
        $defs.Add(@{ Name = "send-call-push"; NoJwt = $false; Desc = "High-Priority VoIP Call Push (FCM/APNs)" })
    }

    # -------------------------------------------------------
    # STEP 6 - DEPLOY
    # -------------------------------------------------------
    Write-Host ""
    Write-Host "[STEP 3] Deploying $($defs.Count) functions..." -ForegroundColor Cyan

    if (-not (Test-Path $FunctionsDir)) {
        New-Item -ItemType Directory -Force -Path $FunctionsDir | Out-Null
    }

    $results = [System.Collections.Generic.List[PSCustomObject]]::new()

    foreach ($def in $defs) {
        $name = $def.Name
        $path = "$FunctionsDir\$name"
        $staged = $false
        $noJwt = $def.NoJwt
        $desc = $def.Desc

        # Stage fresh function into supabase/functions
        if (Test-Path "$NotifSourceDir\$name") {
            if (Test-Path $path) { Remove-Item -Path $path -Recurse -Force -ErrorAction SilentlyContinue }
            Copy-Item -Path "$NotifSourceDir\$name" -Destination $path -Recurse -Force
            if (Test-Path "$NotifSourceDir\_shared") {
                $sharedDest = Join-Path $FunctionsDir "_shared"
                if (Test-Path $sharedDest) { Remove-Item -Path $sharedDest -Recurse -Force -ErrorAction SilentlyContinue }
                Copy-Item -Path "$NotifSourceDir\_shared" -Destination $sharedDest -Recurse -Force
            }
            $staged = $true
        }
        elseif (Test-Path "$RazorpaySourceDir\$name") {
            if (Test-Path $path) { Remove-Item -Path $path -Recurse -Force -ErrorAction SilentlyContinue }
            Copy-Item -Path "$RazorpaySourceDir\$name" -Destination $path -Recurse -Force
            $staged = $true
        }
        elseif ($name -eq "timechart" -and (Test-Path "$TimechartSourceDir")) {
            if (Test-Path $path) { Remove-Item -Path $path -Recurse -Force -ErrorAction SilentlyContinue }
            New-Item -ItemType Directory -Force -Path $path | Out-Null
            Copy-Item -Path "$TimechartSourceDir\*" -Destination $path -Recurse -Force
            $staged = $true
        }
        elseif (Test-Path "$VoipSourceDir\$name") {
            if (Test-Path $path) { Remove-Item -Path $path -Recurse -Force -ErrorAction SilentlyContinue }
            Copy-Item -Path "$VoipSourceDir\$name" -Destination $path -Recurse -Force
            $staged = $true
        }

        Write-Host ""
        Write-Host "   -> $name ($desc)..." -ForegroundColor White

        $entryPoint = Join-Path $path "index.ts"
        if (-not (Test-Path $path) -or -not (Test-Path $entryPoint)) {
            Write-Host "      [ERROR] Not found (or missing index.ts): $path" -ForegroundColor Red
            $results.Add([PSCustomObject]@{ Function = $name; Status = "MISSING"; Url = "N/A" })
            if ($staged) {
                Remove-Item -Path $path -Recurse -Force -ErrorAction SilentlyContinue
                if (Test-Path "$FunctionsDir\_shared") {
                    Remove-Item -Path "$FunctionsDir\_shared" -Recurse -Force -ErrorAction SilentlyContinue
                }
            }
            continue
        }

        if ($DryRun) {
            $url = "https://${ProjectRef}.supabase.co/functions/v1/$name"
            Write-Host "      [DRY-RUN READY] Function verified & staged (NoJwt: $noJwt) -> $url" -ForegroundColor Green
            $results.Add([PSCustomObject]@{ Function = $name; Status = "READY"; Url = $url })
            if ($staged) {
                Remove-Item -Path $path -Recurse -Force -ErrorAction SilentlyContinue
                if (Test-Path "$FunctionsDir\_shared") {
                    Remove-Item -Path "$FunctionsDir\_shared" -Recurse -Force -ErrorAction SilentlyContinue
                }
            }
            continue
        }

        $deployArgs = @("functions", "deploy", $name, "--project-ref", $ProjectRef)
        if ($noJwt) { $deployArgs += "--no-verify-jwt" }
        $exitCode = 1

        # Try --use-api (Docker-free)
        try {
            & supabase @deployArgs --use-api
            $exitCode = $LASTEXITCODE
        }
        catch {
            $exitCode = 1
        }

        # Fallback to standard
        if ($exitCode -ne 0) {
            Write-Host "      Retrying without --use-api..." -ForegroundColor Yellow
            try {
                & supabase @deployArgs
                $exitCode = $LASTEXITCODE
            }
            catch {
                $exitCode = 1
            }
        }

        $url = "https://${ProjectRef}.supabase.co/functions/v1/$name"

        if ($exitCode -eq 0) {
            Write-Host "      [OK] $name -> $url" -ForegroundColor Green
            $results.Add([PSCustomObject]@{ Function = $name; Status = "SUCCESS"; Url = $url })
        }
        else {
            Write-Host "      [FAIL] $name" -ForegroundColor Red
            $results.Add([PSCustomObject]@{ Function = $name; Status = "FAILED"; Url = $url })
        }

        # Cleanup staged temp dirs
        if ($staged) {
            Remove-Item -Path $path -Recurse -Force -ErrorAction SilentlyContinue
            if (Test-Path "$FunctionsDir\_shared") {
                Remove-Item -Path "$FunctionsDir\_shared" -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    # Clean up empty functions dir
    if (Test-Path $FunctionsDir) {
        $remaining = Get-ChildItem -Path $FunctionsDir -ErrorAction SilentlyContinue
        if ($null -eq $remaining -or $remaining.Count -eq 0) {
            Remove-Item -Path $FunctionsDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    Pop-Location

    # -------------------------------------------------------
    # STEP 7 - REPORT
    # -------------------------------------------------------
    Write-Host ""
    Write-Host "=============================================================" -ForegroundColor Green
    Write-Host "   DEPLOYMENT COMPLETE"                                         -ForegroundColor Green
    Write-Host "=============================================================" -ForegroundColor Green
    $results | Format-Table -AutoSize -Property Function, Status, Url

    Write-Host "Health Checks:" -ForegroundColor Cyan
    Write-Host "  Deep Link  : https://${ProjectRef}.supabase.co/functions/v1/timechart/post/<id>"
    Write-Host "  Webhook    : https://${ProjectRef}.supabase.co/functions/v1/razorpay-webhook"
    Write-Host "============================================================="
    Write-Host ""

    $failedResults = @($results | Where-Object { $_.Status -in @("FAILED", "MISSING") })
    if ($failedResults.Count -gt 0) {
        Write-Host "[ERROR] $($failedResults.Count) function(s) failed or were missing." -ForegroundColor Red
        if ($IsScriptFile) { exit 1 }
        return
    }

}
catch {
    Write-Host ""
    Write-Host "[FATAL] $($_.Exception.Message)" -ForegroundColor Red
    if ($IsScriptFile) { exit 1 }
}
finally {
    Pop-Location -ErrorAction SilentlyContinue
}
}

Invoke-DeployEdgeFunctions -ProjectRef $ProjectRef -Target $Target -EnvFilePath $EnvFilePath -ServiceAccountPath $ServiceAccountPath -SkipSecrets ([bool]$SkipSecrets) -DryRun ([bool]$DryRun) -IsScriptFile $IsScriptFile
