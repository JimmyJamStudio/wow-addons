-- EZGG data collection: who may upload, and what has been uploaded.
-- Files live in R2; this database only records them.

CREATE TABLE IF NOT EXISTS testers (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    name       TEXT NOT NULL UNIQUE,
    code_hash  TEXT NOT NULL UNIQUE,              -- SHA-256 of the upload code, never the code itself
    role       TEXT NOT NULL DEFAULT 'tester' CHECK (role IN ('owner', 'tester')),
    active     INTEGER NOT NULL DEFAULT 1,
    created_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS uploads (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    tester_id     INTEGER NOT NULL REFERENCES testers(id),
    kind          TEXT NOT NULL,                  -- world, market, account, gear, combatlog, full-account, full-char
    source        TEXT NOT NULL DEFAULT '',       -- which file: account, anonymous character id, or log file name
    sha256        TEXT NOT NULL,                  -- of the uncompressed content
    bytes         INTEGER NOT NULL,               -- uncompressed size reported by the uploader
    gz_bytes      INTEGER NOT NULL,
    r2_key        TEXT NOT NULL,
    addon_version TEXT,
    game_build    TEXT,
    received_at   TEXT NOT NULL DEFAULT (datetime('now')),
    UNIQUE (tester_id, kind, source, sha256)
);

CREATE INDEX IF NOT EXISTS uploads_by_kind ON uploads (kind, received_at);
CREATE INDEX IF NOT EXISTS uploads_by_tester_day ON uploads (tester_id, received_at);
