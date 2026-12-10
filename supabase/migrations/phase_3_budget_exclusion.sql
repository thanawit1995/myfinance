-- =============================================================================
-- Phase 3: Budget Category Exclusion (Fix Cost) Schema Migration (Idempotent)
-- Purpose: Add exclude_from_budget column to public.categories so users can
--          exclude fixed/annual costs (utilities, taxes, insurance, etc.) from
--          monthly budget tracking across all synced devices.
-- =============================================================================

ALTER TABLE public.categories
  ADD COLUMN IF NOT EXISTS exclude_from_budget BOOLEAN NOT NULL DEFAULT FALSE;

NOTIFY pgrst, 'reload schema';

-- =============================================================================
-- Rollback (only if you need to revert this migration):
-- ALTER TABLE public.categories DROP COLUMN IF EXISTS exclude_from_budget;
-- NOTIFY pgrst, 'reload schema';
-- =============================================================================
