"""21 + Locked Modifiers spreadsheet changes (idempotent). Close Excel, then:
    python tools/sheet_update_21.py  &&  python tools/export_data.py"""
import copy
import sys

import openpyxl

X = sys.argv[1] if len(sys.argv) > 1 else "Against the House Spreadsheet.xlsx"
wb = openpyxl.load_workbook(X)

# --- Locked Modifiers tab
if "Locked Modifiers" not in wb.sheetnames:
    src = wb["Game Stats"]
    ws = wb.create_sheet("Locked Modifiers", wb.sheetnames.index("Card Modifiers") + 1)
    ws["A1"] = ("Game extras the player can see but not use yet. While locked they show with a padlock "
                "(Locked Modifier rule). unlocked_by: blank/TBD = locked, <card id> = own 1 copy, <card id>:<n> = own n copies.")
    ws["A1"].font = copy.copy(src["A1"].font)
    headers = ["game", "id", "name", "unlocked_by", "status", "description"]
    for i, h in enumerate(headers, 1):
        c = ws.cell(2, i, h)
        c._style = copy.copy(src.cell(2, 1)._style)
    for col, w in zip("ABCDEF", (14, 16, 16, 14, 12, 60)):
        ws.column_dimensions[col].width = w
    ws.freeze_panes = "A3"
ws = wb["Locked Modifiers"]
have = {(ws.cell(r, 1).value, ws.cell(r, 2).value) for r in range(3, ws.max_row + 1)}
for row in [("twenty_one", "split", "Split", "TBD", "Planned", "Split a pair into two hands."),
            ("twenty_one", "double_down", "Double Down", "TBD", "Planned", "Double the wager for exactly one more card.")]:
    if row[:2] not in have:
        ws.append(list(row))

# --- Game Stats
ws = wb["Game Stats"]
have = {(ws.cell(r, 1).value, ws.cell(r, 2).value) for r in range(3, ws.max_row + 1)}
for row in [("twenty_one", "max_wager", 10, "Highest wager per hand ($1 steps)"),
            ("twenty_one", "bj_payout", 1.5, "21 in your first two cards pays this x wager (3:2)"),
            ("twenty_one", "win_payout", 1, "Any other win pays this x wager (1:1); push returns the wager"),
            ("twenty_one", "decks", 4, "Decks in the shoe; reshuffled when under 15 cards"),
            ("twenty_one", "dealer_hits_soft_17", 0, "0 = dealer stands on all 17s, 1 = hits soft 17")]:
    if row[:2] not in have:
        ws.append(list(row))

# --- Games
ws = wb["Games"]
hdr = {c.value: i + 1 for i, c in enumerate(ws[1]) if c.value}
for r in range(2, ws.max_row + 1):
    if ws.cell(r, 1).value == "twenty_one":
        ws.cell(r, hdr["status"], "Built")
        ws.cell(r, hdr["notes"], "Blackjack vs the man. Wager up to $10, 21 in two cards pays 3:2, other wins 1:1. "
                                 "Split / Double Down locked (Locked Modifiers tab).")

# --- Decisions / Open Questions
ws = wb["Decisions"]
done = {ws.cell(r, 2).value for r in range(2, ws.max_row + 1)}
for d in [("2026-12-13", "21", "Blackjack with the man as dealer, unlocked by The World. Top-down view like the Dice tray. "
                               "Wager $1-$10; 21 in two cards pays 3:2, other wins 1:1. Split / Double Down come later."),
          ("2026-12-13", "Locked Modifier rule", "Every game shows the extras the player hasn't unlocked yet, with a padlock, "
                                                 "so they can see there's more to earn. Listed in the Locked Modifiers tab."),
          ("2026-12-13", "Dice locks", "Dice menu: locked slots show a padlock; a suit with no dice yet shows \"?\" and \"???\".")]:
    if d[1] not in done:
        ws.append(list(d))
ws = wb["Open Questions"]
done = {ws.cell(r, 1).value for r in range(2, ws.max_row + 1)}
for q in [("21: how many decks, and does the dealer hit soft 17?", "Placeholder: 4 decks, dealer stands on all 17s (Game Stats).", "Open"),
          ("What unlocks Split and Double Down in 21?", "Both TBD in the Locked Modifiers tab.", "Open")]:
    if q[0] not in done:
        ws.append(list(q))
wb.save(X)
print("updated", X)
