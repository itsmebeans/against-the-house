"""The Wheel (Wheel of Fortune, major_10) (idempotent). Close Excel, then:
    python tools/sheet_update_wheel.py  &&  python tools/export_data.py

Adds the "Wheel Slivers" tab: the wheel's slivers in order going round (36 widths of 10 degrees in all).
"""
import sys

import openpyxl
from openpyxl.styles import Font

X = sys.argv[1] if len(sys.argv) > 1 else "Against the House Spreadsheet.xlsx"
wb = openpyxl.load_workbook(X)


def header(ws, first):
    r = next(r for r in range(1, 6) if ws.cell(r, 1).value == first)
    return r, {ws.cell(r, c).value: c for c in range(1, ws.max_column + 1) if ws.cell(r, c).value}


ws = wb["Games"]
hr, h = header(ws, "id")
for r in range(hr + 1, ws.max_row + 1):
    if ws.cell(r, h["id"]).value == "the_wheel":
        ws.cell(r, h["status"], "Built")
        ws.cell(r, h["notes"], "A wheel flat on the table. Click it (or Space) to spin; a flipper at the bottom catches "
                               "the pegs and points at the sliver you win. Slivers: Wheel Slivers tab.")

ws = wb["Card Catalogue"]
hr, h = header(ws, "id")
for r in range(hr + 1, ws.max_row + 1):
    if ws.cell(r, h["id"]).value == "major_10":
        ws.cell(r, h["effect_summary"], "Unlocks The Wheel")
        ws.cell(r, h["status"], "Built")

ws = wb["Game Stats"]
have = {(ws.cell(r, 1).value, ws.cell(r, 2).value) for r in range(3, ws.max_row + 1)}
for row in [("the_wheel", "spin_time", 10, "Seconds from the push to the wheel coming to rest"),
            ("the_wheel", "spin_cost", 0, "Cash to spin. 0 = free (the red slivers are the risk)"),
            ("the_wheel", "catch_chance", 0.25, "Chance a spin ends with a peg caught on the flipper"),
            ("the_wheel", "catch_over_chance", 0.5, "When caught: chance it ticks over to the next sliver (else it swings back)")]:
    if (row[0], row[1]) not in have:
        ws.append(list(row))

# the slivers, in order going round the wheel. type: what it pays (currency + amount, negative = lose)
if "Wheel Slivers" not in wb.sheetnames:
    ws = wb.create_sheet("Wheel Slivers")
    ws.append(["Wheel Slivers - the wheel's slivers in order going round. Widths (10 degrees each) must add up to 36; "
               "the game fills any gap with empty space."])
    ws["A1"].font = Font(bold=True)
    ws.append(["order", "kind", "widths", "currency", "amount", "color", "label", "notes"])
    for c in range(1, 9):
        ws.cell(2, c).font = Font(bold=True)
    minors = [("cups", "glass", "C738DB"), ("swords", "steel", "808594"), ("pentacles", "blood", "9E1A1F"),
              ("wands", "karma", "5C6BF5")]
    order = 1
    for suit, cur, col in minors:
        for row in [("green", 3, "cash", 25, "2E8B3A", "$25", "Win $25"),
                    ("brown", 3, "cardboard", 5, "5E3A1E", "", "Win 5 Cardboard"),
                    ("minor_" + suit, 1, cur, 1, col, "", "Win 1 %s (%s colour)" % (cur.capitalize(), suit.capitalize())),
                    ("empty", 1, "", 0, "1C1714", "", "Nothing"),
                    ("red", 1, "cash", -5, "E8402A", "-$5", "Lose $5")]:
            ws.append([order, row[0], row[1], row[2], row[3], row[4], row[5], row[6]])
            order += 1
    for col, w in zip("ABCDEFGH", (7, 16, 8, 11, 8, 9, 8, 34)):
        ws.column_dimensions[col].width = w

ws = wb["Decisions"]
done = {ws.cell(r, 2).value for r in range(2, ws.max_row + 1)}
for d in [("2026-12-13", "The Wheel", "Wheel of Fortune unlocks it. 36 widths of 10 degrees; slivers 1-3 wide (Wheel Slivers tab). "
                                      "Spin 10s, fast then slowing to a tick-tick-tick. 25% of spins catch a peg on the flipper: "
                                      "50/50 it ticks over or swings back. Base wheel = 4 x (Green3 $25, Brown3 5 Cardboard, "
                                      "Minor1 1 of a Minor currency, Empty1, Red1 lose $5).")]:
    if d[1] not in done:
        ws.append(list(d))
wb.save(X)
print("updated", X)
