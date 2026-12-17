"""Aesthetic upgrades: Ace of Hearts = Felt Color (idempotent). Close Excel, then:
    python tools/sheet_update_aesthetics.py  &&  python tools/export_data.py

- Game Stats: aesthetics / felt_colors 1 (only Green).
- Card Modifiers: a_hearts felt_colors 1-5 = how many felt colours you may pick from, in order
  Green / Red / Blue / Dark Grey / Purple (Tarot). The felts are art/textures/felt_<id>.png
  (tools/blender/build_felts.py); the names live in scripts/world/felt.gd.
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
note = ("Aesthetics (game-wide, not a game): how many felt colours you can pick from in the Aesthetics menu, in "
        "order Green / Red / Blue / Dark Grey / Purple (Tarot). Ace of Hearts")
if ("aesthetics", "felt_colors") in rows:
    ws.cell(rows[("aesthetics", "felt_colors")], 4).value = note
else:
    ws.append(["aesthetics", "felt_colors", 1, note])

ws = wb["Card Modifiers"]
hr, h = header(ws, "card_id")
at = {(ws.cell(r, h["card_id"]).value, ws.cell(r, h["stat"]).value): r for r in range(hr + 1, ws.max_row + 1)}
r = at.get(("a_hearts", "felt_colors")) or ws.max_row + 1
for k, v in {"card_id": "a_hearts", "game": "aesthetics", "stat": "felt_colors", "L0": 1, "L1": 2, "L2": 3, "L3": 4,
             "L4": 5, "active": "TRUE", "notes": "Felt colours unlocked for every felt in the game (Aesthetics menu: "
             "the Ace of Hearts in your left hand)", "name": "Felt Color", "format": "felt",
             "tooltip label": "Felt Color"}.items():
    ws.cell(r, h[k]).value = v

ws = wb["Card Catalogue"]
hr, h = header(ws, "id")
for r in range(hr + 1, ws.max_row + 1):
    if ws.cell(r, h["id"]).value == "a_hearts":
        ws.cell(r, h["linked_game"]).value = "(aesthetics)"
        ws.cell(r, h["effect_summary"]).value = "Felt Color: unlocks Red / Blue / Dark Grey / Purple (Tarot) felt, game-wide"
        ws.cell(r, h["status"]).value = "Built"

ws = wb["Decisions"]
done = {ws.cell(r, 2).value: r for r in range(2, ws.max_row + 1)}
d = ("2026-12-17", "Aesthetics: Felt Color",
     "Aces are aesthetic upgrades. Ace of Hearts = Felt Color: Green (default), then Red, Blue, Dark Grey, Purple "
     "(Tarot, gold stars) with 1-4 copies; applies to every felt in every game. Once any aesthetic is unlocked, an Ace "
     "of Hearts is always held in your left hand (bottom-left, partly off screen, lower in a game's close-up); "
     "clicking it opens the Aesthetics menu over whatever is on screen: one panel per Ace, arrows either side (no "
     "wrapping), the card name in white and 'Felt Color: Green' in gold.")
if d[1] in done:
    ws.cell(done[d[1]], 3).value = d[2]
else:
    ws.append(list(d))
wb.save(X)
print("updated", X)
