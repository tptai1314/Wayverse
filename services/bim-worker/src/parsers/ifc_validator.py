"""
Stage 1: IFC Validation (Schema, Units, Georeferencing, Entity Checks)
"""
from dataclasses import dataclass, field
from typing import List, Optional, Dict, Any
import ifcopenshell
import ifcopenshell.util.unit as ifc_unit


SUPPORTED_SCHEMAS = {"IFC4X3", "IFC4X3_ADD2", "IFC4", "IFC2X3"}


@dataclass
class ValidationReport:
    is_valid: bool
    schema: str
    unit_scale_to_meters: float
    has_georeferencing: bool
    site_lat_lon: Optional[Dict[str, float]] = None
    entity_counts: Dict[str, int] = field(default_factory=dict)
    warnings: List[str] = field(default_factory=list)
    errors: List[str] = field(default_factory=list)

    def to_dict(self) -> Dict[str, Any]:
        return {
            "is_valid": self.is_valid,
            "schema": self.schema,
            "unit_scale_to_meters": self.unit_scale_to_meters,
            "has_georeferencing": self.has_georeferencing,
            "site_lat_lon": self.site_lat_lon,
            "entity_counts": self.entity_counts,
            "warnings": self.warnings,
            "errors": self.errors,
        }


def _dms_to_decimal(dms) -> Optional[float]:
    if not dms or len(dms) < 3:
        return None
    deg, minutes, sec = dms[0], dms[1], dms[2]
    millionth = dms[3] if len(dms) > 3 else 0
    sign = -1 if deg < 0 else 1
    return sign * (abs(deg) + abs(minutes) / 60.0 + (abs(sec) + abs(millionth) / 1e6) / 3600.0)


def validate_ifc(file_path: str) -> ValidationReport:
    errors: List[str] = []
    warnings: List[str] = []

    try:
        model = ifcopenshell.open(file_path)
    except Exception as exc:
        return ValidationReport(
            is_valid=False,
            schema="UNKNOWN",
            unit_scale_to_meters=1.0,
            has_georeferencing=False,
            errors=[f"Failed to open IFC file: {exc}"],
        )

    schema = getattr(model, "schema", "UNKNOWN")
    if schema not in SUPPORTED_SCHEMAS:
        warnings.append(f"Schema '{schema}' is outside primary targets {sorted(SUPPORTED_SCHEMAS)}.")

    try:
        unit_scale = float(ifc_unit.calculate_unit_scale(model))
    except Exception:
        unit_scale = 1.0
        warnings.append("Could not determine IFC length unit scale; defaulting to 1.0 (meters).")

    # Entity counts
    tracked_types = [
        "IfcSite",
        "IfcBuilding",
        "IfcBuildingStorey",
        "IfcSpace",
        "IfcDoor",
        "IfcStair",
        "IfcStairFlight",
        "IfcTransportElement",
        "IfcWall",
        "IfcSlab",
    ]
    counts: Dict[str, int] = {}
    for t in tracked_types:
        try:
            counts[t] = len(model.by_type(t))
        except RuntimeError:
            counts[t] = 0

    if counts["IfcBuilding"] == 0:
        errors.append("IFC model contains no IfcBuilding entities.")
    if counts["IfcBuildingStorey"] == 0:
        errors.append("IFC model contains no IfcBuildingStorey entities.")
    if counts["IfcSpace"] == 0:
        warnings.append("No IfcSpace entities found; room-level navigation graph will require manual footprints.")

    # Check georeferencing (IfcMapConversion or IfcSite RefLatitude/RefLongitude)
    has_georef = False
    site_lat_lon = None
    try:
        if len(model.by_type("IfcMapConversion")) > 0:
            has_georef = True
    except RuntimeError:
        pass

    sites = model.by_type("IfcSite")
    if sites:
        site = sites[0]
        lat = _dms_to_decimal(getattr(site, "RefLatitude", None))
        lon = _dms_to_decimal(getattr(site, "RefLongitude", None))
        if lat is not None and lon is not None:
            has_georef = True
            site_lat_lon = {
                "lat": round(lat, 7),
                "lon": round(lon, 7),
                "elevation": float(getattr(site, "RefElevation", 0.0) or 0.0),
            }

    if not has_georef:
        warnings.append(
            "No georeferencing (IfcMapConversion or IfcSite RefLatitude/RefLongitude) found; "
            "building origin anchor must be supplied via Admin Portal (ADR-0003)."
        )

    return ValidationReport(
        is_valid=len(errors) == 0,
        schema=schema,
        unit_scale_to_meters=unit_scale,
        has_georeferencing=has_georef,
        site_lat_lon=site_lat_lon,
        entity_counts=counts,
        warnings=warnings,
        errors=errors,
    )
