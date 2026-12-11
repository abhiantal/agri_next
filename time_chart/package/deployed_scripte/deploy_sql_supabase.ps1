# =============================================================
# SUPABASE NATIVE SQL DEPLOYMENT (POWERSHELL)
# =============================================================
# Deploys all modular SQL schemas safely and reliably to Supabase.
# Features:
#  - Strict ordered staging of all modules & helper functions
#  - Self-healing: auto-repairs orphaned remote migration versions
#  - Zero Data Loss: safe in-place schema sync by default
#  - Clean Force Reset: drops & rebuilds schema when requested
# =============================================================

param (
    [string]$ProjectRef = "sydhhdgisrqtelvivjbz",
    [switch]$DryRun,
    [switch]$ForceReset,
    [switch]$IndividualFiles,
    [switch]$SkipLink,
    [string]$DbPassword
)

Set-StrictMode -Off
# Never turn native CLI stderr warnings (e.g. Docker config warnings) into terminating exceptions
$ErrorActionPreference = "Continue"

# Helper function to execute db push with automatic self-healing for missing migration history
function Invoke-SupabaseDbPush {
    param (
        [switch]$DryRun,
        [switch]$IncludeAll
    )

    $maxRetries = 10
    $attempt = 0

    while ($attempt -lt $maxRetries) {
        $attempt++
        $pushArgs = @("db", "push", "--linked", "--yes")
        if ($DryRun) { $pushArgs += "--dry-run" }
        if ($IncludeAll) { $pushArgs += "--include-all" }

        Write-Host "`n[INFO] Executing: supabase $($pushArgs -join ' ') (Attempt $attempt)..." -ForegroundColor Cyan
        $rawLines = & supabase @pushArgs 2>&1
        $outputLines = $rawLines | ForEach-Object {
            if ($_ -is [System.Management.Automation.ErrorRecord]) {
                $_.Exception.Message
            } else {
                "$_"
            }
        }
        $outputLines | ForEach-Object { Write-Host $_ }
        $output = $outputLines -join "`n"

        if ($LASTEXITCODE -eq 0) {
            return $true
        }

        # Check if the error is due to remote migration versions not found locally
        if ($output -match "Remote migration versions not found") {
            Write-Host "[WARN] Remote migration history mismatch detected!" -ForegroundColor Yellow

            $versionsToRevert = [System.Collections.Generic.List[string]]::new()

            # Pattern 1: Capture versions suggested by supabase CLI repair command
            $repairLines = $output -split "`r?`n" | Where-Object { $_ -match "supabase migration repair --status reverted" }
            foreach ($line in $repairLines) {
                if ($line -match "reverted\s+([0-9\s]+)") {
                    $foundVers = $matches[1].Trim().Split(" ", [System.StringSplitOptions]::RemoveEmptyEntries)
                    foreach ($fv in $foundVers) {
                        if ($fv -match "^\d{14}$" -and -not $versionsToRevert.Contains($fv)) {
                            $versionsToRevert.Add($fv)
                        }
                    }
                }
            }

            # Pattern 2: Fallback to finding any 14-digit timestamps (yyyyMMddHHmmss) in the error output
            if ($versionsToRevert.Count -eq 0) {
                $regexMatches = [regex]::Matches($output, "\b(20\d{12})\b")
                foreach ($m in $regexMatches) {
                    if (-not $versionsToRevert.Contains($m.Value)) {
                        $versionsToRevert.Add($m.Value)
                    }
                }
            }

            if ($versionsToRevert.Count -gt 0) {
                Write-Host "[FIX] Auto-repairing orphaned version(s) in remote database: $($versionsToRevert -join ', ')..." -ForegroundColor Magenta
                foreach ($ver in $versionsToRevert) {
                    Write-Host "   -> Marking reverted: supabase migration repair --status reverted $ver" -ForegroundColor DarkGray
                    & supabase migration repair --linked --status reverted $ver --yes
                    if ($LASTEXITCODE -ne 0) {
                        throw "supabase migration repair failed for version $ver with exit code $LASTEXITCODE"
                    }
                }
                Write-Host "[INFO] Re-attempting db push now that history is repaired..." -ForegroundColor Cyan
                continue
            }
        }

        # If it failed for another reason or repair wasn't applicable
        throw "Supabase db push failed.`n$output"
    }

    throw "Supabase db push failed after $maxRetries attempts."
}

$IsScriptFile = -not [string]::IsNullOrWhiteSpace($PSScriptRoot)

function Invoke-DeploySql {
    param (
        [string]$ProjectRef,
        [bool]$DryRun,
        [bool]$ForceReset,
        [bool]$IndividualFiles,
        [bool]$SkipLink,
        [string]$DbPassword,
        [string]$ScriptRootDir,
        [bool]$IsScriptFile
    )

try {
    $ScriptDir = $ScriptRootDir
    if ([string]::IsNullOrWhiteSpace($ScriptDir)) {
        $ScriptDir = "D:\flutter_projects\time_chart\package\deployed_scripte"
    }
    $PackageRoot = Split-Path -Parent $ScriptDir
    if (-not (Test-Path $PackageRoot)) {
        $PackageRoot = "D:\flutter_projects\time_chart\package"
    }

    $SqlSchemaRepo = Join-Path $PackageRoot "sql_schma_repo"
    $AppModulesDir = Join-Path $SqlSchemaRepo "App_Modules"
    $StudyBookDir = Join-Path $SqlSchemaRepo "StudyBook"
    $HelpersDir = Join-Path $PackageRoot "helpers_functions"
    $SubscriptionHelpersDir = Join-Path $HelpersDir "subscription_helpers_sql"
    $NotificationHelpersDir = Join-Path $HelpersDir "notification_helpers_sql"
    $SupabaseFolder = Join-Path $PackageRoot "supabase"
    $MigrationFolder = Join-Path $SupabaseFolder "migrations"

    Write-Host "`n=============================================================" -ForegroundColor Cyan
    Write-Host "[DEPLOY] SUPABASE SQL DEPLOYMENT (POWERSHELL)" -ForegroundColor Cyan
    Write-Host "=============================================================" -ForegroundColor Cyan

    if (!(Test-Path $SqlSchemaRepo) -or !(Test-Path $HelpersDir) -or !(Test-Path $SupabaseFolder)) {
        throw "Error: Required directory not found.`n  SqlSchemaRepo: $SqlSchemaRepo`n  HelpersDir: $HelpersDir`n  SupabaseFolder: $SupabaseFolder"
    }

    if (!(Get-Command supabase -ErrorAction SilentlyContinue)) {
        throw "Error: 'supabase' CLI not found. Please install it and ensure it is in your PATH."
    }

    Push-Location $PackageRoot

    # -- STEP 1: LINK PROJECT --
    $tempRefPath = Join-Path $SupabaseFolder ".temp\project-ref"
    $tempPoolerPath = Join-Path $SupabaseFolder ".temp\pooler-url"
    $alreadyLinked = $false
    if ((Test-Path $tempRefPath) -and (Test-Path $tempPoolerPath)) {
        $existingRef = (Get-Content $tempRefPath -ErrorAction SilentlyContinue | Out-String).Trim()
        if ($existingRef -eq $ProjectRef) {
            $alreadyLinked = $true
        }
    }

    if ($SkipLink) {
        Write-Host "`n[INFO] Skipping project link as requested (-SkipLink)..." -ForegroundColor Yellow
    } elseif ($alreadyLinked -and [string]::IsNullOrWhiteSpace($DbPassword)) {
        Write-Host "`n[OK] Project already linked to $ProjectRef ($SupabaseFolder\.temp)." -ForegroundColor Green
    } else {
        Write-Host "`n[INFO] Linking project $ProjectRef..." -ForegroundColor Yellow
        $linkArgs = @("link", "--project-ref", $ProjectRef)
        $effectiveDbPassword = if (-not [string]::IsNullOrWhiteSpace($DbPassword)) { $DbPassword } else { $env:SUPABASE_DB_PASSWORD }
        if (-not [string]::IsNullOrWhiteSpace($effectiveDbPassword)) {
            $linkArgs += @("--password", $effectiveDbPassword)
        }
        & supabase @linkArgs
        if ($LASTEXITCODE -ne 0) { throw "Supabase link failed." }
    }

    # -- STEP 2: BUILD ORDERED MODULE LIST --
    $Modules = [ordered]@{
        "module_global_shared"        = @(
            "$SqlSchemaRepo\Data\global_shared_functions.sql"
        )
        "module_core"                 = @(
            "$SqlSchemaRepo\Core\user_profiles.sql",
            "$SqlSchemaRepo\Core\payment_transactions.sql",
            "$SqlSchemaRepo\Core\gamified_rewards.sql",
            "$SqlSchemaRepo\Core\user_settings.sql"
        )
        "module_feedback_categories"  = @(
            "$SqlSchemaRepo\feedback_categories\categories.sql",
            "$SqlSchemaRepo\feedback_categories\global_categories_data.sql",
            "$SqlSchemaRepo\feedback_categories\app_feedback.sql"
        )
        "module_studybook"            = @(
            "$SqlSchemaRepo\StudyBook\study_subjects.sql",
            "$SqlSchemaRepo\StudyBook\study_notes.sql"
        )
        "module_posts"                = @(
            "$SqlSchemaRepo\Posts\follows.sql",
            "$SqlSchemaRepo\Posts\posts.sql",
            "$SqlSchemaRepo\Posts\comments.sql",
            "$SqlSchemaRepo\Posts\post_views.sql",
            "$SqlSchemaRepo\Posts\reactions.sql",
            "$SqlSchemaRepo\Posts\saves.sql",
            "$SqlSchemaRepo\Posts\post_reposts.sql"
        )
        "module_chats"                = @(
            "$SqlSchemaRepo\Chats\chat_shared_functions.sql",
            "$SqlSchemaRepo\Chats\chats.sql",
            "$SqlSchemaRepo\Chats\chat_members.sql",
            "$SqlSchemaRepo\Chats\chat_invites.sql",
            "$SqlSchemaRepo\Chats\chat_messages.sql",
            "$SqlSchemaRepo\Chats\chat_message_attachments.sql",
            "$SqlSchemaRepo\Chats\call_sessions.sql",
            "$SqlSchemaRepo\Chats\community_reports.sql"
        )
        "module_task_goal"            = @(
            "$SqlSchemaRepo\Task_Goal\bucket_models.sql",
            "$SqlSchemaRepo\Task_Goal\day_tasks.sql",
            "$SqlSchemaRepo\Task_Goal\diary_entries.sql",
            "$SqlSchemaRepo\Task_Goal\long_goals.sql",
            "$SqlSchemaRepo\Task_Goal\weekly_tasks.sql"
        )
        "module_analytics"            = @(
            "$SqlSchemaRepo\Analytics\mentorship_connections.sql",
            "$SqlSchemaRepo\Analytics\performance_analytics.sql",
            "$SqlSchemaRepo\Analytics\battle_challenges.sql",
            "$SqlSchemaRepo\Analytics\USER_DELETION-CLEANUP.sql"
        )
        "module_shared_functions"     = @(
            "$SqlSchemaRepo\Task_Goal\SHARED_FUNCTIONS.sql"
        )
        "module_notification"         = @(
            "$SqlSchemaRepo\Notification\fcm_tokens.sql",
            "$SqlSchemaRepo\Notification\notification_queue.sql",
            "$SqlSchemaRepo\Notification\notifications.sql"
        )
        "module_storage"              = @(
            "$SqlSchemaRepo\storage_buckets\storage_buckets_policies.sql",
            "$SqlSchemaRepo\Data\selective_storage_cleanup.sql"
        )
        "module_subscription_helpers" = @(
            "$SubscriptionHelpersDir\system\subscription_anti_tamper_guard.sql",
            "$SubscriptionHelpersDir\system\subscription_tier_resolver.sql",
            "$SubscriptionHelpersDir\system\subscription_squad_management.sql",
            "$SubscriptionHelpersDir\personal\day_task_billing.sql",
            "$SubscriptionHelpersDir\personal\weekly_task_billing.sql",
            "$SubscriptionHelpersDir\personal\long_goal_billing.sql",
            "$SubscriptionHelpersDir\personal\bucket_billing.sql",
            "$SubscriptionHelpersDir\personal\diary_billing.sql",
            "$SubscriptionHelpersDir\analytics\competition_billing.sql",
            "$SubscriptionHelpersDir\analytics\mentorship_billing.sql",
            "$SubscriptionHelpersDir\social_chats\chat_billing.sql",
            "$SubscriptionHelpersDir\social_chats\post_billing.sql",
            "$SubscriptionHelpersDir\personal\study_notes_billing.sql"
        )
        "module_notification_helpers" = @(
            "$NotificationHelpersDir\personal\day_task_notifications.sql",
            "$NotificationHelpersDir\personal\weekly_task_notifications.sql",
            "$NotificationHelpersDir\personal\long_goal_notifications.sql",
            "$NotificationHelpersDir\personal\bucket_notifications.sql",
            "$NotificationHelpersDir\personal\diary_notifications.sql",
            "$NotificationHelpersDir\analytics\competition_notifications.sql",
            "$NotificationHelpersDir\analytics\dashboard_notifications.sql",
            "$NotificationHelpersDir\analytics\leaderboard_notifications.sql",
            "$NotificationHelpersDir\analytics\mentorship_notifications.sql",
            "$NotificationHelpersDir\social_chats\chat_notifications.sql",
            "$NotificationHelpersDir\social_chats\social_notifications.sql",
            "$NotificationHelpersDir\social_chats\story_notifications.sql",
            "$NotificationHelpersDir\system\system_notifications.sql",
            "$NotificationHelpersDir\system\subscription_notifications.sql",
            "$NotificationHelpersDir\system\notification_orchestrator.sql",
            "$NotificationHelpersDir\system\notification_cron_jobs.sql"
        )
        "module_powersync"            = @(
            "$SqlSchemaRepo\Powersync\powersync_publication.sql"
        )
        "module_data"                 = @(
            "$SqlSchemaRepo\Data\clear_user_data.sql",
            "$SqlSchemaRepo\Data\delete_own_account.sql",
            "$SqlSchemaRepo\Data\auto_confirm_users.sql",
            "$SqlSchemaRepo\Data\public_web_grants.sql"
        )
    }

    # Auto-detect any extra SQL files in App_Modules/ not already listed
    if (Test-Path $AppModulesDir) {
        $KnownAppModuleFiles = @("categories.sql", "global_categories_data.sql", "app_feedback.sql")
        $ExtraAppModuleFiles = Get-ChildItem -Path "$AppModulesDir\*.sql" -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -notin $KnownAppModuleFiles
        }
        if ($ExtraAppModuleFiles -and -not $Modules.Contains("module_app_modules")) {
            $Modules["module_app_modules"] = @()
        }
        foreach ($extra in $ExtraAppModuleFiles) {
            $Modules["module_app_modules"] += $extra.FullName
        }
    }

    # Auto-detect any extra SQL files in StudyBook/ not already listed
    if (Test-Path $StudyBookDir) {
        $KnownStudyBookFiles = @("study_subjects.sql", "study_notes.sql", "study_flashcards.sql", "study_exams.sql")
        $ExtraStudyBookFiles = Get-ChildItem -Path "$StudyBookDir\*.sql" -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -notin $KnownStudyBookFiles
        }
        foreach ($extra in $ExtraStudyBookFiles) {
            $Modules["module_studybook"] += $extra.FullName
        }
    }

    if (!(Test-Path $MigrationFolder)) {
        New-Item -ItemType Directory -Force -Path $MigrationFolder | Out-Null
    }

    $utf8NoBom = New-Object System.Text.UTF8Encoding $false

    # -- STEP 3: STAGE SQL FILES --
    Write-Host "`n[INFO] Staging SQL files for deployment..." -ForegroundColor Cyan

    if ($ForceReset) {
        if ($DryRun) {
            $totalFiles = 0
            foreach ($Module in $Modules.GetEnumerator()) {
                foreach ($File in $Module.Value) {
                    if (Test-Path $File) { $totalFiles++ }
                }
            }
            Write-Host "`n[DRY-RUN] -ForceReset simulated: $totalFiles SQL file(s) verified across $($Modules.Count) modules. No existing migrations removed and no remote database reset executed." -ForegroundColor Green
        } else {
            # FORCE RESET MODE: Staging individual ordered files for clean rebuild
            Remove-Item -Path "$MigrationFolder\*.sql" -Force -ErrorAction SilentlyContinue

            $Counter = 1
            $BaseTime = Get-Date

            foreach ($Module in $Modules.GetEnumerator()) {
                $ModuleName = $Module.Name
                $FileList = $Module.Value
                Write-Host " [DIR] Staging $ModuleName..." -ForegroundColor Magenta

                foreach ($File in $FileList) {
                    if (Test-Path $File) {
                        $FileTimestamp = $BaseTime.AddSeconds($Counter).ToString("yyyyMMddHHmmss")
                        $DestFile = "$MigrationFolder\${FileTimestamp}_$(Split-Path $File -Leaf)"
                        $content = [System.IO.File]::ReadAllText($File)
                        [System.IO.File]::WriteAllText($DestFile, $content, $utf8NoBom)
                        $Counter++
                    } else {
                        Write-Host "   [WARN] File not found: $File" -ForegroundColor Yellow
                    }
                }
            }
            Write-Host "[SUCCESS] All files staged for reset!" -ForegroundColor Green

            Write-Host "`n[WARNING] FORCE RESET requested: Resetting remote database (DATA WILL BE LOST)..." -ForegroundColor Red
            & supabase db reset --linked --yes
            if ($LASTEXITCODE -ne 0) { throw "Supabase db reset failed." }
            Write-Host "[SUCCESS] Remote database reset and all schemas applied successfully!" -ForegroundColor Green
        }
    }
    elseif ($IndividualFiles) {
        # INDIVIDUAL FILES MODE: Stages each file individually with self-healing push
        Remove-Item -Path "$MigrationFolder\*.sql" -Force -ErrorAction SilentlyContinue

        $Counter = 1
        $BaseTime = Get-Date

        foreach ($Module in $Modules.GetEnumerator()) {
            $ModuleName = $Module.Name
            $FileList = $Module.Value
            Write-Host " [DIR] Staging $ModuleName..." -ForegroundColor Magenta

            foreach ($File in $FileList) {
                if (Test-Path $File) {
                    $FileTimestamp = $BaseTime.AddSeconds($Counter).ToString("yyyyMMddHHmmss")
                    $DestFile = "$MigrationFolder\${FileTimestamp}_$(Split-Path $File -Leaf)"
                    $content = [System.IO.File]::ReadAllText($File)
                    [System.IO.File]::WriteAllText($DestFile, $content, $utf8NoBom)
                    $Counter++
                } else {
                    Write-Host "   [WARN] File not found: $File" -ForegroundColor Yellow
                }
            }
        }
        Write-Host "[SUCCESS] All individual files staged successfully!" -ForegroundColor Green

        $null = Invoke-SupabaseDbPush -DryRun:$DryRun -IncludeAll
        Write-Host "`n[SUCCESS] Deployment complete! Migrations preserved in migrations folder." -ForegroundColor Green
    }
    else {
        # CONSOLIDATED MASTER SYNC (DEFAULT - SAFE, ATOMIC & FAST):
        # Combines all ordered idempotent modules into a single release migration.
        # Preserves previous migration history so Supabase CLI never complains about missing versions.

        $timestamp = (Get-Date).ToString("yyyyMMddHHmmss")
        $migrationFile = "$MigrationFolder\${timestamp}_full_schema_sync.sql"

        $masterContent = [System.Text.StringBuilder]::new()
        $null = $masterContent.AppendLine("-- ============================================================")
        $null = $masterContent.AppendLine("-- SUPABASE COMPLETE SCHEMA SYNC")
        $null = $masterContent.AppendLine("-- Generated at: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
        $null = $masterContent.AppendLine("-- Safe In-Place Deployment (Zero Data Loss)")
        $null = $masterContent.AppendLine("-- ============================================================`n")
        $null = $masterContent.AppendLine("CREATE SCHEMA IF NOT EXISTS internal;")
        $null = $masterContent.AppendLine("CREATE EXTENSION IF NOT EXISTS pg_cron;`n")

        $stagedCount = 0

        foreach ($Module in $Modules.GetEnumerator()) {
            $ModuleName = $Module.Name
            $FileList = $Module.Value
            Write-Host " [MOD] Compiling $ModuleName..." -ForegroundColor Magenta

            foreach ($File in $FileList) {
                if (Test-Path $File) {
                    $leafName = Split-Path $File -Leaf
                    Write-Host "   + Staged: $leafName" -ForegroundColor DarkGray
                    $null = $masterContent.AppendLine("`n-- ------------------------------------------------------------")
                    $null = $masterContent.AppendLine("-- MODULE: $ModuleName | FILE: $leafName")
                    $null = $masterContent.AppendLine("-- ------------------------------------------------------------")
                    $fileContent = [System.IO.File]::ReadAllText($File, $utf8NoBom)
                    # Safety gate: never allow destructive table/column/truncate DDL during safe in-place sync
                    $uncommentedSql = [regex]::Replace($fileContent, '(?m)--.*$', '')
                    $uncommentedSql = [regex]::Replace($uncommentedSql, '(?s)/\*.*?\*/', '')
                    if ($uncommentedSql -match '(?i)\b(DROP\s+TABLE|TRUNCATE\s+(?:TABLE\s+)?|ALTER\s+TABLE\s+[^;]*\bDROP\s+COLUMN)\b') {
                        throw "Zero-Data-Loss Safety Guard: Refusing safe in-place sync because '$File' contains forbidden destructive DDL ('$($Matches[0].Trim())'). Remove destructive DDL or use -ForceReset intentionally."
                    }
                    $null = $masterContent.AppendLine($fileContent)
                    $null = $masterContent.AppendLine("")
                    $stagedCount++
                } else {
                    Write-Host "   [WARN] File not found: $File" -ForegroundColor Yellow
                }
            }
        }

        # Write consolidated migration without BOM
        [System.IO.File]::WriteAllText($migrationFile, $masterContent.ToString(), $utf8NoBom)
        Write-Host "`n[SUCCESS] Successfully compiled $stagedCount files into: $(Split-Path $migrationFile -Leaf)" -ForegroundColor Green

        # Deploy using self-healing db push
        try {
            $null = Invoke-SupabaseDbPush -DryRun:$DryRun -IncludeAll
            if ($DryRun -and (Test-Path $migrationFile)) {
                Remove-Item -Path $migrationFile -Force -ErrorAction SilentlyContinue
            }
        }
        catch {
            if (Test-Path $migrationFile) {
                Remove-Item -Path $migrationFile -Force -ErrorAction SilentlyContinue
            }
            throw
        }
        Write-Host "`n[SUCCESS] Safe in-place migration complete! (Zero Data Loss)" -ForegroundColor Green
    }
}
catch {
    Write-Host "`n[FATAL] ERROR: $($_.Exception.Message)" -ForegroundColor Red
    if ($IsScriptFile) { exit 1 }
}
finally {
    Pop-Location -ErrorAction SilentlyContinue
}
}

Invoke-DeploySql -ProjectRef $ProjectRef -DryRun ([bool]$DryRun) -ForceReset ([bool]$ForceReset) -IndividualFiles ([bool]$IndividualFiles) -SkipLink ([bool]$SkipLink) -DbPassword $DbPassword -ScriptRootDir $PSScriptRoot -IsScriptFile $IsScriptFile
