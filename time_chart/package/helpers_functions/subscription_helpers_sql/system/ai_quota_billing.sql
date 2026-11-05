-- ============================================================
-- 📁 FILE: subscription_helpers_sql/system/ai_quota_billing.sql
-- MODULE: AI Assistant Token Quota Billing Guard (Decommissioned)
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Drop legacy functions if they existed
DROP FUNCTION IF EXISTS internal.fn_guard_ai_token_quota_billing();

DO $$
BEGIN
    RAISE NOTICE '🛡️ AI Quota Billing: Decommissioned (Nova AI is unlimited on-device with no token limits)';
END $$;
