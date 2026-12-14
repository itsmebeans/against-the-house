"""Export the spreadsheet's data tabs to data/game_data.json, which the game reads.

Usage:  python tools/export_data.py
Requires: pip install openpyxl
The game only reads the JSON, so a release build never needs the spreadsheet.
"""
import json
import os
import sys

import openpyxl

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
XLSX = os.path.join(ROOT, "Against the House Spreadsheet.xlsx")
OUT = os.path.join(ROOT, "data", "game_data.json")

# tab name -> (json key, id column or None for a plain list)
TABLES = {
    "Currencies": ("currencies", "id"),
    "Card Catalogue": ("cards", "id"),
    "Games": ("games", "id"),
    "Packs": ("packs", "id"),
    "Card Modifiers": ("card_modifiers", None),
    "Game Stats": ("game_stats", None),
    "Dialogue": ("dialogue", None),
    "Locked Modifiers": ("locked_modifiers", None),
    "Wheel Slivers": ("wheel_slivers", None),
}


def clean(v):
    if isinstance(v, str):
        s = v.strip()
        if s.upper() == "TRUE":
            return True
        if s.upper() == "FALSE":
            return False
        return s
    if isinstance(v, float) and v.is_integer():
        return int(v)
    return v


def read_rows(ws):
    """Rows as dicts. The header row is the first row whose first cell is a lowercase id-like word."""
    rows = list(ws.iter_rows(values_only=True))
    header_idx = None
    for i, row in enumerate(rows):
        first = row[0] if row else None
        if isinstance(first, str) and first.strip() and first.strip() == first.strip().lower() and " " not in first.strip():
            header_idx = i
            break
    if header_idx is None:
        raise ValueError(f"No header row found in tab '{ws.title}'")
    headers = [str(h).strip() if h is not None else None for h in rows[header_idx]]
    out = []
    for row in rows[header_idx + 1:]:
        if row is None or all(v is None or (isinstance(v, str) and not v.strip()) for v in row):
            continue
        item = {}
        for h, v in zip(headers, row):
            if h:
                item[h] = clean(v) if v is not None else ""
        out.append(item)
    return out


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else XLSX   # optional: export from another copy
    wb = openpyxl.load_workbook(src, data_only=True)
    data = {}
    cfg = {}
    for row in read_rows(wb["Config"]):
        cfg[row["key"]] = row["value"]
    data["config"] = cfg
    for tab, (key, id_col) in TABLES.items():
        rows = read_rows(wb[tab])
        if id_col:
            table = {}
            for r in rows:
                rid = str(r[id_col])
                if rid in table:
                    sys.exit(f"Duplicate id '{rid}' in tab '{tab}'")
                table[rid] = r
            data[key] = table
        else:
            data[key] = rows
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, ensure_ascii=False)
    counts = {k: len(v) for k, v in data.items()}
    print(f"Wrote {os.path.relpath(OUT, ROOT)}: {counts}")


if __name__ == "__main__":
    main()
