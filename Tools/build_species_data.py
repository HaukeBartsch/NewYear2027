#!/usr/bin/env python3
"""Build NewYear2026/Microbe/SpeciesData.json from the species sheets.

Usage:
    python3 -I Tools/build_species_data.py

Reads every Tools/species/*.json (each a list of species records, in journal
order; files are taken in name order), checks them and writes the merged list
to NewYear2026/Microbe/SpeciesData.json, which the app loads at start-up (see
Microbe/SpeciesData.swift and Microbe/Anatomy.swift for the format).

Checks:
  * required fields are present, ids are unique and not taken by the
    hand-drawn species;
  * behaviour, woodland layers, rarity and anatomy part names are known;
  * the body profile has at least three stations;
  * every reference image has a free licence (public domain, CC0, CC BY,
    CC BY-SA) and names its author.
"""

import glob
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHEETS = os.path.join(ROOT, "Tools", "species", "*.json")
OUTPUT = os.path.join(ROOT, "NewYear2026", "Microbe", "SpeciesData.json")

HANDMADE_IDS = {
    "mycelium", "amoeba", "tailedPhage", "filamentousPhage", "envelopedVirus", "roundSpore", "ovalSpore",
    "diatom", "desmid", "heliozoan", "testateAmoeba", "difflugia", "euglypha", "pinnularia", "keratella",
    "tardigrade", "nematode", "vorticella", "ironBacteria", "haematococcus", "melosira", "synedra", "pollen",
    "copepod", "waterMite", "oribatidMite", "springtail", "proturan", "pauropod", "nostoc", "oscillatoria",
    "gloeocapsa", "desmococcus", "trentepohlia", "klebsormidium",
}
REQUIRED = ["id", "title", "icon", "latin", "family", "group", "size", "fact", "radius", "abundance", "behaviour", "anatomy"]
STRATA = {"air", "treetops", "branches", "stems", "ground", "topsoil", "roots", "deepSoil"}
BEHAVIOURS = {"glider", "creeper", "grazer", "ambush", "litterFeeder", "spore", "food"}
RARITIES = {"common", "uncommon", "rare", "veryRare"}
APPENDAGES = {"flagellum", "cilia", "cirri", "spine", "leg", "antenna", "corona", "toes", "pseudopods",
              "filopodia", "tentacle", "bristles", "lobe"}
ORGANELLES = {"nucleus", "macronucleus", "beadedMacronucleus", "contractileVacuole", "foodVacuoles", "chloroplasts",
              "ribbonChloroplast", "pyrenoids", "eyespot", "mitochondria", "granules", "crystals", "gut", "mastax",
              "eyes", "eggs", "oil", "colonies", "storageCells"}
TEXTURES = {"striae", "ribs", "grains", "plates", "dots", "radial", "spiral"}
FREE = re.compile(r"^(public domain|pd|cc0|cc[ -]by(-sa)?)", re.IGNORECASE)


def check(record, where, problems):
    for key in REQUIRED:
        if key not in record:
            problems.append(f"{where}: missing '{key}'")
    if record.get("id") in HANDMADE_IDS:
        problems.append(f"{where}: id '{record['id']}' is taken by a hand-drawn species")
    unknown = set(record.get("abundance", {})) - STRATA
    if unknown:
        problems.append(f"{where}: unknown woodland layers {sorted(unknown)}")
    if record.get("behaviour", {}).get("kind") not in BEHAVIOURS:
        problems.append(f"{where}: unknown behaviour {record.get('behaviour')}")
    if record.get("rarity", "common") not in RARITIES:
        problems.append(f"{where}: unknown rarity {record.get('rarity')}")
    anatomy = record.get("anatomy", {})
    if len(anatomy.get("profile", [])) < 3:
        problems.append(f"{where}: the body profile needs at least three stations")
    for part in anatomy.get("appendages", []):
        if part.get("kind") not in APPENDAGES:
            problems.append(f"{where}: unknown appendage {part.get('kind')}")
    for part in anatomy.get("organelles", []):
        if part.get("kind") not in ORGANELLES:
            problems.append(f"{where}: unknown organelle {part.get('kind')}")
    if "texture" in anatomy and anatomy["texture"].get("kind") not in TEXTURES:
        problems.append(f"{where}: unknown texture {anatomy['texture'].get('kind')}")
    reference = record.get("reference")
    if reference:
        if not FREE.match(reference.get("license", "")):
            problems.append(f"{where}: reference licence '{reference.get('license')}' is not free")
        if not reference.get("artist"):
            problems.append(f"{where}: reference has no author")


def main():
    records, problems, seen = [], [], set()
    for path in sorted(glob.glob(SHEETS)):
        for index, record in enumerate(json.load(open(path, encoding="utf-8"))):
            where = f"{os.path.basename(path)}[{index}] {record.get('id', '?')}"
            check(record, where, problems)
            if record.get("id") in seen:
                problems.append(f"{where}: duplicate id")
            seen.add(record.get("id"))
            records.append(record)
    if problems:
        print("\n".join(problems), file=sys.stderr)
        sys.exit(1)
    with open(OUTPUT, "w", encoding="utf-8") as f:
        json.dump(records, f, indent=1, ensure_ascii=False)
        f.write("\n")
    print(f"Wrote {len(records)} species to {os.path.relpath(OUTPUT, ROOT)}")


if __name__ == "__main__":
    main()
