#!/usr/bin/env python3
"""Find a freely licensed reference image on Wikimedia Commons for each taxon.

Usage:
    python3 -I Tools/fetch_reference_images.py [--no-search] [--gbif-first] OUT_DIR "Euglena" "Lacrymaria=Lacrymaria olor ciliate" ...

For every taxon it looks in the Commons category of that name, then at photos
attached to GBIF occurrence records of the taxon (exact name matches only),
then searches Commons (files only, optionally with the words after "=";
skipped with --no-search), keeps the first bitmap whose
licence is public domain or Creative Commons (CC0, CC BY, CC BY-SA), downloads
a 480-pixel-wide thumbnail into OUT_DIR, and appends a record to
OUT_DIR/references.json:

    {"taxon", "title", "page", "thumbnail", "file", "license", "artist"}

The thumbnails are only looked at to read off the body shape (widths along
the body, appendages, organelles) for Microbe/SpeciesData.json; they are not
shipped with the app. The licence and author end up in the species' credits.
"""

import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://commons.wikimedia.org/w/api.php"
# Wikimedia asks automated clients for a descriptive User-Agent.
HEADERS = {"User-Agent": "MicrobeDiveCatalogTool/0.1 (species reference lookup)"}
FREE = re.compile(r"^(public domain|pd|cc0|cc[ -]by(-sa)?)", re.IGNORECASE)


def get(url, attempts=5):
    """Fetches `url`, politely: a pause before every request, longer ones after a 429."""
    for attempt in range(attempts):
        time.sleep(1.5 * (2 ** attempt) if attempt else 1.0)
        request = urllib.request.Request(url, headers=HEADERS)
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            if error.code != 429 or attempt == attempts - 1:
                raise


def search(taxon, words=None, category=None, categories_only=False, gbif_first=False):
    # With gbif_first, observation photos are tried before the category (whose
    # first file is sometimes a chart or a lab photo rather than the organism).
    if gbif_first:
        record = from_gbif(taxon)
        if record:
            return record
    # The taxon's own Commons category is tried first: it is curated and does
    # not depend on the full-text search service, which is often too busy.
    record = from_category(taxon, category or taxon)
    if record:
        return record
    # GBIF: photos attached to specimen and observation records, each with its
    # own licence – often microscope images from research collections.
    record = from_gbif(taxon)
    if record or categories_only:
        return record
    # A taxon name shared with another group (Lacrymaria is also a mushroom)
    # needs its own search words, given as "Taxon=words".
    for words in ([words] if words else [f"{taxon} microscope", taxon]):
        record = search_once(taxon, words)
        if record:
            return record
    return None


def from_category(taxon, category):
    query = {
        "action": "query", "format": "json", "generator": "categorymembers",
        "gcmtitle": f"Category:{category}", "gcmtype": "file", "gcmlimit": "30",
        "prop": "imageinfo", "iiprop": "url|extmetadata|mime", "iiurlwidth": "480",
    }
    data = json.loads(get(API + "?" + urllib.parse.urlencode(query)))
    pages = sorted(data.get("query", {}).get("pages", {}).values(), key=lambda p: p.get("title", ""))
    return first_free(taxon, pages)


GBIF = "https://api.gbif.org/v1"
# GBIF gives licences as URLs; only these free ones are kept (no NC or ND).
GBIF_LICENCES = [
    (re.compile(r"publicdomain/zero"), "CC0"),
    (re.compile(r"publicdomain/mark"), "Public domain"),
    (re.compile(r"licenses/by-sa/([\d.]+)"), "CC BY-SA {}"),
    (re.compile(r"licenses/by/([\d.]+)"), "CC BY {}"),
]


def gbif_licence(url):
    """A short licence name for a free GBIF licence URL, else None."""
    for pattern, name in GBIF_LICENCES:
        match = pattern.search(url or "")
        if match:
            return name.format(*match.groups())
    return None


def from_gbif(taxon):
    """The first freely licensed still image among GBIF occurrences of `taxon`."""
    match = json.loads(get(f"{GBIF}/species/match?" + urllib.parse.urlencode({"name": taxon})))
    key = match.get("usageKey")
    # A fuzzy or higher-rank match would give pictures of some other organism.
    if not key or match.get("matchType") not in ("EXACT", "VARIANT"):
        return None
    # Only observations: photos of museum specimens of small soil animals are
    # mostly slide labels, jars and catalogue pages rather than the animal.
    query = {"taxonKey": key, "mediaType": "StillImage", "basisOfRecord": "HUMAN_OBSERVATION", "limit": "50"}
    data = json.loads(get(f"{GBIF}/occurrence/search?" + urllib.parse.urlencode(query)))
    for occurrence in data.get("results", []):
        for media in occurrence.get("media", []):
            identifier = media.get("identifier", "")
            if media.get("type") != "StillImage" or not identifier.startswith("http"):
                continue
            if media.get("format") not in (None, "image/jpeg", "image/png"):
                continue
            # The image's own licence wins over the record's.
            license_name = gbif_licence(media.get("license") or occurrence.get("license"))
            artist = (media.get("creator") or media.get("rightsHolder") or occurrence.get("rightsHolder")
                      or occurrence.get("recordedBy") or occurrence.get("institutionCode") or "").strip()
            if not license_name or not artist:
                continue
            # GBIF's image cache serves a small thumbnail of any occurrence image.
            digest = hashlib.md5(identifier.encode()).hexdigest()
            return {
                "taxon": taxon, "title": f"GBIF occurrence {occurrence['key']}",
                "page": f"https://www.gbif.org/occurrence/{occurrence['key']}",
                "thumbnail": f"{GBIF}/image/cache/480x/occurrence/{occurrence['key']}/media/{digest}",
                "original": identifier, "license": license_name, "artist": artist,
            }
    return None


def search_once(taxon, words):
    query = {
        "action": "query", "format": "json", "generator": "search",
        "gsrsearch": words, "gsrnamespace": "6", "gsrlimit": "20",
        "prop": "imageinfo", "iiprop": "url|extmetadata|mime", "iiurlwidth": "480",
    }
    for wait in (0, 10, 30, 60, 120):
        time.sleep(wait)
        data = json.loads(get(API + "?" + urllib.parse.urlencode(query)))
        # A busy search service answers with an error object rather than an HTTP error.
        if "error" not in data:
            break
    else:
        print(f"{taxon}: search unavailable ({data['error'].get('code')})")
        return None
    pages = sorted(data.get("query", {}).get("pages", {}).values(), key=lambda p: p.get("index", 0))
    return first_free(taxon, pages)


def first_free(taxon, pages):
    """The first JPEG or PNG among `pages` with a free licence, as a record."""
    for page in pages:
        info = (page.get("imageinfo") or [{}])[0]
        if info.get("mime") not in ("image/jpeg", "image/png"):
            continue
        meta = info.get("extmetadata", {})
        license_name = meta.get("LicenseShortName", {}).get("value", "")
        if not FREE.match(license_name.strip()):
            continue
        artist = re.sub(r"<[^>]+>", "", meta.get("Artist", {}).get("value", "")).strip()
        return {
            "taxon": taxon, "title": page["title"], "page": info.get("descriptionurl"),
            "thumbnail": info.get("thumburl"), "license": license_name, "artist": artist,
        }
    return None


def main():
    arguments = sys.argv[1:]
    # --no-search: only look in each taxon's Commons category, which answers
    # quickly; the full-text search can stall for minutes when it is busy.
    categories_only = "--no-search" in arguments
    # --gbif-first: try GBIF observation photos before the Commons category.
    gbif_first = "--gbif-first" in arguments
    out_dir, *taxa = [a for a in arguments if a not in ("--no-search", "--gbif-first")]
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, "references.json")
    records = json.load(open(path)) if os.path.exists(path) else []
    for argument in taxa:
        taxon, _, words = argument.partition("=")
        record = search(taxon, words or None, categories_only=categories_only, gbif_first=gbif_first)
        if record is None:
            print(f"{taxon}: no freely licensed image found")
            continue
        name = re.sub(r"[^A-Za-z0-9]+", "_", taxon) + ".jpg"
        try:
            try:
                image = get(record["thumbnail"])
            except (urllib.error.URLError, TimeoutError):
                # GBIF's thumbnail cache cannot fetch every source; try the original.
                if "original" not in record:
                    raise
                image = get(record["original"])
        except (urllib.error.URLError, TimeoutError) as error:
            # A dead image host should not end the whole run.
            print(f"{taxon}: image could not be downloaded ({error})")
            continue
        with open(os.path.join(out_dir, name), "wb") as f:
            f.write(image)
        record["file"] = name
        records = [r for r in records if r["taxon"] != taxon] + [record]
        print(f"{taxon}: {record['title']} ({record['license']}, {record['artist']})")
        # Save after every taxon so an interrupted run keeps what it found.
        with open(path, "w") as f:
            json.dump(records, f, indent=2, ensure_ascii=False)


if __name__ == "__main__":
    sys.stdout.reconfigure(line_buffering=True)
    main()
