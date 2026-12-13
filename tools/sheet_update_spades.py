"""'tooltip label' column (Card Modifiers) + the 2 of Spades cutscene lines (idempotent). Close Excel, then:
    python tools/sheet_update_spades.py  &&  python tools/export_data.py"""
import sys

import openpyxl

X = sys.argv[1] if len(sys.argv) > 1 else "Against the House Spreadsheet.xlsx"
wb = openpyxl.load_workbook(X)

ws = wb["Card Modifiers"]
hdr = {c.value: i + 1 for i, c in enumerate(ws[2]) if c.value}
if "tooltip label" not in hdr:
    col = ws.max_column + 1
    ws.cell(2, col, "tooltip label")
    hdr["tooltip label"] = col
LABELS = {"2_hearts": "Coin Flip: time per flip", "2_spades": "Coin Flip: heads payout",
          "2_diamonds": "Coin Flip: cardboard on a win", "2_clubs": "Coin Flip: chance of heads",
          "2_cups": "Coin Flip: automatic flips", "2_swords": "Coin Flip: refund on tails",
          "2_pentacles": "Coin Flip: coin value", "2_wands": "Coin Flip: karma to force heads"}
for r in range(3, ws.max_row + 1):
    cid = ws.cell(r, hdr["card_id"]).value
    if cid in LABELS and not ws.cell(r, hdr["tooltip label"]).value:
        ws.cell(r, hdr["tooltip label"], LABELS[cid])
ws.cell(1, 1, str(ws.cell(1, 1).value).split(" tooltip label =")[0]
        + " tooltip label = what the card modifies, shown in the Collection's card tooltip (the current value goes under it).")

ws = wb["Dialogue"]
have = {ws.cell(r, 1).value for r in range(3, ws.max_row + 1)}
for row in [("spades_01", "spades_offer", 1, "man", "If you're really going to do this... let me help you.", "After your 10th coin flip, still at the coin"),
            ("spades_02", "spades_give", 1, "man", "Here. More bang for your buck.", "Then he places the 2 of Spades"),
            ("spades_03", "spades_explain", 1, "man", "The suit of strength. Power. If you're looking for bigger payouts, grab some Spades.", "While you hold the 2 of Spades")]:
    if row[0] not in have:
        ws.append(list(row))

ws = wb["Decisions"]
done = {ws.cell(r, 2).value for r in range(2, ws.max_row + 1)}
for d in [("2026-12-13", "2 of Spades cutscene", "After 10 coin flips (any kind) he gives you the 2 of Spades. Play (DEBUG) skips it."),
          ("2026-12-13", "Collection tooltips", "Bespoke panel: card name, 'tooltip label' (Card Modifiers), current value with units, copy pips.")]:
    if d[1] not in done:
        ws.append(list(d))
wb.save(X)
print("updated", X)
