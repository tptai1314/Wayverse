-- =============================================================================
-- 00-init-roles.sql: Least-Privilege PostgreSQL Roles for Wayverse RLS
-- Note: NEVER connect runtime services as `postgres` (SUPERUSER bypasses RLS).
-- =============================================================================

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'wayverse_app') THEN
        CREATE ROLE wayverse_app LOGIN PASSWORD 'wayverse_app_dev_pass'
            NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOBYPASSRLS;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'wayverse_worker') THEN
        CREATE ROLE wayverse_worker LOGIN PASSWORD 'wayverse_worker_dev_pass'
            NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOBYPASSRLS;
    END IF;
END $$;
