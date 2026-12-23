package handler

import (
	"encoding/json"
	"net/http"

	"github.com/digitaltwin/core-api/internal/domain"
	"github.com/digitaltwin/core-api/internal/repository"
	"github.com/go-chi/chi/v5"
)

type CampusHandler struct {
	Repo         *repository.PostgresRepo
	DefaultOrgID string
}

func (h *CampusHandler) resolveOrgID(r *http.Request) string {
	if orgID := r.Header.Get("X-Tenant-ID"); orgID != "" {
		return orgID
	}
	return h.DefaultOrgID
}

func writeJSON(w http.ResponseWriter, status int, payload interface{}) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(payload)
}

func (h *CampusHandler) ListCampuses(w http.ResponseWriter, r *http.Request) {
	if h.Repo == nil {
		writeJSON(w, http.StatusServiceUnavailable, map[string]string{"error": "database not connected"})
		return
	}
	campuses, err := h.Repo.ListCampuses(r.Context(), h.resolveOrgID(r))
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": err.Error()})
		return
	}
	if campuses == nil {
		campuses = []domain.Campus{}
	}
	writeJSON(w, http.StatusOK, campuses)
}

func (h *CampusHandler) ListBuildings(w http.ResponseWriter, r *http.Request) {
	if h.Repo == nil {
		writeJSON(w, http.StatusServiceUnavailable, map[string]string{"error": "database not connected"})
		return
	}
	campusID := chi.URLParam(r, "id")
	buildings, err := h.Repo.ListBuildingsByCampus(r.Context(), h.resolveOrgID(r), campusID)
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": err.Error()})
		return
	}
	if buildings == nil {
		buildings = []domain.Building{}
	}
	writeJSON(w, http.StatusOK, buildings)
}

func (h *CampusHandler) ListFloors(w http.ResponseWriter, r *http.Request) {
	if h.Repo == nil {
		writeJSON(w, http.StatusServiceUnavailable, map[string]string{"error": "database not connected"})
		return
	}
	buildingID := chi.URLParam(r, "id")
	floors, err := h.Repo.ListFloorsByBuilding(r.Context(), h.resolveOrgID(r), buildingID)
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": err.Error()})
		return
	}
	if floors == nil {
		floors = []domain.Floor{}
	}
	writeJSON(w, http.StatusOK, floors)
}

func (h *CampusHandler) SearchRooms(w http.ResponseWriter, r *http.Request) {
	if h.Repo == nil {
		writeJSON(w, http.StatusServiceUnavailable, map[string]string{"error": "database not connected"})
		return
	}
	q := r.URL.Query().Get("q")
	rooms, err := h.Repo.SearchRooms(r.Context(), h.resolveOrgID(r), q)
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": err.Error()})
		return
	}
	if rooms == nil {
		rooms = []domain.Room{}
	}
	writeJSON(w, http.StatusOK, rooms)
}
