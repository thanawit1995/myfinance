-- =============================================================================
-- MyFinance Phase 2: Full Auto-Sync (All 21 SQLite Tables + Custom Media + Force Push Guard)
-- Copy and run this script once in Supabase Dashboard -> SQL Editor -> Run
-- Safe to run multiple times (Idempotent)
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.investment_lots (
  id                              TEXT PRIMARY KEY,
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
  deleted_at                      TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS public.investment_sales (
  id                              TEXT PRIMARY KEY,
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
  deleted_at                      TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS public.investment_incomes (
  id                              TEXT PRIMARY KEY,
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
  deleted_at                      TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS public.tax_deductions (
  id                              TEXT PRIMARY KEY,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  tax_year                        INTEGER NOT NULL,
  deduction_group                 TEXT NOT NULL,
  deduction_type                  TEXT NOT NULL,
  amount_satang                   BIGINT NOT NULL DEFAULT 0,
  transaction_id                  TEXT,
  note                            TEXT,
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at                      TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS public.foreign_remittances (
  id                              TEXT PRIMARY KEY,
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
  deleted_at                      TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS public.tax_residency_records (
  id                              TEXT PRIMARY KEY,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  tax_year                        INTEGER NOT NULL,
  days_in_thailand                INTEGER NOT NULL DEFAULT 0,
  note                            TEXT,
  sync_version                    INTEGER NOT NULL DEFAULT 1,
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at                      TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS public.financial_health_settings (
  id                              TEXT PRIMARY KEY,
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
  UNIQUE (user_id, metric_code)
);

CREATE TABLE IF NOT EXISTS public.balance_snapshots (
  id                              TEXT PRIMARY KEY,
  user_id                         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  account_id                      TEXT NOT NULL,
  snapshot_date                   TIMESTAMPTZ NOT NULL,
  closing_balance_satang          BIGINT NOT NULL DEFAULT 0,
  currency_code                   TEXT NOT NULL DEFAULT 'THB',
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.user_preferences (
  user_id                         UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  custom_lumi_mascot_base64       TEXT,
  custom_lumi_card_bg_base64      TEXT,
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE IF EXISTS public.sync_device_state
  ADD COLUMN IF NOT EXISTS force_push_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_inv_lots_user_updated ON public.investment_lots(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_inv_sales_user_updated ON public.investment_sales(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_inv_incomes_user_updated ON public.investment_incomes(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_tax_ded_user_updated ON public.tax_deductions(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_remit_user_updated ON public.foreign_remittances(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_residency_user_updated ON public.tax_residency_records(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_fhs_user_updated ON public.financial_health_settings(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_bal_snap_user_updated ON public.balance_snapshots(user_id, updated_at);

ALTER TABLE public.investment_lots ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.investment_sales ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.investment_incomes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tax_deductions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.foreign_remittances ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tax_residency_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_health_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.balance_snapshots ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_preferences ENABLE ROW LEVEL SECURITY;

DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOR tbl IN SELECT unnest(ARRAY[
    'investment_lots',
    'investment_sales',
    'investment_incomes',
    'tax_deductions',
    'foreign_remittances',
    'tax_residency_records',
    'financial_health_settings',
    'balance_snapshots',
    'user_preferences'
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
