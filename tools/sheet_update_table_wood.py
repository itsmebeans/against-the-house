"""Aesthetic upgrade: Ace of Spades = Table Wood (idempotent). Close Excel, then:
    python tools/sheet_update_table_wood.py  &&  python tools/export_data.py

- Game Stats: aesthetics / table_woods 1 (only Hardwood).
- Card Modifiers: a_spades table_woods 1-5 = how many table woods you may pick from, in order
  Hardwood / Whitewood / Darkwood / Redwood / Rotwood. The woods are art/textures/wood_<id>.png
  (tools/blender/build_woods.py); Rotwood also has its own model (table_segment_rot.glb). The names live in
  scripts/world/table_wood.gd.
"""
import sys

import openpyxl

X = sys.argv[1] if len(sys.argv) > 1 else "Against the House Spreadsheet.xlsx"
wb = openpyxl.load_workbook(X)


def header(ws, first):
    r = next(r for r in range(1, 6) if ws.cell(r, 1).value == first)
    return r, {ws.cell(r, c).value: c for c in range(1, ws.max_column + 1) if ws.cell(r, c).value}


ws = wb["Game Stats"]
rows = {(ws.cell(r, 1).value, ws.cell(r, 2).value): r for r in range(3, ws.max_row + 1)}
note = ("Aesthetics (game-wide, not a game): how many table woods you can pick from in the Aesthetics menu, in "
        "order Hardwood / Whitewood / Darkwood / Redwood / Rotwood. Ace of Spades")
if ("aesthetics", "table_woods") in rows:
    ws.cell(rows[("aesthetics", "table_woods")], 4).value = note
else:
    ws.append(["aesthetics", "table_woods", 1, note])

ws = wb["Card Modifiers"]
hr, h = header(ws, "card_id")
at = {(ws.cell(r, h["card_id"]).value, ws.cell(r, h["stat"]).value): r for r in range(hr + 1, ws.max_row + 1)}
r = at.get(("a_spades", "table_woods")) or ws.max_row + 1
for k, v in {"card_id": "a_spades", "game": "aesthetics", "stat": "table_woods", "L0": 1, "L1": 2, "L2": 3, "L3": 4,
             "L4": 5, "active": "TRUE", "notes": "Table woods unlocked for the whole table (Aesthetics menu: the Ace "
             "of Hearts in your left hand)", "name": "Table Wood", "format": "wood",
             "tooltip label": "Table Wood"}.items():
    ws.cell(r, h[k]).value = v

ws = wb["Card Catalogue"]
hr, h = header(ws, "id")
for r in range(hr + 1, ws.max_row + 1):
    if ws.cell(r, h["id"]).value == "a_spades":
        ws.cell(r, h["linked_game"]).value = "(aesthetics)"
        ws.cell(r, h["effect_summary"]).value = "Table Wood: unlocks Whitewood / Darkwood / Redwood / Rotwood for the table"
        ws.cell(r, h["status"]).value = "Built"

ws = wb["Decisions"]
done = {ws.cell(r, 2).value: r for r in range(2, ws.max_row + 1)}
d = ("2026-12-17", "Aesthetics: Table Wood",
     "Ace of Spades = Table Wood: Hardwood (default), then Whitewood (pale birch), Darkwood (dark brown), Redwood "
     "(deep red) and Rotwood (rotting and mouldy, with chunks rotted out of the planks: its own model) with 1-4 "
     "copies; applies to the whole endless table. Chosen in the Aesthetics menu like the felt.")
if d[1] in done:
    ws.cell(done[d[1]], 3).value = d[2]
else:
    ws.append(list(d))
wb.save(X)
print("updated", X)
