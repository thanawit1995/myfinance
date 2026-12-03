-- =============================================================================
-- MyFinance Phase B: Cross-Device Sync for fx_rates & asset_prices
-- Copy and run this script once in Supabase Dashboard -> SQL Editor -> Run
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.fx_rates (
  id               TEXT PRIMARY KEY,
  user_id          UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  base_currency    TEXT NOT NULL,
  target_currency  TEXT NOT NULL,
  rate             TEXT NOT NULL,
  effective_date   TIMESTAMPTZ NOT NULL,
  note             TEXT,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at       TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS public.asset_prices (
  id                           TEXT PRIMARY KEY,
  user_id                      UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  asset_id                     TEXT NOT NULL,
  price_date                   TIMESTAMPTZ NOT NULL,
  market_price_original_satang BIGINT NOT NULL DEFAULT 0,
  fx_rate                      TEXT NOT NULL DEFAULT '1.000000',
  market_price_thb_satang      BIGINT NOT NULL DEFAULT 0,
  market_price_original        TEXT,
  market_price_thb             TEXT,
  created_at                   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at                   TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_fxr_user_updated ON public.fx_rates(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_asp_user_updated ON public.asset_prices(user_id, updated_at);

ALTER TABLE public.fx_rates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.asset_prices ENABLE ROW LEVEL SECURITY;

DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOR tbl IN SELECT unnest(ARRAY['fx_rates', 'asset_prices']) LOOP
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
