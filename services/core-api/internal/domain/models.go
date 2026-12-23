package domain

import "time"

type Campus struct {
	ID             string    `json:"id"`
	OrganizationID string    `json:"organizationId"`
	Code           string    `json:"code"`
	Name           string    `json:"name"`
	CenterLat      float64   `json:"centerLat"`
	CenterLon      float64   `json:"centerLon"`
	CurrentVersion int       `json:"version"`
	UpdatedAt      time.Time `json:"updatedAt"`
}

type Building struct {
	ID                   string  `json:"id"`
	CampusID             string  `json:"campusId"`
	Code                 string  `json:"code"`
	Name                 string  `json:"name"`
	TotalFloors          int     `json:"totalFloors"`
	HeightMeters         float64 `json:"heightMeters"`
	OriginLat            float64 `json:"originLat"`
	OriginLon            float64 `json:"originLon"`
	TrueNorthRotationDeg float64 `json:"trueNorthRotationDeg"`
	IfcGlobalID          string  `json:"ifcGlobalId,omitempty"`
	TilesetURL           string  `json:"tilesetUrl,omitempty"`
}

type Floor struct {
	ID                   string  `json:"id"`
	BuildingID           string  `json:"buildingId"`
	FloorNumber          int     `json:"floorNumber"`
	Code                 string  `json:"code"`
	Name                 string  `json:"name"`
	ElevationMeters      float64 `json:"elevationMeters"`
	HeightMeters         float64 `json:"heightMeters"`
	IfcGlobalID          string  `json:"ifcGlobalId,omitempty"`
	AddressableBundleURL string  `json:"addressableBundleUrl,omitempty"`
	BundleSizeBytes      int64   `json:"bundleSizeBytes"`
	BundleSHA256         string  `json:"bundleSha256,omitempty"`
}

type Room struct {
	ID           string  `json:"id"`
	FloorID      string  `json:"floorId"`
	BuildingID   string  `json:"buildingId"`
	RoomNumber   string  `json:"roomNumber"`
	Name         string  `json:"name"`
	RoomType     string  `json:"roomType"`
	IsAccessible bool    `json:"isAccessible"`
	CentroidLat  float64 `json:"centroidLat"`
	CentroidLon  float64 `json:"centroidLon"`
	IfcGlobalID  string  `json:"ifcGlobalId,omitempty"`
}

type NavigationRouteRequest struct {
	FromNodeID string `json:"fromNodeId"`
	ToNodeID   string `json:"toNodeId"`
	Profile    string `json:"profile"` // NORMAL, ACCESSIBLE, AVOID_STAIRS
}

type NavigationPoint struct {
	X       float64 `json:"x"`
	Y       float64 `json:"y"`
	Z       float64 `json:"z"`
	FloorID string  `json:"floorId"`
}

type NavigationRouteResponse struct {
	RouteID       string            `json:"routeId"`
	TotalDistance float64           `json:"totalDistanceMeters"`
	EstimatedTime float64           `json:"estimatedSeconds"`
	Waypoints     []NavigationPoint `json:"waypoints"`
	Instructions  []string          `json:"instructions"`
}
