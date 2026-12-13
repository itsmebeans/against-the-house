"""Pack Shop rework + New Suit lines (idempotent). Close Excel, then:
    python tools/sheet_update_packs.py  &&  python tools/export_data.py"""
import sys

import openpyxl

X = sys.argv[1] if len(sys.argv) > 1 else "Against the House Spreadsheet.xlsx"
wb = openpyxl.load_workbook(X)

ws = wb["Packs"]
hdr_row = next(r for r in range(1, 6) if ws.cell(r, 1).value == "id")
hdr = {ws.cell(hdr_row, c).value: c for c in range(1, ws.max_column + 1) if ws.cell(hdr_row, c).value}
for r in range(hdr_row + 1, ws.max_row + 1):
    pid = ws.cell(r, hdr["id"]).value
    if pid == "basic":
        ws.cell(r, hdr["cost"], 10)
        ws.cell(r, hdr["order"], 1)
        ws.cell(r, hdr["unlocked_by"], None)
    elif pid and str(pid).startswith("suited_"):
        suit = str(pid).split("_")[1]
        ws.cell(r, hdr["cost"], 25)
        ws.cell(r, hdr["unlocked_by"], "suit:" + suit)
        ws.cell(r, hdr["notes"], "1 guaranteed %s. Unlocks when you collect your first %s card" % (suit.capitalize(), suit.capitalize()))
    elif pid == "major":
        ws.cell(r, hdr["cost"], 100)
        ws.cell(r, hdr["order"], 99)
        ws.cell(r, hdr["unlocked_by"], None)
note = ("unlocked_by: blank = in the shop from the start; <card id> = owning that card; suit:<suit> = collecting your "
        "first card of that suit. Locked packs are hidden in the shop. order: left to right (Major Arcana last).")
if hdr_row > 1 and "suit:<suit>" not in str(ws.cell(1, 1).value):
    ws.cell(1, 1, note)

ws = wb["Dialogue"]
have = {ws.cell(r, 1).value for r in range(3, ws.max_row + 1)}
for row in [("new_suit_hearts", "new_suit_hearts", 1, "man", "The suit of efficiency. Play more games, rack up more cash. Hearts are for the restless.", "First Hearts card pulled from a pack"),
            ("new_suit_diamonds", "new_suit_diamonds", 1, "man", "The suit of greed. Earn sacred currencies that transcend cash. So pretty, Diamonds, eh?", "First Diamonds card pulled from a pack"),
            ("new_suit_clubs", "new_suit_clubs", 1, "man", "The suit of consistency. Increase your odds to win. For the careful and cautions, collect Clubs.", "First Clubs card pulled from a pack"),
            ("new_suit_spades", "new_suit_spades", 1, "man", "The suit of strength. Power. If you're looking for bigger payouts, grab some Spades.", "First Spades card pulled from a pack (same line as the 2 of Spades scene)")]:
    if row[0] not in have:
        ws.append(list(row))

ws = wb["Decisions"]
done = {ws.cell(r, 2).value for r in range(2, ws.max_row + 1)}
for d in [("2026-12-13", "Pack Shop rework", "Only Basic ($10) and Major Arcana ($100) at the start; locked packs are hidden. "
                                              "Suit packs ($25) unlock with your first card of that suit. Minor packs: their Major card."),
          ("2026-12-13", "Pack opening", "3 full card renders face down; click one to flip it, or Reveal All."),
          ("2026-12-13", "New Suit scenes", "Pulling your first card of a suit: control stops, the card comes to the front, his "
                                            "new_suit_<suit> line, then Continue. One per new suit, several per pack if needed. "
                                            "Minor suits have no lines yet (no scene).")]:
    if d[1] not in done:
        ws.append(list(d))
wb.save(X)
print("updated", X)
