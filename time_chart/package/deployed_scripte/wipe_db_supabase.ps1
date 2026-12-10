# =============================================================
# SUPABASE DATABASE WIPE (DIRECT SQL - NO MIGRATIONS FOLDER)
# =============================================================
# Runs wipe SQL directly against the linked database.
# Does NOT touch, rename, or read your migrations folder.
# Does NOT deploy or reapply any schema.
#
# RUN WITH: .\wipe_db_supabase.ps1
# DO NOT paste this into an interactive PowerShell session.

param (
    [string]$ProjectRef = "sydhhdgisrqtelvivjbz",
    [string]$DbPassword,
    [string]$ServiceRoleKey
)

Set-StrictMode -Off
# Never turn native CLI stderr warnings (e.g. Docker config warnings) into terminating exceptions
$ErrorActionPreference = "Continue"

function Invoke-SupabaseJson {
    param (
        [string[]]$CliArgs
    )
    $stdoutFile = [System.IO.Path]::GetTempFileName()
    $stderrFile = [System.IO.Path]::GetTempFileName()
    try {
        & supabase @CliArgs 1> $stdoutFile 2> $stderrFile
        $code = $LASTEXITCODE
        $stdout = if (Test-Path $stdoutFile) { [System.IO.File]::ReadAllText($stdoutFile) } else { "" }
        $stderr = if (Test-Path $stderrFile) { [System.IO.File]::ReadAllText($stderrFile) } else { "" }
        return [PSCustomObject]@{
            ExitCode = $code
            Stdout   = $stdout
            Stderr   = $stderr
        }
    }
    finally {
        Remove-Item -Path $stdoutFile, $stderrFile -Force -ErrorAction SilentlyContinue
    }
}

$IsScriptFile = -not [string]::IsNullOrWhiteSpace($PSScriptRoot)

function Invoke-WipeSupabase {
    param (
        [string]$ProjectRef,
        [string]$DbPassword,
        [string]$ServiceRoleKey,
        [bool]$IsScriptFile
    )

$TempDir = $null

try {
    $PROJECT_REF = $ProjectRef
    $ScriptDir = $PSScriptRoot
    if ([string]::IsNullOrWhiteSpace($ScriptDir)) {
        $ScriptDir = "D:\flutter_projects\time_chart\package\deployed_scripte"
    }
    $PackageRoot = Split-Path -Parent $ScriptDir
    $ProjectRoot = Split-Path -Parent $PackageRoot

    Write-Host "`n[WARNING] THIS WILL DESTROY ALL DATA AND SCHEMAS IN YOUR SUPABASE PROJECT!" -ForegroundColor Red
    Write-Host "This includes ALL users in Auth, ALL files in Storage, the 'internal' schema," -ForegroundColor Yellow
    Write-Host "all pg_cron jobs, all publications, and all tables in 'public'." -ForegroundColor Yellow
    Write-Host "This script does NOT deploy or rebuild anything afterward." -ForegroundColor Cyan

    $confirm = (Read-Host "Type YES to permanently wipe Supabase project $PROJECT_REF").Trim()
    if ($confirm -ine 'YES') {
        Write-Host "`n[ABORTED] Wipe aborted by user." -ForegroundColor Green
        return
    }

    if (!(Get-Command supabase -ErrorAction SilentlyContinue)) {
        throw "Error: 'supabase' CLI not found. Please install it first."
    }

    # Optional: Empty & delete Storage buckets cleanly via Storage API if Service Role key is available
    if ([string]::IsNullOrWhiteSpace($ServiceRoleKey)) {
        $ServiceRoleKey = $env:SUPABASE_SERVICE_ROLE_KEY
    }
    if ([string]::IsNullOrWhiteSpace($ServiceRoleKey)) {
        $envFile = Join-Path $ProjectRoot ".env"
        if (Test-Path $envFile) {
            $dq = '"'
            Get-Content $envFile | ForEach-Object {
                $line = $_.Trim()
                if ($line -match '^SUPABASE_SERVICE_ROLE_KEY\s*=\s*(.+)$') {
                    $ServiceRoleKey = $Matches[1].Trim().Trim($dq).Trim("'")
                }
            }
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($ServiceRoleKey)) {
        Write-Host "`n[CLEAN] Wiping Storage buckets via Supabase Storage API..." -ForegroundColor Yellow
        try {
            $baseUri = "https://${PROJECT_REF}.supabase.co/storage/v1"
            $headers = @{
                "Authorization" = "Bearer $ServiceRoleKey"
                "apikey"        = $ServiceRoleKey
            }
            $buckets = Invoke-RestMethod -Uri "$baseUri/bucket" -Method Get -Headers $headers -ErrorAction Stop
            foreach ($b in @($buckets)) {
                if ($null -ne $b -and -not [string]::IsNullOrWhiteSpace($b.id)) {
                    Write-Host "   Emptying bucket: $($b.id)..." -ForegroundColor DarkGray
                    try {
                        Invoke-RestMethod -Uri "$baseUri/bucket/$($b.id)/empty" -Method Post -Headers $headers -ErrorAction Stop | Out-Null
                        Invoke-RestMethod -Uri "$baseUri/bucket/$($b.id)" -Method Delete -Headers $headers -ErrorAction Stop | Out-Null
                    }
                    catch {
                        Write-Host "   [WARN] Could not remove bucket '$($b.id)' via Storage API: $($_.Exception.Message)" -ForegroundColor Yellow
                    }
                }
            }
        }
        catch {
            Write-Host "   [WARN] Storage API cleanup skipped: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    Write-Host "`n[PREP] Preparing isolated temp Supabase workspace for database wipe..." -ForegroundColor Red

    $WipeSql = @'
-- ============================================================
-- FULL WIPE - hosted-safe execution via isolated migration
-- ============================================================

-- 1. Drop auth triggers first so deleting auth.users never triggers stale public/internal hooks
DO $$
DECLARE
    v_trig RECORD;
BEGIN
    FOR v_trig IN
        SELECT tgname
        FROM pg_trigger t
        JOIN pg_class c ON c.oid = t.tgrelid
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'auth'
          AND c.relname = 'users'
          AND NOT t.tgisinternal
    LOOP
        BEGIN
            EXECUTE format('DROP TRIGGER IF EXISTS %I ON auth.users', v_trig.tgname);
        EXCEPTION WHEN OTHERS THEN
            RAISE WARNING 'Notice dropping auth trigger %: %', v_trig.tgname, SQLERRM;
        END;
    END LOOP;
END $$;

-- 2. Remove all pg_cron scheduled jobs (by jobid so unnamed jobs are cleared too)
DO $$
DECLARE
    v_job RECORD;
BEGIN
    IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
        FOR v_job IN SELECT jobid FROM cron.job LOOP
            BEGIN
                PERFORM cron.unschedule(v_job.jobid);
            EXCEPTION WHEN OTHERS THEN
                RAISE WARNING 'Notice unscheduling cron job %: %', v_job.jobid, SQLERRM;
            END;
        END LOOP;
    END IF;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'Notice clearing pg_cron jobs: %', SQLERRM;
END $$;

-- 3. Drop custom publications (public tables in supabase_realtime are cleared when public is dropped)
DROP PUBLICATION IF EXISTS powersync;
DO $$
BEGIN
    DROP PUBLICATION IF EXISTS supabase_realtime;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'Notice dropping supabase_realtime publication: %', SQLERRM;
END $$;

-- 4. Drop custom "internal" schema and reset "public" schema with standard Supabase grants
DROP SCHEMA IF EXISTS internal CASCADE;

DROP SCHEMA IF EXISTS public CASCADE;
CREATE SCHEMA public;
GRANT USAGE ON SCHEMA public TO postgres, anon, authenticated, service_role;
GRANT ALL ON SCHEMA public TO postgres, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO postgres, anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO postgres, anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO postgres, anon, authenticated, service_role;

-- 5. Attempt Storage table cleanup if permitted (hosted Supabase restricts storage table ownership)
DO $$
BEGIN
    PERFORM set_config('storage.allow_delete_query', 'true', true);
    DELETE FROM storage.objects;
    DELETE FROM storage.buckets;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'Notice clearing storage metadata in SQL (hosted storage requires API/Dashboard): %', SQLERRM;
END $$;

-- 6. Wipe auth users and dependent auth session/identity rows
DO $$
BEGIN
    IF to_regclass('auth.sessions') IS NOT NULL THEN DELETE FROM auth.sessions; END IF;
    IF to_regclass('auth.refresh_tokens') IS NOT NULL THEN DELETE FROM auth.refresh_tokens; END IF;
    IF to_regclass('auth.identities') IS NOT NULL THEN DELETE FROM auth.identities; END IF;
    IF to_regclass('auth.mfa_factors') IS NOT NULL THEN DELETE FROM auth.mfa_factors; END IF;
    IF to_regclass('auth.flow_state') IS NOT NULL THEN DELETE FROM auth.flow_state; END IF;
    DELETE FROM auth.users;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'Notice wiping auth.users: %', SQLERRM;
END $$;

-- 7. Clear migration history table if permitted
DO $$
BEGIN
    DELETE FROM supabase_migrations.schema_migrations;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'Notice clearing schema_migrations: %', SQLERRM;
END $$;
'@

    $TempDir = Join-Path $env:TEMP "supabase_wipe_$([guid]::NewGuid())"
    New-Item -ItemType Directory -Force -Path $TempDir | Out-Null

    Push-Location $TempDir

    # Initialize valid supabase/config.toml inside temp workspace
    & supabase init --yes | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "supabase init failed in temp workspace with exit code $LASTEXITCODE"
    }

    $TempMigrations = Join-Path $TempDir "supabase\migrations"
    New-Item -ItemType Directory -Force -Path $TempMigrations | Out-Null

    $timestamp = Get-Date -Format "yyyyMMddHHmmss"
    $TempWipeFile = Join-Path $TempMigrations "${timestamp}_wipe.sql"
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($TempWipeFile, $WipeSql, $utf8NoBom)

    Write-Host "`n[LINK] Linking project $PROJECT_REF in isolated temp workspace..." -ForegroundColor Cyan
    $linkArgs = @("link", "--project-ref", $PROJECT_REF)
    $effectiveDbPassword = if (-not [string]::IsNullOrWhiteSpace($DbPassword)) { $DbPassword } else { $env:SUPABASE_DB_PASSWORD }
    if (-not [string]::IsNullOrWhiteSpace($effectiveDbPassword)) {
        $linkArgs += @("--password", $effectiveDbPassword)
    }
    & supabase @linkArgs
    if ($LASTEXITCODE -ne 0) { throw "supabase link failed with exit code $LASTEXITCODE" }

    Write-Host "`n[WIPE] Executing remote database reset & wipe..." -ForegroundColor Red
    & supabase db reset --linked --yes
    if ($LASTEXITCODE -ne 0) { throw "supabase db reset --linked failed with exit code $LASTEXITCODE" }

    # Remove the temporary wipe migration entry from remote schema_migrations so deploys start clean
    Write-Host "`n[CLEAN] Clearing temporary wipe entry ($timestamp) from remote migration history..." -ForegroundColor DarkGray
    & supabase migration repair --status reverted $timestamp --yes | Out-Null

    Write-Host "`n[WIPE] Wiping Edge Functions..." -ForegroundColor Red
    $fnListResult = Invoke-SupabaseJson -CliArgs @("functions", "list", "--project-ref", $PROJECT_REF, "-o", "json")
    if ($fnListResult.ExitCode -ne 0) {
        throw "supabase functions list failed with exit code $($fnListResult.ExitCode): $($fnListResult.Stderr)"
    }

    $failedDeletes = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($fnListResult.Stdout)) {
        $trimmedJson = $fnListResult.Stdout.Trim()
        if ($trimmedJson -ne "null" -and $trimmedJson -ne "[]") {
            $parsed = ConvertFrom-Json -InputObject $trimmedJson
            $funcs = [System.Collections.Generic.List[object]]::new()
            if ($parsed -is [System.Collections.IEnumerable] -and -not ($parsed -is [string]) -and -not ($parsed -is [System.Management.Automation.PSCustomObject])) {
                foreach ($item in $parsed) {
                    if ($null -ne $item) { $funcs.Add($item) }
                }
            }
            elseif ($null -ne $parsed) {
                $funcs.Add($parsed)
            }

            foreach ($func in $funcs) {
                $slug = "$($func.slug)".Trim()
                if (-not [string]::IsNullOrWhiteSpace($slug)) {
                    Write-Host "   Deleting function: $slug..." -ForegroundColor Yellow
                    & supabase functions delete $slug --project-ref $PROJECT_REF --yes
                    if ($LASTEXITCODE -ne 0) {
                        Write-Host "   [WARN] Failed to delete function: $slug" -ForegroundColor Red
                        $failedDeletes.Add($slug)
                    }
                }
            }
        }
        else {
            Write-Host "   No deployed Edge Functions found." -ForegroundColor DarkGray
        }
    }

    if ($failedDeletes.Count -gt 0) {
        throw "Failed to delete Edge Function(s): $($failedDeletes -join ', ')"
    }

    Write-Host "`n[SUCCESS] Database and Edge Functions successfully wiped! Nothing was deployed or reapplied." -ForegroundColor Green
}
catch {
    Write-Host "`n[FATAL] ERROR: $($_.Exception.Message)" -ForegroundColor Red
    if ($IsScriptFile) { exit 1 }
}
finally {
    Pop-Location -ErrorAction SilentlyContinue
    if (-not [string]::IsNullOrWhiteSpace($TempDir) -and (Test-Path $TempDir)) {
        Remove-Item -Path $TempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
}

Invoke-WipeSupabase -ProjectRef $ProjectRef -DbPassword $DbPassword -ServiceRoleKey $ServiceRoleKey -IsScriptFile $IsScriptFile
