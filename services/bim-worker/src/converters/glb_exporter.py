"""
Stage 3 & 5: Geometry Processing & GLB Export (Preserving GlobalId)
Exports floor-separated GLB meshes and a semantic mapping JSON file.
"""
import json
import os
from typing import Dict, Any, List
import numpy as np
import trimesh
import ifcopenshell
import ifcopenshell.geom as ifc_geom
import ifcopenshell.util.element as ifc_element


# Exclude non-navigation clutter (ADR-0004)
EXCLUDED_IFC_CLASSES = {
    "IfcOpeningElement",
    "IfcSpace",
    "IfcReinforcingBar",
    "IfcReinforcingMesh",
    "IfcFastener",
    "IfcMechanicalFastener",
}


def export_glb_by_storey(file_path: str, output_dir: str) -> Dict[str, Any]:
    os.makedirs(output_dir, exist_ok=True)
    model = ifcopenshell.open(file_path)

    settings = ifc_geom.settings()
    settings.set(settings.USE_WORLD_COORDS, True)

    storey_scenes: Dict[str, trimesh.Scene] = {}
    semantic_mapping: List[Dict[str, Any]] = []

    for product in model.by_type("IfcProduct"):
        ifc_class = product.is_a()
        if ifc_class in EXCLUDED_IFC_CLASSES:
            continue
        if getattr(product, "Representation", None) is None:
            continue

        try:
            shape = ifc_geom.create_shape(settings, product)
        except Exception:
            continue

        verts = np.array(shape.geometry.verts, dtype=np.float64).reshape((-1, 3))
        faces = np.array(shape.geometry.faces, dtype=np.int64).reshape((-1, 3))
        if len(verts) == 0 or len(faces) == 0:
            continue

        container = ifc_element.get_container(product)
        floor_gid = container.GlobalId if (container and container.is_a("IfcBuildingStorey")) else "UNASSIGNED"
        floor_name = (container.Name or floor_gid) if container else "UNASSIGNED"

        if floor_gid not in storey_scenes:
            storey_scenes[floor_gid] = trimesh.Scene()

        mesh = trimesh.Trimesh(vertices=verts, faces=faces, process=False)
        node_name = f"{ifc_class}__{product.GlobalId}"
        storey_scenes[floor_gid].add_geometry(mesh, node_name=node_name, geom_name=product.GlobalId)

        semantic_mapping.append({
            "mesh_node_name": node_name,
            "ifc_global_id": product.GlobalId,
            "ifc_class": ifc_class,
            "name": product.Name or "",
            "floor_ifc_global_id": floor_gid,
            "floor_name": floor_name,
            "vertex_count": int(len(verts)),
            "face_count": int(len(faces)),
        })

    exported_files: List[Dict[str, Any]] = []
    for floor_gid, scene in storey_scenes.items():
        safe_name = "".join(c if c.isalnum() or c in ("-", "_") else "_" for c in floor_gid)
        glb_path = os.path.join(output_dir, f"floor_{safe_name}.glb")
        scene.export(glb_path, file_type="glb")
        exported_files.append({
            "floor_ifc_global_id": floor_gid,
            "glb_path": glb_path,
            "size_bytes": os.path.getsize(glb_path),
            "mesh_count": len(scene.geometry),
        })

    mapping_path = os.path.join(output_dir, "semantic_mapping.json")
    with open(mapping_path, "w", encoding="utf-8") as f:
        json.dump(semantic_mapping, f, indent=2, ensure_ascii=False)

    return {
        "exported_glbs": exported_files,
        "semantic_mapping_path": mapping_path,
        "total_mapped_elements": len(semantic_mapping),
    }
