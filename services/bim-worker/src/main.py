"""
BIM Worker: IFC 4.3 Ingestion & Geometry/Topology Processing Service (Sprint 1 PoC)
"""
import argparse
import json
import logging
import os
import sys
import time

# Ensure src directory is on sys.path
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from parsers.ifc_validator import validate_ifc
from parsers.ifc_extractor import extract_bim_hierarchy
from converters.glb_exporter import export_glb_by_storey

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
logger = logging.getLogger("bim-worker")


def process_ifc_file(file_path: str, output_dir: str, organization_id: str = "DEMO_ORG", campus_id: str = "CAMPUS_MAIN") -> bool:
    logger.info("Starting BIM pipeline for: %s (Org=%s, Campus=%s)", file_path, organization_id, campus_id)

    if not os.path.exists(file_path):
        logger.error("IFC file not found: %s", file_path)
        return False

    os.makedirs(output_dir, exist_ok=True)

    # Stage 1: Validation
    logger.info("[Stage 1/5] Validating IFC schema, units, and georeferencing...")
    report = validate_ifc(file_path)
    with open(os.path.join(output_dir, "validation_report.json"), "w", encoding="utf-8") as f:
        json.dump(report.to_dict(), f, indent=2, ensure_ascii=False)

    if not report.is_valid:
        logger.error("IFC validation failed: %s", report.errors)
        return False
    for warn in report.warnings:
        logger.warning("Validation warning: %s", warn)

    # Stage 2 & 4: Extraction & Semantic Mapping
    logger.info("[Stage 2/5] Extracting Building -> Floor -> Space hierarchy & GlobalIds...")
    hierarchy = extract_bim_hierarchy(file_path)
    hierarchy_path = os.path.join(output_dir, "bim_hierarchy.json")
    with open(hierarchy_path, "w", encoding="utf-8") as f:
        json.dump(hierarchy, f, indent=2, ensure_ascii=False)

    logger.info(
        "Extracted %d buildings, %d floors, %d rooms, %d nav elements.",
        len(hierarchy["buildings"]),
        len(hierarchy["floors"]),
        len(hierarchy["rooms"]),
        len(hierarchy["nav_elements"]),
    )

    # Stage 3 & 5: Geometry Processing & GLB Export
    logger.info("[Stage 3/5] Meshing geometry & exporting floor-separated GLB files...")
    glb_dir = os.path.join(output_dir, "glb")
    export_result = export_glb_by_storey(file_path, glb_dir)
    with open(os.path.join(output_dir, "export_summary.json"), "w", encoding="utf-8") as f:
        json.dump(export_result, f, indent=2, ensure_ascii=False)

    logger.info(
        "Exported %d floor GLB(s) covering %d semantic BIM elements.",
        len(export_result["exported_glbs"]),
        export_result["total_mapped_elements"],
    )
    logger.info("BIM PoC pipeline completed successfully! Output directory: %s", output_dir)
    return True


def main():
    parser = argparse.ArgumentParser(description="Wayverse BIM Processing Worker")
    parser.add_argument("--ifc", type=str, help="Path to an IFC 4.3 file to process immediately")
    parser.add_argument("--out", type=str, default="./output", help="Output directory for exported artifacts")
    parser.add_argument("--org", type=str, default="DEMO_ORG", help="Organization ID")
    parser.add_argument("--campus", type=str, default="CAMPUS_MAIN", help="Campus ID")
    args = parser.parse_args()

    if args.ifc:
        ok = process_ifc_file(args.ifc, args.out, args.org, args.campus)
        sys.exit(0 if ok else 1)

    logger.info("BIM Processing Worker started in daemon mode. Waiting for jobs...")
    try:
        while True:
            time.sleep(10)
    except KeyboardInterrupt:
        logger.info("BIM Worker stopped.")


if __name__ == "__main__":
    main()
