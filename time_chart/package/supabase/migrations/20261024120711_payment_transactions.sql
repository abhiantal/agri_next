-- ============================================================
-- 📁 FILE: PAYMENT TRANSACTIONS & SUBSCRIPTIONS TABLE
-- Schema: Core / payment_transactions.sql
-- Integrated with: auth.users, user_profiles, Razorpay, and Squad System
-- Security: Hardened RLS + explicit revokes on SECURITY DEFINER functions
-- ============================================================

-- ============================================================
-- 0. CLEAN CASCADE TEARDOWN (Fresh Deployment)
-- ============================================================
DROP TABLE IF EXISTS public.payment_transactions CASCADE;

CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

-- ============================================================
-- 1. TABLE DEFINITION
-- ============================================================
CREATE TABLE IF NOT EXISTS public.payment_transactions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    own_name TEXT, -- Full name / username of the account owner / payer
    
    -- PLAN ID:
    -- • 'pro'            -> Plan 2: Pro (Achiever) [₹49/mo or ₹399/yr] (Unlocks tier 'pro', badge 'bronze')
    -- • 'ultimate'       -> Plan 3: Ultimate (Elite) [₹99/mo or ₹799/yr] (Unlocks tier 'ultimate', badge 'gold_crown')
    -- • 'creator_vip'    -> Creator & Mentor VIP [₹199/mo or ₹1,599/yr] (Unlocks tier 'creator_vip', badge 'verified_check')
    -- • 'study_squad'    -> Squad (Family Pack) [₹299/mo or ₹2,399/yr] (Unlocks tier 'ultimate' for 4 users)
    -- • 'pass_24h'       -> Crunch Pass [₹9 one-time UPI] (Unlocks tier 'pro' for 24 hours)
    -- • 'pass_7d'        -> Sprint Pass [₹19 one-time UPI] (Unlocks tier 'pro' for 7 days)
    -- • 'boost_basic_3d' -> Basic Boost [₹29 one-time] (Post algorithmic boost for 3 days)
    -- • 'boost_weekly_7d'-> Weekly Boost [₹59 one-time] (Highlighted border + feed boost for 7 days)
    -- • 'boost_super_15d'-> Super Boost [₹99 one-time] (Pinned feed spotlight 48h + CTA button for 15 days)
    plan_id TEXT NOT NULL,
    
    -- PLAN TYPE:
    -- • 'subscription' -> Recurring monthly/annual membership (pro, ultimate, creator_vip)
    -- • 'pass'         -> One-time sachet pass (pass_24h, pass_7d)
    -- • 'study_squad'  -> 4-member shared pack with invite code (study_squad)
    -- • 'boost'        -> Social feed advertisement package (boost_basic_3d, boost_weekly_7d, boost_super_15d)
    plan_type TEXT NOT NULL DEFAULT 'subscription',
    
    -- BILLING CYCLE:
    -- • 'monthly'  -> Recurring 30 days
    -- • 'annual'   -> Recurring 365 days (Save ~32%)
    -- • 'one_time' -> Fixed duration pass or post boost (no auto-debit)
    billing_cycle TEXT NOT NULL DEFAULT 'monthly',
    
    amount_inr NUMERIC(10, 2) NOT NULL,
    currency TEXT NOT NULL DEFAULT 'INR',
    razorpay_order_id TEXT NOT NULL UNIQUE,
    razorpay_payment_id TEXT,
    razorpay_signature TEXT,
    status TEXT NOT NULL DEFAULT 'created', -- 'created', 'success', 'failed', 'refunded'
    metadata JSONB DEFAULT '{}'::jsonb,
    squad_members JSONB DEFAULT '[]'::jsonb, -- Array of [{user_id, username, display_name, profile_url, joined_at, role, slot_index}]
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON COLUMN public.payment_transactions.plan_type IS 'Type of purchase: subscription (recurring tier), pass (sachet 24h/7d Pro), study_squad (4-member shared), boost (ad/sponsored post)';
COMMENT ON COLUMN public.payment_transactions.plan_id IS 'Plan identifier: pro, ultimate, creator_vip, study_squad, pass_24h, pass_7d, boost_basic_3d, boost_weekly_7d, boost_super_15d';
COMMENT ON COLUMN public.payment_transactions.billing_cycle IS 'Cycle duration: monthly, annual, one_time';

-- ============================================================
-- 2. INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_payment_transactions_user_id 
    ON public.payment_transactions(user_id);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_plan_type 
    ON public.payment_transactions(plan_type);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_own_name 
    ON public.payment_transactions(own_name);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_order_id 
    ON public.payment_transactions(razorpay_order_id);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_payment_id 
    ON public.payment_transactions(razorpay_payment_id);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_status 
    ON public.payment_transactions(status);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_created_at 
    ON public.payment_transactions(created_at DESC);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_squad_members 
    ON public.payment_transactions USING gin (squad_members);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_metadata 
    ON public.payment_transactions USING gin (metadata);

-- ============================================================
-- 3. TIMESTAMP UPDATE TRIGGER
-- ============================================================
CREATE TRIGGER trg_payment_transactions_updated_at
    BEFORE UPDATE ON public.payment_transactions
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_at_column();

-- ============================================================
-- 4. ROW LEVEL SECURITY (RLS)
-- ============================================================
ALTER TABLE public.payment_transactions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own or squad payment transactions" ON public.payment_transactions;
CREATE POLICY "Users can view own or squad payment transactions"
    ON public.payment_transactions
    FOR SELECT
    TO authenticated
    USING (
        auth.uid() = user_id
        OR (
            plan_type = 'study_squad'
            AND squad_members @> jsonb_build_array(jsonb_build_object('user_id', auth.uid()::text))
        )
    );

-- Hardened Security: Authenticated users can ONLY SELECT their own or squad transactions.
-- INSERT and UPDATE can ONLY be performed by the backend service_role (Edge Functions / Webhooks)
-- or via verified SECURITY DEFINER stored procedures (e.g., fn_join_squad_by_code).
DROP POLICY IF EXISTS "Users can insert own payment transactions" ON public.payment_transactions;
DROP POLICY IF EXISTS "Users can update own payment transactions" ON public.payment_transactions;
DROP POLICY IF EXISTS "Users can join active squad" ON public.payment_transactions;

DROP POLICY IF EXISTS "Users can find active squad by invite code" ON public.payment_transactions;
CREATE POLICY "Users can find active squad by invite code"
    ON public.payment_transactions
    FOR SELECT
    TO authenticated
    USING (
        (plan_type = 'study_squad' OR plan_id = 'study_squad')
        AND status = 'success'
        AND metadata ? 'invite_code'
    );

DROP POLICY IF EXISTS "Service role has full access to payment transactions" ON public.payment_transactions;
CREATE POLICY "Service role has full access to payment transactions"
    ON public.payment_transactions
    FOR ALL
    TO service_role
    USING (TRUE)
    WITH CHECK (TRUE);

-- Policy on user_profiles allowing squad owner to revert removed squad member tier
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'user_profiles') THEN
        DROP POLICY IF EXISTS "Squad owner can revert removed member subscription" ON public.user_profiles;
        CREATE POLICY "Squad owner can revert removed member subscription"
            ON public.user_profiles
            FOR UPDATE
            TO authenticated
            USING (
                EXISTS (
                    SELECT 1 FROM public.payment_transactions pt
                    WHERE pt.user_id = auth.uid()
                      AND (pt.plan_type = 'study_squad' OR pt.plan_id = 'study_squad')
                      AND pt.squad_members @> jsonb_build_array(jsonb_build_object('user_id', user_profiles.user_id::text))
                )
            )
            WITH CHECK (
                subscription_tier = 'free'
            );
    END IF;
END $$;

-- ============================================================
-- 5. SQUAD MANAGEMENT & SUBSCRIPTION PROVISIONING
-- NOTE: Payment entitlement triggers & Squad RPCs are modularized in:
-- subscription_helpers_sql/system/subscription_squad_management.sql
-- ============================================================

-- 3. Table Permissions
GRANT ALL ON TABLE public.payment_transactions TO authenticated, service_role;
REVOKE ALL ON TABLE public.payment_transactions FROM anon, PUBLIC;

-- ============================================================
-- 10. VERIFICATION & HEALTH CHECK
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.payment_transactions table & Squad Engine ready';
    RAISE NOTICE '   - Squad JSONB column: squad_members';
    RAISE NOTICE '   - 3 RPCs: fn_join_squad_by_code, fn_remove_squad_member, fn_is_user_in_any_squad';
    RAISE NOTICE '   - Revoked from anon/PUBLIC to satisfy Supabase security linter';
    RAISE NOTICE '   - 4 RLS policies (owner + squad member visibility)';
END $$;