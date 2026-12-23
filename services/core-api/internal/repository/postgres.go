package repository

import (
	"context"
	"fmt"
	"time"

	"github.com/digitaltwin/core-api/internal/domain"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

type PoolOptions struct {
	MaxConns          int32
	MinConns          int32
	MaxConnLifetime   time.Duration
	MaxConnIdleTime   time.Duration
	HealthCheckPeriod time.Duration
}

type PostgresRepo struct {
	Pool *pgxpool.Pool
}

func NewPostgresRepo(ctx context.Context, dsn string, opts PoolOptions) (*PostgresRepo, error) {
	cfg, err := pgxpool.ParseConfig(dsn)
	if err != nil {
		return nil, fmt.Errorf("parse database url: %w", err)
	}
	if opts.MaxConns > 0 {
		cfg.MaxConns = opts.MaxConns
	}
	if opts.MinConns > 0 {
		cfg.MinConns = opts.MinConns
	}
	if opts.MaxConnLifetime > 0 {
		cfg.MaxConnLifetime = opts.MaxConnLifetime
	}
	if opts.MaxConnIdleTime > 0 {
		cfg.MaxConnIdleTime = opts.MaxConnIdleTime
	}
	if opts.HealthCheckPeriod > 0 {
		cfg.HealthCheckPeriod = opts.HealthCheckPeriod
	}

	pool, err := pgxpool.NewWithConfig(ctx, cfg)
	if err != nil {
		return nil, fmt.Errorf("create pgx pool: %w", err)
	}
	if err := pool.Ping(ctx); err != nil {
		pool.Close()
		return nil, fmt.Errorf("ping postgres: %w", err)
	}
	return &PostgresRepo{Pool: pool}, nil
}

func (r *PostgresRepo) Close() {
	if r != nil && r.Pool != nil {
		r.Pool.Close()
	}
}

// WithTenantTx executes fn inside a transaction with app.current_org_id set locally.
// Combined with non-superuser role `wayverse_app` (NOBYPASSRLS) and FORCE ROW LEVEL SECURITY,
// this guarantees strict multi-tenant isolation across pooled connections.
func (r *PostgresRepo) WithTenantTx(ctx context.Context, orgID string, fn func(tx pgx.Tx) error) error {
	tx, err := r.Pool.Begin(ctx)
	if err != nil {
		return fmt.Errorf("begin tx: %w", err)
	}
	defer tx.Rollback(ctx)

	if _, err := tx.Exec(ctx, "SELECT set_config('app.current_org_id', $1, true)", orgID); err != nil {
		return fmt.Errorf("set tenant context: %w", err)
	}

	if err := fn(tx); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

func (r *PostgresRepo) ListCampuses(ctx context.Context, orgID string) ([]domain.Campus, error) {
	var campuses []domain.Campus
	err := r.WithTenantTx(ctx, orgID, func(tx pgx.Tx) error {
		rows, err := tx.Query(ctx, `
			SELECT id::text, organization_id::text, code, name,
			       COALESCE(center_lat, 0), COALESCE(center_lon, 0),
			       current_version, updated_at
			FROM campuses
			ORDER BY name ASC
		`)
		if err != nil {
			return err
		}
		defer rows.Close()

		for rows.Next() {
			var c domain.Campus
			if err := rows.Scan(
				&c.ID, &c.OrganizationID, &c.Code, &c.Name,
				&c.CenterLat, &c.CenterLon, &c.CurrentVersion, &c.UpdatedAt,
			); err != nil {
				return err
			}
			campuses = append(campuses, c)
		}
		return rows.Err()
	})
	return campuses, err
}

func (r *PostgresRepo) ListBuildingsByCampus(ctx context.Context, orgID, campusID string) ([]domain.Building, error) {
	var buildings []domain.Building
	err := r.WithTenantTx(ctx, orgID, func(tx pgx.Tx) error {
		rows, err := tx.Query(ctx, `
			SELECT id::text, campus_id::text, code, name, total_floors, height_meters,
			       COALESCE(origin_lat, 0), COALESCE(origin_lon, 0), true_north_rotation_deg,
			       COALESCE(ifc_global_id, ''), COALESCE(tileset_url, '')
			FROM buildings
			WHERE campus_id = $1::uuid
			ORDER BY code ASC
		`, campusID)
		if err != nil {
			return err
		}
		defer rows.Close()

		for rows.Next() {
			var b domain.Building
			if err := rows.Scan(
				&b.ID, &b.CampusID, &b.Code, &b.Name,
				&b.TotalFloors, &b.HeightMeters,
				&b.OriginLat, &b.OriginLon, &b.TrueNorthRotationDeg,
				&b.IfcGlobalID, &b.TilesetURL,
			); err != nil {
				return err
			}
			buildings = append(buildings, b)
		}
		return rows.Err()
	})
	return buildings, err
}

func (r *PostgresRepo) ListFloorsByBuilding(ctx context.Context, orgID, buildingID string) ([]domain.Floor, error) {
	var floors []domain.Floor
	err := r.WithTenantTx(ctx, orgID, func(tx pgx.Tx) error {
		rows, err := tx.Query(ctx, `
			SELECT id::text, building_id::text, floor_number, code, name,
			       elevation_meters, height_meters,
			       COALESCE(ifc_global_id, ''), COALESCE(addressable_bundle_url, ''),
			       bundle_size_bytes, COALESCE(bundle_sha256, '')
			FROM floors
			WHERE building_id = $1::uuid
			ORDER BY floor_number ASC
		`, buildingID)
		if err != nil {
			return err
		}
		defer rows.Close()

		for rows.Next() {
			var f domain.Floor
			if err := rows.Scan(
				&f.ID, &f.BuildingID, &f.FloorNumber, &f.Code, &f.Name,
				&f.ElevationMeters, &f.HeightMeters,
				&f.IfcGlobalID, &f.AddressableBundleURL,
				&f.BundleSizeBytes, &f.BundleSHA256,
			); err != nil {
				return err
			}
			floors = append(floors, f)
		}
		return rows.Err()
	})
	return floors, err
}

func (r *PostgresRepo) SearchRooms(ctx context.Context, orgID, query string) ([]domain.Room, error) {
	var rooms []domain.Room
	err := r.WithTenantTx(ctx, orgID, func(tx pgx.Tx) error {
		rows, err := tx.Query(ctx, `
			SELECT id::text, floor_id::text, building_id::text, room_number, name, room_type,
			       is_accessible, COALESCE(centroid_lat, 0), COALESCE(centroid_lon, 0),
			       COALESCE(ifc_global_id, '')
			FROM rooms
			WHERE room_number ILIKE '%' || $1 || '%'
			   OR name ILIKE '%' || $1 || '%'
			   OR search_vector @@ plainto_tsquery('simple', $1)
			ORDER BY room_number ASC
			LIMIT 50
		`, query)
		if err != nil {
			return err
		}
		defer rows.Close()

		for rows.Next() {
			var rm domain.Room
			if err := rows.Scan(
				&rm.ID, &rm.FloorID, &rm.BuildingID, &rm.RoomNumber, &rm.Name, &rm.RoomType,
				&rm.IsAccessible, &rm.CentroidLat, &rm.CentroidLon, &rm.IfcGlobalID,
			); err != nil {
				return err
			}
			rooms = append(rooms, rm)
		}
		return rows.Err()
	})
	return rooms, err
}
