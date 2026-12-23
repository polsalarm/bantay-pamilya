-- One row per demo family. The whole (synthetic) family is one JSON document, the same shape as lib/store.js.
CREATE TABLE IF NOT EXISTS families (
  id         text PRIMARY KEY,
  state      jsonb NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS families_updated_at ON families (updated_at);
