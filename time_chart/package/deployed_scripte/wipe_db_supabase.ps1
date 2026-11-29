# =============================================================
# 🚨 SUPABASE DATABASE WIPE (DIRECT SQL — NO MIGRATIONS FOLDER)
# =============================================================
# Runs wipe SQL directly against the linked database.
# Does NOT touch, rename, or read your migrations folder.
# Does NOT deploy or reapply any schema.
#
# RUN WITH: .\wipe_db_supabase.ps1
# DO NOT paste this into an interactive PowerShell session.

param (
    [string]$ProjectRef = "sydhhdgisrqtelvivjbz"
)

try {
    $PROJECT_REF = $ProjectRef

    Write-Host "`n🚨 WARNING: THIS WILL DESTROY ALL DATA AND SCHEMAS IN YOUR SUPABASE PROJECT! 🚨" -ForegroundColor Red
    Write-Host "This includes ALL users in Auth, ALL files in Storage, the 'internal' schema," -ForegroundColor Yellow
    Write-Host "all pg_cron jobs, all publications, and all tables in 'public'." -ForegroundColor Yellow
    Write-Host "This script does NOT deploy or rebuild anything afterward." -ForegroundColor Cyan

    $confirm = Read-Host "Type YES to permanently wipe Supabase project $PROJECT_REF"
    if ($confirm -cne 'YES') {
        Write-Host "`n❌ Wipe aborted by user." -ForegroundColor Green
        exit
    }

    if (!(Get-Command supabase -ErrorAction SilentlyContinue)) {
        throw "❌ Error: 'supabase' CLI not found. Please install it first."
    }

    Write-Host "`n🔗 Linking project $PROJECT_REF..." -ForegroundColor Cyan
    supabase link --project-ref $PROJECT_REF
    if ($LASTEXITCODE -ne 0) { throw "❌ supabase link failed with exit code $LASTEXITCODE" }

    Write-Host "`n🔥 Wiping database (direct SQL execution)..." -ForegroundColor Red

    $WipeSql = @'
-- ============================================================
-- FULL WIPE — direct execution, no migration files involved
-- ============================================================

-- Drop the entire public schema and recreate it empty
DROP SCHEMA IF EXISTS public CASCADE;
CREATE SCHEMA public;
GRANT ALL ON SCHEMA public TO postgres;
GRANT ALL ON SCHEMA public TO public;

-- Drop custom "internal" schema completely
DROP SCHEMA IF EXISTS internal CASCADE;

-- Clear migration history so the deploy script runs cleanly next time
DELETE FROM supabase_migrations.schema_migrations;

-- Remove all pg_cron scheduled jobs
DO $$
DECLARE
    v_job RECORD;
BEGIN
    IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
        FOR v_job IN SELECT jobname FROM cron.job LOOP
            PERFORM cron.unschedule(v_job.jobname);
        END LOOP;
    END IF;
END $$;

-- Drop publications
DROP PUBLICATION IF EXISTS powersync;
DROP PUBLICATION IF EXISTS supabase_realtime;

-- Wipe storage
TRUNCATE TABLE storage.objects CASCADE;
TRUNCATE TABLE storage.buckets CASCADE;

-- Wipe auth users
DELETE FROM auth.users;
'@

    # Create a temporary Supabase project structure to use db push
    $TempDir = Join-Path $env:TEMP "supabase_wipe_$([guid]::NewGuid())"
    $TempMigrations = Join-Path $TempDir "supabase\migrations"
    New-Item -ItemType Directory -Force -Path $TempMigrations | Out-Null
    
    $timestamp = Get-Date -Format "yyyyMMddHHmmss"
    $TempWipeFile = Join-Path $TempMigrations "${timestamp}_wipe.sql"
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($TempWipeFile, $WipeSql, $utf8NoBom)

    Push-Location $TempDir
    
    try {
        Write-Host "`n🔗 Linking project $PROJECT_REF in temp workspace..." -ForegroundColor Cyan
        supabase link --project-ref $PROJECT_REF
        if ($LASTEXITCODE -ne 0) { throw "❌ supabase link failed with exit code $LASTEXITCODE" }
        
        # We need to run db reset to force the execution regardless of local/remote migration history mismatches
        supabase db reset --linked --yes
        $exitCode = $LASTEXITCODE
    }
    finally {
        Pop-Location -ErrorAction SilentlyContinue
    }

    Remove-Item -Path $TempDir -Recurse -Force -ErrorAction SilentlyContinue

    if ($exitCode -ne 0) { throw "❌ Wipe execution failed with exit code $exitCode" }

    Write-Host "`n🗑️ Wiping Edge Functions..." -ForegroundColor Red
    $funcsOutput = supabase functions list --project-ref $PROJECT_REF -o json | Out-String
    if ($funcsOutput -match '(?s)(\[.*\])') {
        $funcs = $matches[1] | ConvertFrom-Json
        if ($null -ne $funcs) {
            foreach ($func in $funcs) {
                Write-Host "   Deleting function: $($func.slug)..." -ForegroundColor Yellow
                # Delete function
                supabase functions delete $func.slug --project-ref $PROJECT_REF
            }
        }
    }

    Write-Host "`n🎉 Database and Edge Functions successfully wiped! Nothing was deployed or reapplied." -ForegroundColor Green
}
catch {
    Write-Host "`nFATAL ERROR: $($_.Exception.Message)" -ForegroundColor Red
}
