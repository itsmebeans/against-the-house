"""21: Ante Chips (Queen of Diamonds) and Blackjack payout (Queen of Spades) (idempotent). Close Excel, then:
    python tools/sheet_update_21_ante.py  &&  python tools/export_data.py

- Game Stats: ante -> top_ante, the highest Ante Chip you may pick ($5 / 25 / 100 / 500 / 1000; the chips
  themselves are fixed, art/models/ante_chips.glb).
- Card Modifiers: q_diamonds top_ante, q_spades bj_payout (3:2, 2:1, 3:1, 4:1, 5:1).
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
note = ("Highest Ante Chip you may pick before a deal ($5 / 25 / 100 / 500 / 1000; Queen of Diamonds). The ante "
        "is locked in for the hand; splits and Double Downs scale with it")
if ("twenty_one", "ante") in rows:
    r = rows[("twenty_one", "ante")]
    ws.cell(r, 2).value = "top_ante"
    ws.cell(r, 3).value = 5
    ws.cell(r, 4).value = note
elif ("twenty_one", "top_ante") not in rows:
    ws.append(["twenty_one", "top_ante", 5, note])
for (g, st), r in rows.items():
    if g == "twenty_one" and st == "bj_payout":
        ws.cell(r, 4).value = "21 in your first two cards pays this x the ante (1.5 = 3 to 2; Queen of Spades)"
    if g == "twenty_one" and st == "double_mult":
        ws.cell(r, 4).value = "A Double Down raises the bet to this x the ante (0 = locked; Queen of Pentacles)"

ws = wb["Card Modifiers"]
hr, h = header(ws, "card_id")
at = {(ws.cell(r, h["card_id"]).value, ws.cell(r, h["stat"]).value): r for r in range(hr + 1, ws.max_row + 1)}
for cid, st, levels, note, name, fmt, tip in [
        ("q_diamonds", "top_ante", [5, 25, 100, 500, 1000], "Highest Ante Chip: pick any chip up to this before each "
         "deal (arrows by the ante circle)", "Ante", "cash", "21: Highest Ante"),
        ("q_spades", "bj_payout", [1.5, 2, 3, 4, 5], "Blackjack (21 in your first two cards) pays this x the ante",
         "Blackjack Pays", "odds", "21: Blackjack Pays")]:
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
    if cid == "q_diamonds":
        ws.cell(r, h["linked_game"]).value = "twenty_one"
        ws.cell(r, h["effect_summary"]).value = "21: bigger Ante Chips ($25 / 100 / 500 / 1000)"
        ws.cell(r, h["status"]).value = "Built"
    elif cid == "q_spades":
        ws.cell(r, h["linked_game"]).value = "twenty_one"
        ws.cell(r, h["effect_summary"]).value = "21: Blackjack pays more (2 to 1 / 3 to 1 / 4 to 1 / 5 to 1)"
        ws.cell(r, h["status"]).value = "Built"

ws = wb["Decisions"]
done = {ws.cell(r, 2).value: r for r in range(2, ws.max_row + 1)}
d = ("2026-12-14", "21 Ante Chips, Blackjack payout",
     "Queen of Diamonds: Ante Chips $5 / 25 / 100 / 500 / 1000 (1 more per copy), picked with arrows by a white circle "
     "on the felt before each deal and locked in for the hand; splits and Double Downs scale with it. Queen of Spades: "
     "Blackjack pays 3 to 2 / 2 to 1 / 3 to 1 / 4 to 1 / 5 to 1. Felt reads 'Blackjack pays X to Y - Dealer stays on "
     "soft 17' on one line, and follows the payout.")
if d[1] in done:
    ws.cell(done[d[1]], 3).value = d[2]
else:
    ws.append(list(d))
wb.save(X)
print("updated", X)
