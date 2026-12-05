-- Execute as database administrator on a dedicated database. Create compass_runtime
-- separately with LOGIN and a strong password; do not grant membership in owner roles.
CREATE SCHEMA IF NOT EXISTS compass_private;
REVOKE ALL ON SCHEMA compass_private FROM PUBLIC;
CREATE TABLE IF NOT EXISTS compass_private.vault (
 vault_id text PRIMARY KEY CHECK (length(vault_id) BETWEEN 20 AND 100),
 revision bigint NOT NULL CHECK (revision > 0),
 encrypted_blob text NOT NULL CHECK (octet_length(encrypted_blob) <= 4300000),
 updated_at timestamptz NOT NULL DEFAULT now()
);
REVOKE ALL ON TABLE compass_private.vault FROM PUBLIC;
GRANT USAGE ON SCHEMA compass_private TO compass_runtime;
GRANT SELECT,INSERT,UPDATE,DELETE ON compass_private.vault TO compass_runtime;
-- Use only a dedicated single-owner database and authenticated server.
-- No direct browser access; encrypted_blob is client-encrypted.
ALTER TABLE compass_private.vault ENABLE ROW LEVEL SECURITY;
CREATE POLICY compass_runtime_only ON compass_private.vault FOR ALL TO compass_runtime USING (true) WITH CHECK (true);
