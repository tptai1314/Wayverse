-- Migration 000001: Initial Wayverse Release 1 Schema (17 Core Tables + RLS)
-- Synced with infra/docker/init-db/01-init-postgis.sql
-- Run using DATABASE_ADMIN_URL (goose / golang-migrate)

-- See infra/docker/init-db/01-init-postgis.sql for full bootstrap DDL.
-- In CI/CD & Staging/Production, run migrations via:
--   migrate -path services/core-api/migrations -database "$DATABASE_ADMIN_URL" up
