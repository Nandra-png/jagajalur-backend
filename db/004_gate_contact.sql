-- 004_gate_contact.sql: per-gate emergency contact and public label.
--
-- The board and the printed Trip Card both show who to call at the gate. That
-- number is the manager's own operational contact, not MAGMA data, so it is a
-- column on gate rather than something derived from an upstream feed.
--
-- Additive only: no existing column changes, so an older API build keeps working
-- against this schema.

ALTER TABLE gate
  ADD COLUMN IF NOT EXISTS emergency_contact text;

COMMENT ON COLUMN gate.emergency_contact IS
  'Gate emergency contact shown on the board and frozen into the Trip Card. Free text; seeded rows are marked UJI.';

-- A short label for the gate, used where the full name is too long (map pin,
-- card header). Falls back to name when empty.
ALTER TABLE gate
  ADD COLUMN IF NOT EXISTS short_name text;

COMMENT ON COLUMN gate.short_name IS
  'Display label for the gate; the API falls back to name when this is null.';