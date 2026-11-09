# =============================================================
# SUPABASE NATIVE SQL DEPLOYMENT (POWERSHELL)
# =============================================================

param (
    [string]$ProjectRef = "sydhhdgisrqtelvivjbz"
)

try {
    $ScriptDir = $PSScriptRoot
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
    $TempFolder = Join-Path $SupabaseFolder ".temp"

    Write-Host "[INFO] Starting SQL Deployment (Direct Individual Files)..." -ForegroundColor Cyan

    if (!(Test-Path $SqlSchemaRepo) -or !(Test-Path $HelpersDir) -or !(Test-Path $SupabaseFolder)) {
        throw "Error: Required directory not found.`n  SqlSchemaRepo: $SqlSchemaRepo`n  HelpersDir: $HelpersDir`n  SupabaseFolder: $SupabaseFolder"
    }

    Push-Location $PackageRoot

    # -- STEP 1: LINK PROJECT --
    Write-Host "[INFO] Linking project $ProjectRef..." -ForegroundColor Yellow
    supabase link --project-ref $ProjectRef

    # -- STEP 2: STAGE FILES INDIVIDUALLY --
    Write-Host "[INFO] Staging SQL files directly into Supabase..." -ForegroundColor Cyan

    if (!(Test-Path $MigrationFolder)) {
        New-Item -ItemType Directory -Force -Path $MigrationFolder | Out-Null
    }

    # Clear out any old history
    Remove-Item -Path "$MigrationFolder\*.sql" -Force -ErrorAction SilentlyContinue

    # Ordered dictionary of modules to ensure strict deployment order
    $Modules = [ordered]@{
        "module_core"                 = @(
            "$SqlSchemaRepo\Core\user_profiles.sql",
            "$SqlSchemaRepo\Core\payment_transactions.sql",
            "$SqlSchemaRepo\Core\gamified_rewards.sql",
            "$SqlSchemaRepo\Core\user_settings.sql"
        )
        "module_feedback_categories"          = @(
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
            "$SqlSchemaRepo\Posts\post_reposts.sql",
            "$SqlSchemaRepo\Posts\action_stories.sql"
        )
        "module_chats"                = @(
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
        "module_notification_ai"      = @(
            "$SqlSchemaRepo\Notification_AI\fcm_tokens.sql",
            "$SqlSchemaRepo\Notification_AI\notification_queue.sql",
            "$SqlSchemaRepo\Notification_AI\notifications.sql"
        )
        "module_storage"              = @(
            "$SqlSchemaRepo\storage_buckets\storage_buckets_policies.sql",
            "$SqlSchemaRepo\Data\selective_storage_cleanup.sql"
        )
        "module_subscription_helpers" = @(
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
            "$SubscriptionHelpersDir\personal\study_notes_billing.sql",
            "$SubscriptionHelpersDir\system\ai_quota_billing.sql"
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
            "$SqlSchemaRepo\Data\auto_confirm_users.sql"
        )   
    }

    # Auto-detect any extra SQL files in App_Modules/ not already listed
    if (Test-Path $AppModulesDir) {
        $KnownAppModuleFiles = @("categories.sql", "global_categories_data.sql", "app_feedback.sql")
        $ExtraAppModuleFiles = Get-ChildItem -Path "$AppModulesDir\*.sql" -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -notin $KnownAppModuleFiles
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

    $Counter = 1
    $BaseTime = Get-Date

    foreach ($Module in $Modules.GetEnumerator()) {
        $ModuleName = $Module.Name
        $FileList = $Module.Value

        Write-Host "[DIR] Preparing $ModuleName..." -ForegroundColor Magenta

        foreach ($File in $FileList) {
            if (Test-Path $File) {
                Write-Host "   + Staging: $(Split-Path $File -Leaf)" -ForegroundColor DarkGray
                $FileTimestamp = $BaseTime.AddSeconds($Counter).ToString("yyyyMMddHHmmss")
                $DestFile = "$MigrationFolder\${FileTimestamp}_$(Split-Path $File -Leaf)"
                
                # Read and stage directly as UTF-8 without BOM
                $fileContent = [System.IO.File]::ReadAllText($File)
                $utf8NoBom = New-Object System.Text.UTF8Encoding $false
                [System.IO.File]::WriteAllText($DestFile, $fileContent, $utf8NoBom)
                
                $Counter++
            }
            else {
                Write-Host "   [WARN] File not found: $File" -ForegroundColor Yellow
            }
        }
    }

    Write-Host "[SUCCESS] All SQL files staged successfully!" -ForegroundColor Green

    # -- STEP 3: DEPLOY SCHEMAS --
    Write-Host "[INFO] Deploying schema to Supabase (this may take a minute)..." -ForegroundColor Cyan
    
    "y" | supabase db reset --linked --yes
    if ($LASTEXITCODE -ne 0) { throw "Supabase db reset failed." }

    # -- STEP 4: ARCHIVE HISTORY TO .TEMP --
    Write-Host "[INFO] Archiving history to .temp folder..." -ForegroundColor Cyan
    if (!(Test-Path $TempFolder)) {
        New-Item -ItemType Directory -Force -Path $TempFolder | Out-Null
    } else {
        Remove-Item -Path "$TempFolder\*.sql" -Force -Recurse -ErrorAction SilentlyContinue
    }
    Move-Item -Path "$MigrationFolder\*.sql" -Destination $TempFolder -Force

    Pop-Location -ErrorAction SilentlyContinue
    Write-Host "[SUCCESS] SQL deployed successfully! History is safely hidden in .temp folder." -ForegroundColor Green

}
catch {
    Pop-Location -ErrorAction SilentlyContinue
    Write-Host "FATAL ERROR: $($_.Exception.Message)" -ForegroundColor Red
}
