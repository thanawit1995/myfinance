-- =============================================================================
-- MyFinance Phase 5: Multi-User Composite Primary Key (user_id, id) Migration
-- Purpose: Change the Primary Key of all 21 per-user synced tables from (id)
--          to (user_id, id) so multiple Google accounts (husband, wife, family)
--          can sync shared seed IDs (accounts, categories, financial health,
--          tax residency, time machine/projects) without PK/RLS collisions.
--
-- Safety:
--   - Zero data loss: existing rows for current users remain 100% intact.
--   - Idempotent: safe to run multiple times in Supabase SQL Editor.
--   - Preserves financial_health_settings UNIQUE (user_id, metric_code).
--
-- How to use:
--   1. Open Supabase Dashboard -> SQL Editor -> New Query
--   2. Paste the entire contents of this file and click "Run"
-- =============================================================================

DO $$
DECLARE
  tbl TEXT;
  existing_pk_name TEXT;
  existing_pk_cols TEXT[];
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'accounts',
    'categories',
    'transactions',
    'budgets',
    'assets',
    'investment_portfolios',
    'fx_rates',
    'asset_prices',
    'insurance_policies',
    'liabilities',
    'recurring_rules',
    'projects',
    'credit_card_installments',
    'investment_lots',
    'investment_sales',
    'investment_incomes',
    'tax_deductions',
    'foreign_remittances',
    'tax_residency_records',
    'financial_health_settings',
    'balance_snapshots'
  ] LOOP
    IF to_regclass(format('public.%I', tbl)) IS NULL THEN
      CONTINUE;
    END IF;

    existing_pk_name := NULL;
    existing_pk_cols := NULL;

    SELECT
      c.conname,
      ARRAY(
        SELECT a.attname::TEXT
        FROM unnest(c.conkey) WITH ORDINALITY AS k(attnum, ord)
        JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.attnum
        ORDER BY k.ord
      )
    INTO existing_pk_name, existing_pk_cols
    FROM pg_constraint c
    JOIN pg_class t ON t.oid = c.conrelid
    JOIN pg_namespace n ON n.oid = t.relnamespace
    WHERE n.nspname = 'public'
      AND t.relname = tbl
      AND c.contype = 'p'
    LIMIT 1;

    IF existing_pk_cols IS DISTINCT FROM ARRAY['user_id', 'id']::TEXT[] THEN
      IF existing_pk_name IS NOT NULL THEN
        EXECUTE format('ALTER TABLE public.%I DROP CONSTRAINT %I', tbl, existing_pk_name);
      END IF;
      EXECUTE format('ALTER TABLE public.%I ADD CONSTRAINT %I PRIMARY KEY (user_id, id)', tbl, tbl || '_pkey');
    END IF;
  END LOOP;
END $$;

-- Ensure Row Level Security & per-user policies are active on all synced tables
DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'accounts',
    'categories',
    'transactions',
    'budgets',
    'assets',
    'investment_portfolios',
    'fx_rates',
    'asset_prices',
    'insurance_policies',
    'liabilities',
    'recurring_rules',
    'projects',
    'credit_card_installments',
    'investment_lots',
    'investment_sales',
    'investment_incomes',
    'tax_deductions',
    'foreign_remittances',
    'tax_residency_records',
    'financial_health_settings',
    'balance_snapshots',
    'sync_device_state',
    'cloud_vault_backup',
    'user_preferences'
  ] LOOP
    IF to_regclass(format('public.%I', tbl)) IS NULL THEN
      CONTINUE;
    END IF;

    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', tbl);
    EXECUTE format('DROP POLICY IF EXISTS "Users can view own %I" ON public.%I', tbl, tbl);
    EXECUTE format('DROP POLICY IF EXISTS "Users can insert own %I" ON public.%I', tbl, tbl);
    EXECUTE format('DROP POLICY IF EXISTS "Users can update own %I" ON public.%I', tbl, tbl);
    EXECUTE format('DROP POLICY IF EXISTS "Users can delete own %I" ON public.%I', tbl, tbl);

    EXECUTE format('CREATE POLICY "Users can view own %I" ON public.%I FOR SELECT USING (auth.uid() = user_id)', tbl, tbl);
    EXECUTE format('CREATE POLICY "Users can insert own %I" ON public.%I FOR INSERT WITH CHECK (auth.uid() = user_id)', tbl, tbl);
    EXECUTE format('CREATE POLICY "Users can update own %I" ON public.%I FOR UPDATE USING (auth.uid() = user_id)', tbl, tbl);
    EXECUTE format('CREATE POLICY "Users can delete own %I" ON public.%I FOR DELETE USING (auth.uid() = user_id)', tbl, tbl);
  END LOOP;
END $$;

-- Reload PostgREST schema cache so API sees updated primary keys immediately
NOTIFY pgrst, 'reload schema';

-- =============================================================================
-- ROLLBACK (only if no duplicate `id` values exist across different users)
-- =============================================================================
-- DO $$
-- DECLARE
--   tbl TEXT;
--   existing_pk_name TEXT;
-- BEGIN
--   FOREACH tbl IN ARRAY ARRAY[
--     'accounts', 'categories', 'transactions', 'budgets', 'assets',
--     'investment_portfolios', 'fx_rates', 'asset_prices', 'insurance_policies',
--     'liabilities', 'recurring_rules', 'projects', 'credit_card_installments',
--     'investment_lots', 'investment_sales', 'investment_incomes',
--     'tax_deductions', 'foreign_remittances', 'tax_residency_records',
--     'financial_health_settings', 'balance_snapshots'
--   ] LOOP
--     IF to_regclass(format('public.%I', tbl)) IS NULL THEN CONTINUE; END IF;
--     SELECT c.conname INTO existing_pk_name
--     FROM pg_constraint c
--     JOIN pg_class t ON t.oid = c.conrelid
--     JOIN pg_namespace n ON n.oid = t.relnamespace
--     WHERE n.nspname = 'public' AND t.relname = tbl AND c.contype = 'p' LIMIT 1;
--     IF existing_pk_name IS NOT NULL THEN
--       EXECUTE format('ALTER TABLE public.%I DROP CONSTRAINT %I', tbl, existing_pk_name);
--     END IF;
--     EXECUTE format('ALTER TABLE public.%I ADD CONSTRAINT %I PRIMARY KEY (id)', tbl, tbl || '_pkey');
--   END LOOP;
-- END $$;
