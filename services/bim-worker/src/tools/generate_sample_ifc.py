"""
Synthetic IFC 4.3 Sample Generator for Wayverse Phase 1 PoC.
Generates a valid 2-floor campus building with 4 rooms, walls, slabs, doors,
and a staircase so the BIM pipeline can be verified end-to-end without Revit.
"""
import os
import ifcopenshell
import ifcopenshell.api


def _add_box_geometry(model, body_context, element, x, y, z, dx, dy, dz):
    """Attach an extruded rectangular solid to an IFC product."""
    # Local placement
    placement = model.create_entity(
        "IfcLocalPlacement",
        RelativePlacement=model.create_entity(
            "IfcAxis2Placement3D",
            Location=model.create_entity("IfcCartesianPoint", Coordinates=(float(x), float(y), float(z))),
        ),
    )
    element.ObjectPlacement = placement

    profile = model.create_entity(
        "IfcRectangleProfileDef",
        ProfileType="AREA",
        Position=model.create_entity(
            "IfcAxis2Placement2D",
            Location=model.create_entity("IfcCartesianPoint", Coordinates=(dx / 2.0, dy / 2.0)),
        ),
        XDim=float(dx),
        YDim=float(dy),
    )
    solid = model.create_entity(
        "IfcExtrudedAreaSolid",
        SweptArea=profile,
        Position=model.create_entity(
            "IfcAxis2Placement3D",
            Location=model.create_entity("IfcCartesianPoint", Coordinates=(0.0, 0.0, 0.0)),
        ),
        ExtrudedDirection=model.create_entity("IfcDirection", DirectionRatios=(0.0, 0.0, 1.0)),
        Depth=float(dz),
    )
    shape_rep = model.create_entity(
        "IfcShapeRepresentation",
        ContextOfItems=body_context,
        RepresentationIdentifier="Body",
        RepresentationType="SweptSolid",
        Items=[solid],
    )
    element.Representation = model.create_entity(
        "IfcProductDefinitionShape",
        Representations=[shape_rep],
    )


def generate_sample_building(output_path: str) -> str:
    os.makedirs(os.path.dirname(output_path), exist_ok=True)

    model = ifcopenshell.api.run("project.create_file", version="IFC4X3")
    project = ifcopenshell.api.run("root.create_entity", model, ifc_class="IfcProject", name="Wayverse Demo Campus")
    ifcopenshell.api.run("unit.assign_unit", model)

    context = ifcopenshell.api.run("context.add_context", model, context_type="Model")
    body = ifcopenshell.api.run(
        "context.add_context",
        model,
        context_type="Model",
        context_identifier="Body",
        target_view="MODEL_VIEW",
        parent=context,
    )

    site = ifcopenshell.api.run("root.create_entity", model, ifc_class="IfcSite", name="Main Campus Site")
    site.RefLatitude = (21, 0, 17, 640000)
    site.RefLongitude = (105, 50, 37, 680000)
    site.RefElevation = 12.0

    building = ifcopenshell.api.run("root.create_entity", model, ifc_class="IfcBuilding", name="Building A1")
    storey1 = ifcopenshell.api.run("root.create_entity", model, ifc_class="IfcBuildingStorey", name="Floor 1")
    storey1.Elevation = 0.0
    storey2 = ifcopenshell.api.run("root.create_entity", model, ifc_class="IfcBuildingStorey", name="Floor 2")
    storey2.Elevation = 3.5

    ifcopenshell.api.run("aggregate.assign_object", model, relating_object=project, products=[site])
    ifcopenshell.api.run("aggregate.assign_object", model, relating_object=site, products=[building])
    ifcopenshell.api.run("aggregate.assign_object", model, relating_object=building, products=[storey1, storey2])

    for floor_idx, (storey, z_base) in enumerate([(storey1, 0.0), (storey2, 3.5)], start=1):
        # Floor slab
        slab = ifcopenshell.api.run("root.create_entity", model, ifc_class="IfcSlab", name=f"Slab F{floor_idx}")
        _add_box_geometry(model, body, slab, 0.0, 0.0, z_base - 0.2, 20.0, 12.0, 0.2)
        ifcopenshell.api.run("spatial.assign_container", model, relating_structure=storey, products=[slab])

        # Perimeter North Wall
        wall = ifcopenshell.api.run("root.create_entity", model, ifc_class="IfcWall", name=f"North Wall F{floor_idx}")
        _add_box_geometry(model, body, wall, 0.0, 11.8, z_base, 20.0, 0.2, 3.3)
        ifcopenshell.api.run("spatial.assign_container", model, relating_structure=storey, products=[wall])

        # Two rooms + doors per floor
        for r_idx, (rx, rname) in enumerate([(1.0, f"A{floor_idx}01"), (11.0, f"A{floor_idx}02")], start=1):
            space = ifcopenshell.api.run("root.create_entity", model, ifc_class="IfcSpace", name=rname)
            space.LongName = f"Lecture Room {rname}"
            space.ObjectType = "CLASSROOM"
            _add_box_geometry(model, body, space, rx, 6.0, z_base, 8.0, 5.5, 3.3)
            ifcopenshell.api.run("aggregate.assign_object", model, relating_object=storey, products=[space])

            door = ifcopenshell.api.run("root.create_entity", model, ifc_class="IfcDoor", name=f"Door {rname}")
            _add_box_geometry(model, body, door, rx + 3.5, 5.9, z_base, 1.0, 0.15, 2.2)
            ifcopenshell.api.run("spatial.assign_container", model, relating_structure=storey, products=[door])

        # Elevator & Stair
        elevator = ifcopenshell.api.run("root.create_entity", model, ifc_class="IfcTransportElement", name=f"Elevator F{floor_idx}")
        _add_box_geometry(model, body, elevator, 17.5, 1.0, z_base, 2.0, 2.0, 3.3)
        ifcopenshell.api.run("spatial.assign_container", model, relating_structure=storey, products=[elevator])

    stair = ifcopenshell.api.run("root.create_entity", model, ifc_class="IfcStair", name="Main Staircase A1")
    _add_box_geometry(model, body, stair, 0.5, 1.0, 0.0, 3.0, 4.0, 3.5)
    ifcopenshell.api.run("spatial.assign_container", model, relating_structure=storey1, products=[stair])

    model.write(output_path)
    return output_path


if __name__ == "__main__":
    out = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "samples", "building_a1_ifc43.ifc"))
    path = generate_sample_building(out)
    print(f"Generated sample IFC 4.3 file: {path}")
