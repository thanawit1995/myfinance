-- =============================================================================
-- MyFinance Unified Cloud Sync Schema Migration (Idempotent)
-- Purpose: Provision ALL missing Phase B + Phase 2 tables, columns, indexes,
--          and RLS policies in one run so Portfolio / Tax / Lumi Media /
--          Backup Vault auto-sync works across all devices in real time.
--
-- How to use:
--   1. Open Supabase Dashboard -> SQL Editor -> New Query
--   2. Paste the entire contents of this file and click "Run"
--   3. Safe to run multiple times without affecting existing data.
-- =============================================================================

-- 1. Investment Portfolios (sub-portfolios)
CREATE TABLE IF NOT EXISTS public.investment_portfolios (
  id                              TEXT NOT NULL,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name                            TEXT NOT NULL,
  description                     TEXT,
  color                           TEXT,
  is_default                      BOOLEAN NOT NULL DEFAULT FALSE,
  sync_version                    INTEGER NOT NULL DEFAULT 1,
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at                      TIMESTAMPTZ,
  PRIMARY KEY (user_id, id)
);

-- 2. FX Rates (historical exchange rates locked per transaction/day)
CREATE TABLE IF NOT EXISTS public.fx_rates (
  id                              TEXT NOT NULL,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  base_currency                   TEXT NOT NULL,
  target_currency                 TEXT NOT NULL,
  rate                            TEXT NOT NULL,
  effective_date                  TIMESTAMPTZ NOT NULL,
  note                            TEXT,
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at                      TIMESTAMPTZ,
  PRIMARY KEY (user_id, id)
);

-- 3. Asset Prices (market price snapshots per asset/day)
CREATE TABLE IF NOT EXISTS public.asset_prices (
  id                              TEXT NOT NULL,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  asset_id                        TEXT NOT NULL,
  price_date                      TIMESTAMPTZ NOT NULL,
  market_price_original_satang    BIGINT NOT NULL DEFAULT 0,
  fx_rate                         TEXT NOT NULL DEFAULT '1.000000',
  market_price_thb_satang         BIGINT NOT NULL DEFAULT 0,
  market_price_original           TEXT,
  market_price_thb                TEXT,
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at                      TIMESTAMPTZ,
  PRIMARY KEY (user_id, id)
);

-- 4. Investment Lots (FIFO holdings)
CREATE TABLE IF NOT EXISTS public.investment_lots (
  id                              TEXT NOT NULL,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  asset_id                        TEXT NOT NULL,
  buy_transaction_id              TEXT NOT NULL,
  buy_date                        TIMESTAMPTZ NOT NULL,
  quantity                        TEXT NOT NULL,
  remaining_quantity              TEXT NOT NULL,
  cost_per_unit_original_satang   BIGINT NOT NULL DEFAULT 0,
  fx_rate                         TEXT NOT NULL DEFAULT '1.000000',
  cost_per_unit_thb_satang        BIGINT NOT NULL DEFAULT 0,
  price_per_unit_original         TEXT,
  price_per_unit_thb              TEXT,
  fee_thb_satang                  BIGINT NOT NULL DEFAULT 0,
  total_cost_thb_satang           BIGINT NOT NULL DEFAULT 0,
  remaining_cost_thb_satang       BIGINT NOT NULL DEFAULT 0,
  status                          TEXT NOT NULL,
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at                      TIMESTAMPTZ,
  PRIMARY KEY (user_id, id)
);

-- 5. Investment Sales (Realized P/L records)
CREATE TABLE IF NOT EXISTS public.investment_sales (
  id                              TEXT NOT NULL,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  sell_transaction_id             TEXT NOT NULL,
  lot_id                          TEXT NOT NULL,
  sell_date                       TIMESTAMPTZ NOT NULL,
  quantity_sold                   TEXT NOT NULL,
  sell_price_thb_satang           BIGINT NOT NULL DEFAULT 0,
  cost_thb_satang                 BIGINT NOT NULL DEFAULT 0,
  realized_gain_loss_thb_satang   BIGINT NOT NULL DEFAULT 0,
  price_gain_loss_thb_satang      BIGINT NOT NULL DEFAULT 0,
  fx_gain_loss_thb_satang         BIGINT NOT NULL DEFAULT 0,
  sell_fx_rate                    TEXT NOT NULL DEFAULT '1.000000',
  buy_fx_rate                     TEXT NOT NULL DEFAULT '1.000000',
  fee_thb_satang                  BIGINT NOT NULL DEFAULT 0,
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at                      TIMESTAMPTZ,
  PRIMARY KEY (user_id, id)
);

-- 6. Investment Incomes (Dividends / Interest)
CREATE TABLE IF NOT EXISTS public.investment_incomes (
  id                              TEXT NOT NULL,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  transaction_id                  TEXT NOT NULL,
  asset_id                        TEXT NOT NULL,
  income_type                     TEXT NOT NULL,
  gross_amount_original_satang    BIGINT NOT NULL DEFAULT 0,
  currency_code                   TEXT NOT NULL DEFAULT 'THB',
  fx_rate                         TEXT NOT NULL DEFAULT '1.000000',
  gross_amount_thb_satang         BIGINT NOT NULL DEFAULT 0,
  withholding_tax_thb_satang      BIGINT NOT NULL DEFAULT 0,
  dividend_tax_credit_satang      BIGINT NOT NULL DEFAULT 0,
  net_amount_thb_satang           BIGINT NOT NULL DEFAULT 0,
  is_foreign_income               BOOLEAN NOT NULL DEFAULT FALSE,
  note                            TEXT,
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at                      TIMESTAMPTZ,
  PRIMARY KEY (user_id, id)
);

-- 7. Tax Deductions
CREATE TABLE IF NOT EXISTS public.tax_deductions (
  id                              TEXT NOT NULL,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  tax_year                        INTEGER NOT NULL,
  deduction_group                 TEXT NOT NULL,
  deduction_type                  TEXT NOT NULL,
  amount_satang                   BIGINT NOT NULL DEFAULT 0,
  transaction_id                  TEXT,
  note                            TEXT,
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at                      TIMESTAMPTZ,
  PRIMARY KEY (user_id, id)
);

-- 8. Foreign Remittances
CREATE TABLE IF NOT EXISTS public.foreign_remittances (
  id                              TEXT NOT NULL,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  remittance_transaction_id       TEXT NOT NULL,
  source_account_id               TEXT NOT NULL,
  destination_account_id          TEXT,
  tax_year_earned                 INTEGER,
  tax_year_remitted               INTEGER,
  remittance_date                 TIMESTAMPTZ NOT NULL,
  income_source_type              TEXT NOT NULL DEFAULT 'capital_gain',
  is_principal                    BOOLEAN NOT NULL DEFAULT FALSE,
  amount_original_satang          BIGINT NOT NULL DEFAULT 0,
  currency_code                   TEXT NOT NULL DEFAULT 'USD',
  fx_rate                         TEXT NOT NULL DEFAULT '1.000000',
  amount_thb_satang               BIGINT NOT NULL DEFAULT 0,
  is_taxable                      BOOLEAN NOT NULL DEFAULT TRUE,
  taxable_reason                  TEXT,
  note                            TEXT,
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at                      TIMESTAMPTZ,
  PRIMARY KEY (user_id, id)
);

-- 9. Tax Residency Records
CREATE TABLE IF NOT EXISTS public.tax_residency_records (
  id                              TEXT NOT NULL,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  tax_year                        INTEGER NOT NULL,
  days_in_thailand                INTEGER NOT NULL DEFAULT 0,
  note                            TEXT,
  sync_version                    INTEGER NOT NULL DEFAULT 1,
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at                      TIMESTAMPTZ,
  PRIMARY KEY (user_id, id)
);

-- 10. Financial Health Settings
CREATE TABLE IF NOT EXISTS public.financial_health_settings (
  id                              TEXT NOT NULL,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  metric_code                     TEXT NOT NULL,
  target_operator                 TEXT NOT NULL,
  target_value                    TEXT NOT NULL,
  warning_value                   TEXT,
  user_param1_satang              BIGINT,
  user_param2_satang              BIGINT,
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at                      TIMESTAMPTZ,
  PRIMARY KEY (user_id, id),
  UNIQUE (user_id, metric_code)
);

-- 11. Balance Snapshots
CREATE TABLE IF NOT EXISTS public.balance_snapshots (
  id                              TEXT NOT NULL,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  account_id                      TEXT NOT NULL,
  snapshot_date                   TIMESTAMPTZ NOT NULL,
  closing_balance_satang          BIGINT NOT NULL DEFAULT 0,
  currency_code                   TEXT NOT NULL DEFAULT 'THB',
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (user_id, id)
);

-- 12. User Preferences (Lumi Mascot & Card Background)
CREATE TABLE IF NOT EXISTS public.user_preferences (
  user_id                         UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  custom_lumi_mascot_base64       TEXT,
  custom_lumi_card_bg_base64      TEXT,
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 13. Cloud Vault Backup (Compressed 25-table Master Snapshot)
CREATE TABLE IF NOT EXISTS public.cloud_vault_backup (
  user_id                         UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  device_name                     TEXT,
  backup_data                     TEXT NOT NULL,
  size_bytes                      BIGINT NOT NULL DEFAULT 0,
  total_transactions              INTEGER NOT NULL DEFAULT 0,
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 14. Credit Card Installments
CREATE TABLE IF NOT EXISTS public.credit_card_installments (
  id                              TEXT NOT NULL,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  transaction_id                  TEXT NOT NULL,
  account_id                      TEXT NOT NULL,
  total_amount_satang             BIGINT NOT NULL DEFAULT 0,
  monthly_amount_satang           BIGINT NOT NULL DEFAULT 0,
  total_tenor_months              INTEGER NOT NULL DEFAULT 1,
  remaining_tenor_months          INTEGER NOT NULL DEFAULT 1,
  start_date                      TIMESTAMPTZ NOT NULL,
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at                      TIMESTAMPTZ,
  PRIMARY KEY (user_id, id)
);

-- 15. Projects
CREATE TABLE IF NOT EXISTS public.projects (
  id                              TEXT NOT NULL,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name                            TEXT NOT NULL,
  description                     TEXT,
  target_budget_satang            BIGINT NOT NULL DEFAULT 0,
  start_date                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  end_date                        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  icon                            TEXT,
  color                           TEXT,
  is_active                       BOOLEAN NOT NULL DEFAULT TRUE,
  sync_version                    INTEGER NOT NULL DEFAULT 1,
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at                      TIMESTAMPTZ,
  PRIMARY KEY (user_id, id)
);

-- 16. Add missing columns to existing v1 tables
ALTER TABLE IF EXISTS public.accounts
  ADD COLUMN IF NOT EXISTS icon TEXT,
  ADD COLUMN IF NOT EXISTS is_default BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE IF EXISTS public.categories
  ADD COLUMN IF NOT EXISTS icon TEXT,
  ADD COLUMN IF NOT EXISTS color TEXT,
  ADD COLUMN IF NOT EXISTS sort_order INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS exclude_from_budget BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE IF EXISTS public.assets
  ADD COLUMN IF NOT EXISTS icon TEXT,
  ADD COLUMN IF NOT EXISTS portfolio_id TEXT,
  ADD COLUMN IF NOT EXISTS market TEXT,
  ADD COLUMN IF NOT EXISTS extra_details_json TEXT;

ALTER TABLE IF EXISTS public.insurance_policies
  ADD COLUMN IF NOT EXISTS medical_coverage_satang BIGINT NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS payment_due_day INTEGER,
  ADD COLUMN IF NOT EXISTS payment_due_month INTEGER;

ALTER TABLE IF EXISTS public.sync_device_state
  ADD COLUMN IF NOT EXISTS force_push_at TIMESTAMPTZ;

ALTER TABLE IF EXISTS public.projects
  ADD COLUMN IF NOT EXISTS target_budget_satang BIGINT NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS start_date TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  ADD COLUMN IF NOT EXISTS end_date TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  ADD COLUMN IF NOT EXISTS icon TEXT,
  ADD COLUMN IF NOT EXISTS color TEXT,
  ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS sync_version INTEGER NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;

-- 17. Performance Indexes (Delta sync queries filter by user_id & updated_at)
CREATE INDEX IF NOT EXISTS idx_inv_portfolios_user_updated ON public.investment_portfolios(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_fxr_user_updated            ON public.fx_rates(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_asp_user_updated            ON public.asset_prices(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_inv_lots_user_updated       ON public.investment_lots(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_inv_sales_user_updated      ON public.investment_sales(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_inv_incomes_user_updated    ON public.investment_incomes(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_tax_ded_user_updated        ON public.tax_deductions(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_remit_user_updated          ON public.foreign_remittances(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_residency_user_updated      ON public.tax_residency_records(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_fhs_user_updated            ON public.financial_health_settings(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_bal_snap_user_updated       ON public.balance_snapshots(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_cc_inst_user_updated        ON public.credit_card_installments(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_projects_user_updated       ON public.projects(user_id, updated_at);

-- 18. Row Level Security (RLS) & Per-User Policies
ALTER TABLE public.investment_portfolios    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fx_rates                 ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.asset_prices             ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.investment_lots          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.investment_sales         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.investment_incomes       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tax_deductions           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.foreign_remittances      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tax_residency_records    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_health_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.balance_snapshots        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_preferences         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cloud_vault_backup       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.credit_card_installments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.projects                 ENABLE ROW LEVEL SECURITY;

DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOR tbl IN SELECT unnest(ARRAY[
    'investment_portfolios',
    'fx_rates',
    'asset_prices',
    'investment_lots',
    'investment_sales',
    'investment_incomes',
    'tax_deductions',
    'foreign_remittances',
    'tax_residency_records',
    'financial_health_settings',
    'balance_snapshots',
    'user_preferences',
    'cloud_vault_backup',
    'credit_card_installments',
    'projects'
  ]) LOOP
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

-- 18.5 Budget Category Exclusion (Fix Cost)
ALTER TABLE public.categories
  ADD COLUMN IF NOT EXISTS exclude_from_budget BOOLEAN NOT NULL DEFAULT FALSE;

-- 19. Refresh PostgREST schema cache immediately so Flutter sees new tables & columns
NOTIFY pgrst, 'reload schema';
