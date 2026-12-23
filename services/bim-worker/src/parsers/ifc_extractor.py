"""
Stage 2 & 4: IFC Parsing & Semantic Mapping (GlobalId Continuity)
Extracts Site -> Building -> Storey -> Space, Door, Stair, Elevator hierarchy.
"""
from typing import Dict, Any, List, Optional
import ifcopenshell
import ifcopenshell.util.element as ifc_element
import ifcopenshell.util.placement as ifc_placement
import ifcopenshell.util.unit as ifc_unit


def _get_local_xyz(entity, unit_scale: float) -> Dict[str, float]:
    try:
        if getattr(entity, "ObjectPlacement", None) is None:
            return {"x": 0.0, "y": 0.0, "z": 0.0}
        matrix = ifc_placement.get_local_placement(entity.ObjectPlacement)
        return {
            "x": round(float(matrix[0][3]) * unit_scale, 4),
            "y": round(float(matrix[1][3]) * unit_scale, 4),
            "z": round(float(matrix[2][3]) * unit_scale, 4),
        }
    except Exception:
        return {"x": 0.0, "y": 0.0, "z": 0.0}


def _get_psets_safe(entity) -> Dict[str, Any]:
    try:
        psets = ifc_element.get_psets(entity)
        # Ensure JSON serializable
        clean: Dict[str, Any] = {}
        for pset_name, props in psets.items():
            if isinstance(props, dict):
                clean[pset_name] = {
                    k: v for k, v in props.items()
                    if isinstance(v, (str, int, float, bool, type(None)))
                }
        return clean
    except Exception:
        return {}


def _get_storey_for_element(entity) -> Optional[str]:
    try:
        container = ifc_element.get_container(entity)
        if container and container.is_a("IfcBuildingStorey"):
            return container.GlobalId
    except Exception:
        pass
    return None


def extract_bim_hierarchy(file_path: str) -> Dict[str, Any]:
    model = ifcopenshell.open(file_path)
    try:
        unit_scale = float(ifc_unit.calculate_unit_scale(model))
    except Exception:
        unit_scale = 1.0

    buildings_out: List[Dict[str, Any]] = []
    storeys_out: List[Dict[str, Any]] = []
    rooms_out: List[Dict[str, Any]] = []
    elements_out: List[Dict[str, Any]] = []

    # 1. Buildings
    for bld in model.by_type("IfcBuilding"):
        buildings_out.append({
            "ifc_global_id": bld.GlobalId,
            "name": bld.Name or "Unnamed Building",
            "description": getattr(bld, "Description", "") or "",
            "local_origin": _get_local_xyz(bld, unit_scale),
            "psets": _get_psets_safe(bld),
        })

    # 2. Storeys (Floors)
    raw_storeys = model.by_type("IfcBuildingStorey")
    raw_storeys_sorted = sorted(
        raw_storeys,
        key=lambda s: float(getattr(s, "Elevation", 0.0) or 0.0),
    )

    storey_index_map: Dict[str, int] = {}
    for idx, storey in enumerate(raw_storeys_sorted, start=1):
        elevation_m = round(float(getattr(storey, "Elevation", 0.0) or 0.0) * unit_scale, 4)
        parent_bld = None
        for rel in getattr(storey, "Decomposes", []):
            if rel.RelatingObject and rel.RelatingObject.is_a("IfcBuilding"):
                parent_bld = rel.RelatingObject.GlobalId
                break

        storey_index_map[storey.GlobalId] = idx
        storeys_out.append({
            "ifc_global_id": storey.GlobalId,
            "building_ifc_global_id": parent_bld or (buildings_out[0]["ifc_global_id"] if buildings_out else None),
            "floor_number": idx,
            "name": storey.Name or f"Floor {idx}",
            "elevation_meters": elevation_m,
            "psets": _get_psets_safe(storey),
        })

    # 3. Spaces (Rooms)
    for space in model.by_type("IfcSpace"):
        floor_gid = _get_storey_for_element(space)
        if not floor_gid:
            for rel in getattr(space, "Decomposes", []):
                if rel.RelatingObject and rel.RelatingObject.is_a("IfcBuildingStorey"):
                    floor_gid = rel.RelatingObject.GlobalId
                    break

        rooms_out.append({
            "ifc_global_id": space.GlobalId,
            "floor_ifc_global_id": floor_gid,
            "room_number": space.Name or space.GlobalId[:8],
            "name": getattr(space, "LongName", None) or space.Name or "Unnamed Space",
            "room_type": str(getattr(space, "ObjectType", None) or "SPACE"),
            "local_position": _get_local_xyz(space, unit_scale),
            "psets": _get_psets_safe(space),
        })

    # 4. Navigation-relevant BIM elements (Doors, Stairs, Elevators)
    nav_classes = ["IfcDoor", "IfcStair", "IfcStairFlight", "IfcTransportElement"]
    for cls_name in nav_classes:
        try:
            entities = model.by_type(cls_name)
        except RuntimeError:
            continue

        for ent in entities:
            elements_out.append({
                "ifc_global_id": ent.GlobalId,
                "ifc_class": ent.is_a(),
                "name": ent.Name or cls_name,
                "floor_ifc_global_id": _get_storey_for_element(ent),
                "local_position": _get_local_xyz(ent, unit_scale),
                "psets": _get_psets_safe(ent),
            })

    return {
        "schema": model.schema,
        "unit_scale_to_meters": unit_scale,
        "buildings": buildings_out,
        "floors": storeys_out,
        "rooms": rooms_out,
        "nav_elements": elements_out,
    }
