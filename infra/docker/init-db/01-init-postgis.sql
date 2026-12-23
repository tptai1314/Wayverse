-- =============================================================================
-- Wayverse Production-Grade Schema (Release 1 — 17 Core Tables)
-- PostgreSQL 16 + PostGIS 3.4 | Multi-Tenant RLS (ENABLE + FORCE)
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "postgis";
CREATE EXTENSION IF NOT EXISTS "pg_trgm";

-- Shared updated_at trigger function
CREATE OR REPLACE FUNCTION trigger_set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- =============================================================================
-- DOMAIN 1: MULTI-TENANCY, IAM & AUDIT
-- =============================================================================

CREATE TABLE IF NOT EXISTS organizations (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    code VARCHAR(64) UNIQUE NOT NULL,
    name VARCHAR(255) NOT NULL,
    plan_tier VARCHAR(32) NOT NULL DEFAULT 'ENTERPRISE'
        CHECK (plan_tier IN ('PILOT', 'STANDARD', 'ENTERPRISE')),
    status VARCHAR(24) NOT NULL DEFAULT 'ACTIVE'
        CHECK (status IN ('ACTIVE', 'SUSPENDED', 'ARCHIVED')),
    settings JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS users (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    email VARCHAR(255) NOT NULL,
    password_hash TEXT NOT NULL,
    full_name VARCHAR(255) NOT NULL,
    role VARCHAR(32) NOT NULL DEFAULT 'CAMPUS_VIEWER'
        CHECK (role IN ('SUPER_ADMIN', 'ORG_ADMIN', 'MAP_EDITOR', 'CAMPUS_VIEWER')),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    last_login_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (organization_id, email)
);

CREATE INDEX IF NOT EXISTS idx_users_org ON users (organization_id);

CREATE TABLE IF NOT EXISTS refresh_tokens (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_hash VARCHAR(64) UNIQUE NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    revoked_at TIMESTAMPTZ,
    user_agent TEXT,
    ip_address INET,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_refresh_tokens_user ON refresh_tokens (user_id);

CREATE TABLE IF NOT EXISTS audit_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    actor_user_id UUID REFERENCES users(id) ON DELETE SET NULL,
    action VARCHAR(64) NOT NULL,
    entity_type VARCHAR(64) NOT NULL,
    entity_id UUID,
    old_values JSONB,
    new_values JSONB,
    ip_address INET,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_audit_logs_org_time ON audit_logs (organization_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_logs_entity ON audit_logs (entity_type, entity_id);

-- =============================================================================
-- DOMAIN 2: GEOSPATIAL HIERARCHY & CRS (ADR-0003)
-- =============================================================================

CREATE TABLE IF NOT EXISTS campuses (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    code VARCHAR(64) NOT NULL,
    name VARCHAR(255) NOT NULL,
    address TEXT,
    boundary_geom GEOMETRY(Polygon, 4326),
    center_lat DOUBLE PRECISION,
    center_lon DOUBLE PRECISION,
    default_crs VARCHAR(32) NOT NULL DEFAULT 'EPSG:4326',
    current_version INTEGER NOT NULL DEFAULT 1,
    timezone VARCHAR(64) NOT NULL DEFAULT 'Asia/Ho_Chi_Minh',
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (organization_id, code)
);

CREATE INDEX IF NOT EXISTS idx_campuses_boundary ON campuses USING GIST (boundary_geom);
CREATE INDEX IF NOT EXISTS idx_campuses_org ON campuses (organization_id);

CREATE TABLE IF NOT EXISTS buildings (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    campus_id UUID NOT NULL REFERENCES campuses(id) ON DELETE CASCADE,
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    code VARCHAR(64) NOT NULL,
    name VARCHAR(255) NOT NULL,
    footprint_geom GEOMETRY(Polygon, 4326),
    origin_lat DOUBLE PRECISION,
    origin_lon DOUBLE PRECISION,
    origin_elevation_m DOUBLE PRECISION NOT NULL DEFAULT 0.0,
    true_north_rotation_deg DOUBLE PRECISION NOT NULL DEFAULT 0.0,
    local_to_ecef_matrix JSONB,
    total_floors INTEGER NOT NULL DEFAULT 1,
    height_meters DOUBLE PRECISION NOT NULL DEFAULT 0.0,
    ifc_global_id VARCHAR(64),
    tileset_url TEXT,
    status VARCHAR(24) NOT NULL DEFAULT 'ACTIVE'
        CHECK (status IN ('ACTIVE', 'UNDER_CONSTRUCTION', 'ARCHIVED')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (campus_id, code),
    UNIQUE (organization_id, ifc_global_id)
);

CREATE INDEX IF NOT EXISTS idx_buildings_footprint ON buildings USING GIST (footprint_geom);
CREATE INDEX IF NOT EXISTS idx_buildings_org_campus ON buildings (organization_id, campus_id);

CREATE TABLE IF NOT EXISTS floors (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    building_id UUID NOT NULL REFERENCES buildings(id) ON DELETE CASCADE,
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    floor_number INTEGER NOT NULL,
    code VARCHAR(32) NOT NULL,
    name VARCHAR(128) NOT NULL,
    elevation_meters DOUBLE PRECISION NOT NULL DEFAULT 0.0,
    height_meters DOUBLE PRECISION NOT NULL DEFAULT 3.5,
    boundary_geom GEOMETRY(MultiPolygon, 4326),
    walkable_polygon_geom GEOMETRY(MultiPolygon, 4326),
    ifc_global_id VARCHAR(64),
    floor_glb_url TEXT,
    addressable_bundle_url TEXT,
    bundle_size_bytes BIGINT NOT NULL DEFAULT 0,
    bundle_sha256 VARCHAR(64),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (building_id, floor_number),
    UNIQUE (building_id, ifc_global_id)
);

CREATE INDEX IF NOT EXISTS idx_floors_org_building ON floors (organization_id, building_id);
CREATE INDEX IF NOT EXISTS idx_floors_walkable ON floors USING GIST (walkable_polygon_geom);

CREATE TABLE IF NOT EXISTS rooms (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    floor_id UUID NOT NULL REFERENCES floors(id) ON DELETE CASCADE,
    building_id UUID NOT NULL REFERENCES buildings(id) ON DELETE CASCADE,
    campus_id UUID NOT NULL REFERENCES campuses(id) ON DELETE CASCADE,
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    room_number VARCHAR(64) NOT NULL,
    name VARCHAR(255) NOT NULL,
    aliases TEXT[] NOT NULL DEFAULT '{}',
    room_type VARCHAR(64) NOT NULL DEFAULT 'OFFICE',
    capacity INTEGER,
    is_accessible BOOLEAN NOT NULL DEFAULT TRUE,
    is_public BOOLEAN NOT NULL DEFAULT TRUE,
    polygon_geom GEOMETRY(Polygon, 4326),
    local_min_x DOUBLE PRECISION,
    local_min_y DOUBLE PRECISION,
    local_max_x DOUBLE PRECISION,
    local_max_y DOUBLE PRECISION,
    centroid_local_x DOUBLE PRECISION,
    centroid_local_y DOUBLE PRECISION,
    centroid_local_z DOUBLE PRECISION,
    centroid_lat DOUBLE PRECISION,
    centroid_lon DOUBLE PRECISION,
    ifc_global_id VARCHAR(64),
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    search_vector TSVECTOR,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (building_id, ifc_global_id)
);

CREATE INDEX IF NOT EXISTS idx_rooms_geom ON rooms USING GIST (polygon_geom);
CREATE INDEX IF NOT EXISTS idx_rooms_org_campus ON rooms (organization_id, campus_id);
CREATE INDEX IF NOT EXISTS idx_rooms_floor ON rooms (floor_id);
CREATE INDEX IF NOT EXISTS idx_rooms_search_vec ON rooms USING GIN (search_vector);
CREATE INDEX IF NOT EXISTS idx_rooms_name_trgm ON rooms USING GIN (name gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_rooms_number_trgm ON rooms USING GIN (room_number gin_trgm_ops);

CREATE OR REPLACE FUNCTION trigger_rooms_search_vector()
RETURNS TRIGGER AS $$
BEGIN
    NEW.search_vector :=
        setweight(to_tsvector('simple', COALESCE(NEW.room_number, '')), 'A') ||
        setweight(to_tsvector('simple', COALESCE(NEW.name, '')), 'B') ||
        setweight(to_tsvector('simple', COALESCE(array_to_string(NEW.aliases, ' '), '')), 'C');
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_rooms_search_vector ON rooms;
CREATE TRIGGER trg_rooms_search_vector
    BEFORE INSERT OR UPDATE OF room_number, name, aliases ON rooms
    FOR EACH ROW EXECUTE FUNCTION trigger_rooms_search_vector();

-- =============================================================================
-- DOMAIN 3: OPEN BIM SEMANTIC REGISTRY & PIPELINE JOBS (ADR-0004)
-- =============================================================================

CREATE TABLE IF NOT EXISTS bim_import_jobs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    campus_id UUID NOT NULL REFERENCES campuses(id) ON DELETE CASCADE,
    building_id UUID REFERENCES buildings(id) ON DELETE SET NULL,
    uploaded_by UUID REFERENCES users(id) ON DELETE SET NULL,
    source_file_key TEXT NOT NULL,
    file_size_bytes BIGINT NOT NULL,
    file_sha256 VARCHAR(64) NOT NULL,
    ifc_schema VARCHAR(32),
    status VARCHAR(32) NOT NULL DEFAULT 'QUEUED'
        CHECK (status IN ('QUEUED', 'VALIDATING', 'PARSING', 'EXPORTING', 'PACKAGING', 'COMPLETED', 'FAILED')),
    current_stage VARCHAR(64),
    progress_pct SMALLINT NOT NULL DEFAULT 0 CHECK (progress_pct BETWEEN 0 AND 100),
    validation_report JSONB NOT NULL DEFAULT '{}'::jsonb,
    error_message TEXT,
    started_at TIMESTAMPTZ,
    completed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_bim_jobs_org_status ON bim_import_jobs (organization_id, status, created_at DESC);

CREATE TABLE IF NOT EXISTS bim_versions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    building_id UUID NOT NULL REFERENCES buildings(id) ON DELETE CASCADE,
    import_job_id UUID REFERENCES bim_import_jobs(id) ON DELETE SET NULL,
    version_number INTEGER NOT NULL,
    ifc_file_key TEXT NOT NULL,
    tileset_url TEXT,
    changelog TEXT,
    is_active BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (building_id, version_number)
);

CREATE INDEX IF NOT EXISTS idx_bim_versions_building ON bim_versions (building_id, is_active);

CREATE TABLE IF NOT EXISTS bim_elements (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    building_id UUID NOT NULL REFERENCES buildings(id) ON DELETE CASCADE,
    floor_id UUID REFERENCES floors(id) ON DELETE CASCADE,
    room_id UUID REFERENCES rooms(id) ON DELETE SET NULL,
    bim_version_id UUID NOT NULL REFERENCES bim_versions(id) ON DELETE CASCADE,
    ifc_global_id VARCHAR(64) NOT NULL,
    ifc_class VARCHAR(64) NOT NULL,
    name VARCHAR(255),
    mesh_node_name VARCHAR(255),
    local_x DOUBLE PRECISION,
    local_y DOUBLE PRECISION,
    local_z DOUBLE PRECISION,
    psets_metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (bim_version_id, ifc_global_id)
);

CREATE INDEX IF NOT EXISTS idx_bim_elements_org_gid ON bim_elements (organization_id, ifc_global_id);
CREATE INDEX IF NOT EXISTS idx_bim_elements_floor_class ON bim_elements (floor_id, ifc_class);

-- =============================================================================
-- DOMAIN 4: INDOOR NAVIGATION GRAPH (INDOORGML-COMPATIBLE)
-- =============================================================================

CREATE TABLE IF NOT EXISTS navigation_nodes (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    campus_id UUID NOT NULL REFERENCES campuses(id) ON DELETE CASCADE,
    building_id UUID REFERENCES buildings(id) ON DELETE CASCADE,
    floor_id UUID REFERENCES floors(id) ON DELETE CASCADE,
    room_id UUID REFERENCES rooms(id) ON DELETE SET NULL,
    node_code VARCHAR(64),
    node_type VARCHAR(32) NOT NULL
        CHECK (node_type IN (
            'ROOM_ENTRANCE', 'CORRIDOR_WAYPOINT', 'STAIR_LANDING',
            'ELEVATOR_DOOR', 'ESCALATOR', 'RAMP',
            'BUILDING_ENTRANCE', 'OUTDOOR_GATE', 'TRANSIT'
        )),
    location_geom GEOMETRY(PointZ, 4326),
    local_x DOUBLE PRECISION NOT NULL,
    local_y DOUBLE PRECISION NOT NULL,
    local_z DOUBLE PRECISION NOT NULL,
    linked_ifc_global_id VARCHAR(64),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_nav_nodes_geom ON navigation_nodes USING GIST (location_geom);
CREATE INDEX IF NOT EXISTS idx_nav_nodes_org_campus ON navigation_nodes (organization_id, campus_id);
CREATE INDEX IF NOT EXISTS idx_nav_nodes_floor ON navigation_nodes (floor_id);

CREATE TABLE IF NOT EXISTS navigation_edges (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    campus_id UUID NOT NULL REFERENCES campuses(id) ON DELETE CASCADE,
    floor_id UUID REFERENCES floors(id) ON DELETE CASCADE,
    source_node_id UUID NOT NULL REFERENCES navigation_nodes(id) ON DELETE CASCADE,
    target_node_id UUID NOT NULL REFERENCES navigation_nodes(id) ON DELETE CASCADE,
    edge_type VARCHAR(32) NOT NULL
        CHECK (edge_type IN (
            'CORRIDOR', 'DOORWAY', 'STAIRWAY', 'ELEVATOR',
            'ESCALATOR', 'RAMP', 'OUTDOOR_PATH'
        )),
    distance_meters DOUBLE PRECISION NOT NULL CHECK (distance_meters > 0),
    direction VARCHAR(16) NOT NULL DEFAULT 'BIDIRECTIONAL'
        CHECK (direction IN ('BIDIRECTIONAL', 'ONE_WAY')),
    accessibility BOOLEAN NOT NULL DEFAULT TRUE,
    access_level VARCHAR(24) NOT NULL DEFAULT 'PUBLIC'
        CHECK (access_level IN ('PUBLIC', 'STAFF', 'RESTRICTED')),
    is_outdoor BOOLEAN NOT NULL DEFAULT FALSE,
    is_covered BOOLEAN NOT NULL DEFAULT TRUE,
    is_available BOOLEAN NOT NULL DEFAULT TRUE,
    unavailable_reason TEXT,
    travel_cost_multiplier DOUBLE PRECISION NOT NULL DEFAULT 1.0 CHECK (travel_cost_multiplier > 0),
    path_geom GEOMETRY(LineStringZ, 4326),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (source_node_id <> target_node_id)
);

CREATE INDEX IF NOT EXISTS idx_nav_edges_org_campus ON navigation_edges (organization_id, campus_id);
CREATE INDEX IF NOT EXISTS idx_nav_edges_src ON navigation_edges (source_node_id);
CREATE INDEX IF NOT EXISTS idx_nav_edges_tgt ON navigation_edges (target_node_id);
CREATE INDEX IF NOT EXISTS idx_nav_edges_geom ON navigation_edges USING GIST (path_geom);
CREATE INDEX IF NOT EXISTS idx_nav_edges_avail ON navigation_edges (campus_id) WHERE is_available = TRUE;

CREATE TABLE IF NOT EXISTS graph_versions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    campus_id UUID NOT NULL REFERENCES campuses(id) ON DELETE CASCADE,
    version_number INTEGER NOT NULL,
    node_count INTEGER NOT NULL DEFAULT 0,
    edge_count INTEGER NOT NULL DEFAULT 0,
    graph_sha256 VARCHAR(64),
    published_by UUID REFERENCES users(id) ON DELETE SET NULL,
    published_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (campus_id, version_number)
);

-- =============================================================================
-- DOMAIN 5: INDOOR LOCALIZATION ANCHORS (QR / BLE / UWB)
-- =============================================================================

CREATE TABLE IF NOT EXISTS localization_anchors (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    campus_id UUID NOT NULL REFERENCES campuses(id) ON DELETE CASCADE,
    building_id UUID REFERENCES buildings(id) ON DELETE CASCADE,
    floor_id UUID REFERENCES floors(id) ON DELETE CASCADE,
    room_id UUID REFERENCES rooms(id) ON DELETE SET NULL,
    nearest_node_id UUID REFERENCES navigation_nodes(id) ON DELETE SET NULL,
    anchor_type VARCHAR(16) NOT NULL CHECK (anchor_type IN ('QR', 'BLE', 'UWB')),
    identifier VARCHAR(255) NOT NULL,
    label VARCHAR(128),
    location_geom GEOMETRY(PointZ, 4326),
    local_x DOUBLE PRECISION NOT NULL,
    local_y DOUBLE PRECISION NOT NULL,
    local_z DOUBLE PRECISION NOT NULL,
    heading_deg DOUBLE PRECISION DEFAULT 0.0,
    tx_power_dbm SMALLINT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    surveyed_at TIMESTAMPTZ,
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (organization_id, identifier)
);

CREATE INDEX IF NOT EXISTS idx_anchors_org_campus ON localization_anchors (organization_id, campus_id);
CREATE INDEX IF NOT EXISTS idx_anchors_geom ON localization_anchors USING GIST (location_geom);

-- =============================================================================
-- DOMAIN 6: MAP VERSIONING & MOBILE OFFLINE PACKAGING (ADR-0005)
-- =============================================================================

CREATE TABLE IF NOT EXISTS map_versions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    campus_id UUID NOT NULL REFERENCES campuses(id) ON DELETE CASCADE,
    version_number INTEGER NOT NULL,
    changelog TEXT,
    status VARCHAR(24) NOT NULL DEFAULT 'DRAFT'
        CHECK (status IN ('DRAFT', 'BUILDING', 'PUBLISHED', 'ARCHIVED')),
    published_by UUID REFERENCES users(id) ON DELETE SET NULL,
    published_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (campus_id, version_number)
);

CREATE TABLE IF NOT EXISTS offline_packages (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    campus_id UUID NOT NULL REFERENCES campuses(id) ON DELETE CASCADE,
    map_version_id UUID REFERENCES map_versions(id) ON DELETE CASCADE,
    version_number INTEGER NOT NULL,
    min_app_version VARCHAR(32) NOT NULL DEFAULT '1.0.0',
    sqlite_file_key TEXT NOT NULL,
    sqlite_size_bytes BIGINT NOT NULL,
    sqlite_sha256 VARCHAR(64) NOT NULL,
    total_size_bytes BIGINT NOT NULL,
    manifest_json JSONB NOT NULL,
    status VARCHAR(24) NOT NULL DEFAULT 'READY'
        CHECK (status IN ('BUILDING', 'READY', 'FAILED')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (campus_id, version_number)
);

CREATE INDEX IF NOT EXISTS idx_offline_pkg_campus ON offline_packages (campus_id, version_number DESC);

-- =============================================================================
-- UPDATED_AT TRIGGERS
-- =============================================================================
DO $$
DECLARE
    tbl TEXT;
BEGIN
    FOREACH tbl IN ARRAY ARRAY[
        'organizations', 'users', 'campuses', 'buildings', 'floors', 'rooms',
        'navigation_nodes', 'navigation_edges', 'localization_anchors'
    ]
    LOOP
        EXECUTE format('DROP TRIGGER IF EXISTS trg_%s_updated_at ON %I;', tbl, tbl);
        EXECUTE format(
            'CREATE TRIGGER trg_%s_updated_at BEFORE UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();',
            tbl, tbl
        );
    END LOOP;
END $$;

-- =============================================================================
-- ROW-LEVEL SECURITY (ENABLE + FORCE) ON ALL 16 TENANT TABLES
-- =============================================================================
DO $$
DECLARE
    tbl TEXT;
BEGIN
    FOREACH tbl IN ARRAY ARRAY[
        'users', 'refresh_tokens', 'audit_logs',
        'campuses', 'buildings', 'floors', 'rooms',
        'bim_import_jobs', 'bim_versions', 'bim_elements',
        'navigation_nodes', 'navigation_edges', 'graph_versions',
        'localization_anchors', 'map_versions', 'offline_packages'
    ]
    LOOP
        EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY;', tbl);
        EXECUTE format('ALTER TABLE %I FORCE ROW LEVEL SECURITY;', tbl);
        EXECUTE format('DROP POLICY IF EXISTS tenant_isolation_%s ON %I;', tbl, tbl);
        EXECUTE format(
            'CREATE POLICY tenant_isolation_%s ON %I FOR ALL ' ||
            'USING (organization_id = NULLIF(current_setting(''app.current_org_id'', true), '''')::uuid) ' ||
            'WITH CHECK (organization_id = NULLIF(current_setting(''app.current_org_id'', true), '''')::uuid);',
            tbl, tbl
        );
    END LOOP;
END $$;

-- =============================================================================
-- LEAST-PRIVILEGE GRANTS TO RUNTIME ROLES
-- =============================================================================
GRANT USAGE ON SCHEMA public TO wayverse_app, wayverse_worker;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO wayverse_app, wayverse_worker;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO wayverse_app, wayverse_worker;

ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO wayverse_app, wayverse_worker;

-- =============================================================================
-- SAMPLE SEED DATA FOR LOCAL DEVELOPER ONBOARDING
-- =============================================================================
INSERT INTO organizations (id, code, name, plan_tier)
VALUES ('00000000-0000-0000-0000-000000000001', 'DEMO_ORG', 'Đại Học Mẫu Kỹ Thuật (Demo Org)', 'ENTERPRISE')
ON CONFLICT (code) DO NOTHING;

-- Set tenant context before seeding RLS-protected tables
SELECT set_config('app.current_org_id', '00000000-0000-0000-0000-000000000001', false);

INSERT INTO campuses (id, organization_id, code, name, center_lat, center_lon, current_version)
VALUES (
    '00000000-0000-0000-0000-000000000002',
    '00000000-0000-0000-0000-000000000001',
    'CAMPUS_MAIN',
    'Khuôn Viên Chính (Main Campus)',
    21.0049,
    105.8438,
    1
)
ON CONFLICT (organization_id, code) DO NOTHING;
