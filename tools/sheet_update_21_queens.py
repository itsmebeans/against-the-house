"""21: Double Down (Queen of Pentacles) and Split (Queen of Swords) (idempotent). Close Excel, then:
    python tools/sheet_update_21_queens.py  &&  python tools/export_data.py

- Locked Modifiers: split unlocked by q_swords, double_down by q_pentacles.
- Card Modifiers (for the Collection tooltip and the game): double_mult x2..x5, split_hands 2..5.
- Game Stats: ante (the wager per hand, now there are no wager controls).
"""
import sys

import openpyxl

X = sys.argv[1] if len(sys.argv) > 1 else "Against the House Spreadsheet.xlsx"
wb = openpyxl.load_workbook(X)


def header(ws, first):
    r = next(r for r in range(1, 6) if ws.cell(r, 1).value == first)
    return r, {ws.cell(r, c).value: c for c in range(1, ws.max_column + 1) if ws.cell(r, c).value}


ws = wb["Locked Modifiers"]
hr, h = header(ws, "game")
for r in range(hr + 1, ws.max_row + 1):
    if ws.cell(r, h["game"]).value != "twenty_one":
        continue
    mid = ws.cell(r, h["id"]).value
    if mid == "split":
        ws.cell(r, h["unlocked_by"]).value = "q_swords"
        ws.cell(r, h["status"]).value = "Built"
        ws.cell(r, h["description"]).value = ("Split a pair into two hands (one more ante). More Queens of Swords add free "
                                              "hands of the same rank, which pay out but cost nothing.")
    elif mid == "double_down":
        ws.cell(r, h["unlocked_by"]).value = "q_pentacles"
        ws.cell(r, h["status"]).value = "Built"
        ws.cell(r, h["description"]).value = ("On a hand's first two cards: raise the bet to x2 (x3, x4, x5 with more Queens "
                                              "of Pentacles) for exactly one more card.")

ws = wb["Game Stats"]
rows = {(ws.cell(r, 1).value, ws.cell(r, 2).value): r for r in range(3, ws.max_row + 1)}
for g, st, v, note in [("twenty_one", "ante", 5, "The wager per hand ($). Splitting costs one more; doubling raises a hand's bet"),
                       ("twenty_one", "double_mult", 0, "A Double Down raises the bet to this x the ante (0 = locked; Queen of Pentacles)"),
                       ("twenty_one", "split_hands", 0, "Hands a split makes from a pair: the 2nd costs an ante, the rest are free "
                                                        "(0 = locked; Queen of Swords)")]:
    if (g, st) in rows:
        ws.cell(rows[(g, st)], 3).value = v
        ws.cell(rows[(g, st)], 4).value = note
    else:
        ws.append([g, st, v, note])
if ("twenty_one", "max_wager") in rows:
    ws.cell(rows[("twenty_one", "max_wager")], 4).value = "Unused since the wager controls went (see ante)"

ws = wb["Card Modifiers"]
hr, h = header(ws, "card_id")
at = {(ws.cell(r, h["card_id"]).value, ws.cell(r, h["stat"]).value): r for r in range(hr + 1, ws.max_row + 1)}
for cid, st, levels, note, name, fmt, tip in [
        ("q_pentacles", "double_mult", [0, 2, 3, 4, 5], "Double / Triple / Quadruple / Quintuple Down: the bet becomes "
         "this x the ante, for exactly one more card", "Double Down", "mult", "21: Double Down"),
        ("q_swords", "split_hands", [0, 2, 3, 4, 5], "Hands a split makes from a pair (the 2nd costs an ante, the rest "
         "are free copies of the same rank, random suit)", "Split", "hands", "21: Split")]:
    r = at.get((cid, st)) or ws.max_row + 1
    vals = {"card_id": cid, "game": "twenty_one", "stat": st, "L0": levels[0], "L1": levels[1], "L2": levels[2],
            "L3": levels[3], "L4": levels[4], "active": "TRUE", "notes": note, "name": name, "format": fmt,
            "tooltip label": tip}
    for k, v in vals.items():
        ws.cell(r, h[k]).value = v

ws = wb["Card Catalogue"]
hr, h = header(ws, "id")
for r in range(hr + 1, ws.max_row + 1):
    cid = ws.cell(r, h["id"]).value
    if cid == "q_pentacles":
        ws.cell(r, h["linked_game"]).value = "twenty_one"
        ws.cell(r, h["effect_summary"]).value = "21: unlocks Double Down; more copies make it Triple / Quadruple / Quintuple"
        ws.cell(r, h["status"]).value = "Built"
    elif cid == "q_swords":
        ws.cell(r, h["linked_game"]).value = "twenty_one"
        ws.cell(r, h["effect_summary"]).value = "21: unlocks Split; more copies add free hands to each split"
        ws.cell(r, h["status"]).value = "Built"

ws = wb["Decisions"]
done = {ws.cell(r, 2).value: r for r in range(2, ws.max_row + 1)}
d = ("2026-12-14", "21 buttons, Double Down, Split",
     "21's wager and stats windows are gone: four buttons (Stay, Hit, Double Down, Split; locked = padlock + ?), "
     "click the felt to deal, fixed ante $5. Double Down (Queen of Pentacles): first two cards of any hand, bet x2/x3/x4/x5 "
     "for one card. Split (Queen of Swords): pairs of the same rank, re-split any number of times; 2-5 hands per split, "
     "the 2nd costs an ante, the rest are free (pay out if they win, cost nothing if they lose). Split aces get one card "
     "each. 21 after a split is not Blackjack. Double after split allowed.")
if d[1] in done:
    ws.cell(done[d[1]], 3).value = d[2]
else:
    ws.append(list(d))
wb.save(X)
print("updated", X)
