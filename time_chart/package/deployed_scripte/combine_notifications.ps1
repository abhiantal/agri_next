# PowerShell script to combine all notification SQL modules into a single deployment file
$ErrorActionPreference = "Stop"

$ScriptDir = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($ScriptDir)) {
    $ScriptDir = "D:\flutter_projects\time_chart\package\deployed_scripte"
}
$PackageRoot = Split-Path -Parent $ScriptDir
if (-not (Test-Path $PackageRoot)) {
    $PackageRoot = "D:\flutter_projects\time_chart\package"
}

$sourceDir = Join-Path $PackageRoot "helpers_functions\notification_helpers_sql"
$outputDir = Join-Path $PackageRoot "supabase\.temp"
$outputFile = Join-Path $outputDir "all_notifications_supabase_complete.sql"

if (-not (Test-Path $outputDir)) {
    New-Item -ItemType Directory -Force -Path $outputDir | Out-Null
}

$filesInOrder = @(
    "personal\day_task_notifications.sql",
    "personal\weekly_task_notifications.sql",
    "personal\long_goal_notifications.sql",
    "personal\bucket_notifications.sql",
    "personal\diary_notifications.sql",
    "analytics\competition_notifications.sql",
    "analytics\dashboard_notifications.sql",
    "analytics\leaderboard_notifications.sql",
    "analytics\mentorship_notifications.sql",
    "social_chats\chat_notifications.sql",
    "social_chats\social_notifications.sql",
    "social_chats\story_notifications.sql",
    "system\system_notifications.sql",
    "system\subscription_notifications.sql",
    "system\notification_orchestrator.sql",
    "system\notification_cron_jobs.sql"
)

$header = @"
-- ==============================================================================
-- SUPABASE MASTER NOTIFICATION DEPLOYMENT SCRIPT
-- FILE: all_notifications_supabase_complete.sql
-- COMBINED AT: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
-- ==============================================================================

CREATE SCHEMA IF NOT EXISTS internal;
CREATE EXTENSION IF NOT EXISTS pg_cron;

"@

$allContent = [System.Collections.Generic.List[string]]::new()
$allContent.Add($header)

foreach ($relPath in $filesInOrder) {
    $fullPath = Join-Path $sourceDir $relPath
    if (Test-Path $fullPath) {
        $fileContent = Get-Content $fullPath -Raw -Encoding UTF8
        $allContent.Add($fileContent)
    } else {
        Write-Warning "File not found: $fullPath"
    }
}

$combinedText = $allContent -join "`n`n"
$utf8NoBom = New-Object System.Text.UTF8Encoding $false
[System.IO.File]::WriteAllText($outputFile, $combinedText, $utf8NoBom)

$migrationDir = Join-Path $PackageRoot "supabase\migrations"
if (-not (Test-Path $migrationDir)) {
    New-Item -ItemType Directory -Force -Path $migrationDir | Out-Null
}
$migrationDest = Join-Path $migrationDir "20261014194500_update_notification_helpers_and_crons.sql"
[System.IO.File]::WriteAllText($migrationDest, $combinedText, $utf8NoBom)

Write-Host "[OK] Successfully combined all 16 notification files (including cron jobs) into:"
Write-Host "   $outputFile"
Write-Host "   File size: $((Get-Item $outputFile).Length) bytes"
