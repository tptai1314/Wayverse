package main

import (
	"context"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"time"

	"github.com/digitaltwin/core-api/internal/config"
	"github.com/digitaltwin/core-api/internal/domain"
	"github.com/digitaltwin/core-api/internal/handler"
	"github.com/digitaltwin/core-api/internal/repository"
	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"
	"github.com/go-chi/cors"
)

type HealthResponse struct {
	Status    string    `json:"status"`
	Database  string    `json:"database"`
	Version   string    `json:"version"`
	Service   string    `json:"service"`
	Timestamp time.Time `json:"timestamp"`
}

func main() {
	cfg := config.Load()

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	repo, err := repository.NewPostgresRepo(ctx, cfg.DatabaseURL, repository.PoolOptions{
		MaxConns:          cfg.DBMaxConns,
		MinConns:          cfg.DBMinConns,
		MaxConnLifetime:   cfg.DBMaxConnLifetime,
		MaxConnIdleTime:   cfg.DBMaxConnIdleTime,
		HealthCheckPeriod: cfg.DBHealthCheckPeriod,
	})
	dbStatus := "connected"
	if err != nil {
		log.Printf("⚠️  Postgres not reachable on startup (%v); running with DB disconnected", err)
		dbStatus = "disconnected"
	} else {
		defer repo.Close()
		log.Printf("✅ Connected to PostgreSQL/PostGIS successfully")
	}

	campusHandler := &handler.CampusHandler{
		Repo:         repo,
		DefaultOrgID: cfg.DefaultOrgID,
	}

	r := chi.NewRouter()
	r.Use(middleware.RequestID)
	r.Use(middleware.RealIP)
	r.Use(middleware.Logger)
	r.Use(middleware.Recoverer)
	r.Use(middleware.Timeout(60 * time.Second))

	r.Use(cors.Handler(cors.Options{
		AllowedOrigins:   []string{"https://*", "http://*"},
		AllowedMethods:   []string{"GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"},
		AllowedHeaders:   []string{"Accept", "Authorization", "Content-Type", "X-CSRF-Token", "X-Tenant-ID"},
		ExposedHeaders:   []string{"Link"},
		AllowCredentials: true,
		MaxAge:           300,
	}))

	r.Get("/healthz", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(HealthResponse{
			Status:    "healthy",
			Database:  dbStatus,
			Version:   "1.0.0-sprint1",
			Service:   "wayverse-core-api",
			Timestamp: time.Now(),
		})
	})

	r.Route("/api/v1", func(r chi.Router) {
		// Real PostGIS-backed spatial hierarchy endpoints
		r.Get("/campuses", campusHandler.ListCampuses)
		r.Get("/campuses/{id}/buildings", campusHandler.ListBuildings)
		r.Get("/buildings/{id}/floors", campusHandler.ListFloors)
		r.Get("/rooms/search", campusHandler.SearchRooms)

		// Offline Package Manifest (Sprint 3 will wire sqlite_builder)
		r.Get("/campuses/{id}/manifest", func(w http.ResponseWriter, r *http.Request) {
			campusID := chi.URLParam(r, "id")
			manifest := map[string]interface{}{
				"manifestVersion":   "1.0.0",
				"campusId":          campusID,
				"version":           1,
				"minimumAppVersion": "1.0.0",
				"database": map[string]interface{}{
					"filename":  "campus.sqlite",
					"sizeBytes": 2048500,
					"sha256":    "pending_sprint3_sqlite_builder",
				},
				"assets": []map[string]interface{}{},
			}
			w.Header().Set("Content-Type", "application/json")
			_ = json.NewEncoder(w).Encode(manifest)
		})

		// Indoor Routing Engine (Sprint 4 will wire real in-memory A*)
		r.Post("/navigation/route", func(w http.ResponseWriter, r *http.Request) {
			var req domain.NavigationRouteRequest
			if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
				http.Error(w, "Invalid request payload", http.StatusBadRequest)
				return
			}
			resp := domain.NavigationRouteResponse{
				RouteID:       "route_" + fmt.Sprintf("%d", time.Now().Unix()),
				TotalDistance: 84.5,
				EstimatedTime: 68.0,
				Waypoints: []domain.NavigationPoint{
					{X: 10.0, Y: 12.0, Z: 0.0, FloorID: "flr_01"},
					{X: 15.0, Y: 12.0, Z: 0.0, FloorID: "flr_01"},
					{X: 15.0, Y: 25.0, Z: 3.5, FloorID: "flr_02"},
				},
				Instructions: []string{
					"Bắt đầu tại điểm xuất phát (Tầng 1)",
					"Đi thẳng dọc hành lang 15m",
					"Sử dụng thang máy lên Tầng 2",
					"Đến đích tại phòng yêu cầu",
				},
			}
			w.Header().Set("Content-Type", "application/json")
			_ = json.NewEncoder(w).Encode(resp)
		})
	})

	log.Printf("🚀 Wayverse Core API running on port %s", cfg.Port)
	if err := http.ListenAndServe(":"+cfg.Port, r); err != nil {
		log.Fatalf("Server stopped: %v", err)
	}
}
