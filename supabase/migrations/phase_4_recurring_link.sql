-- =============================================================================
-- Phase 4: Link transactions to recurring rule + occurrence (Idempotent)
-- Purpose: prevent duplicate recurring / accrued-income rows after sync.
-- =============================================================================

ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS recurring_rule_id TEXT,
  ADD COLUMN IF NOT EXISTS occurrence_key TEXT;

NOTIFY pgrst, 'reload schema';

-- =============================================================================
-- Rollback:
-- ALTER TABLE public.transactions DROP COLUMN IF EXISTS recurring_rule_id;
-- ALTER TABLE public.transactions DROP COLUMN IF EXISTS occurrence_key;
-- NOTIFY pgrst, 'reload schema';
-- =============================================================================
