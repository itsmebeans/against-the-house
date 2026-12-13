"""Bones (Dice variant, King of Hearts) (idempotent). Close Excel, then:
    python tools/sheet_update_bones.py  &&  python tools/export_data.py"""
import sys

import openpyxl

X = sys.argv[1] if len(sys.argv) > 1 else "Against the House Spreadsheet.xlsx"
wb = openpyxl.load_workbook(X)


def header(ws, first):
    r = next(r for r in range(1, 6) if ws.cell(r, 1).value == first)
    return r, {ws.cell(r, c).value: c for c in range(1, ws.max_column + 1) if ws.cell(r, c).value}


ws = wb["Games"]
hr, h = header(ws, "id")
for r in range(hr + 1, ws.max_row + 1):
    if ws.cell(r, h["id"]).value == "bones":
        ws.cell(r, h["unlocked_by"], "k_hearts")
        ws.cell(r, h["status"], "Built")
        ws.cell(r, h["notes"], "Dice variant (switch with the arrows in the Dice close-up). Roll a pair: the total goes "
                               "into the bank; a 7 busts it. Pay out any time. Buy-in = the Dice ante for the two dice.")

ws = wb["Card Catalogue"]
hr, h = header(ws, "id")
for r in range(hr + 1, ws.max_row + 1):
    if ws.cell(r, h["id"]).value == "k_hearts":
        ws.cell(r, h["effect_summary"], "Unlocks Bones (a Dice variant). More copies do nothing yet")
        ws.cell(r, h["status"], "Built")

ws = wb["Game Stats"]
have = {(ws.cell(r, 1).value, ws.cell(r, 2).value) for r in range(3, ws.max_row + 1)}
for row in [("bones", "point_value", 1, "Cash added to the bank per point rolled (bank += dice total x this)"),
            ("bones", "bust_total", 7, "Rolling this total busts: the bank is lost"),
            ("bones", "returns_ante", 0, "1 = paying out also gives the buy-in back. Game-wide rule: 0 (winnings only)")]:
    if (row[0], row[1]) not in have:
        ws.append(list(row))

ws = wb["Dialogue"]
have = {ws.cell(r, 1).value for r in range(3, ws.max_row + 1)}
if "bones_one_die" not in have:
    ws.append(["bones_one_die", "bones_one_die", 1, "man", "Gonna need another die for that, mate.",
               "Bones: you tried to roll with only one die. Repeats every time"])

ws = wb["Decisions"]
done = {ws.cell(r, 2).value for r in range(2, ws.max_row + 1)}
for d in [("2026-12-13", "Game Variants", "Variants are switched only inside their base game's close-up (left/right arrows). "
                                          "The current one flies off opposite the arrow, the next flies in. The table shows the last one used."),
          ("2026-12-13", "Bones", "King of Hearts unlocks it. Pay the buy-in (Dice ante for the 2 dice) to start a run; each roll "
                                  "adds the total x point_value to the bank; a 7 busts; Payout any time. Pick the 2 dice from your "
                                  "row (suit order). No modifiers yet.")]:
    if d[1] not in done:
        ws.append(list(d))
wb.save(X)
print("updated", X)
