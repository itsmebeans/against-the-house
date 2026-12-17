"""Game-wide automation cost (idempotent). Close Excel, then:
    python tools/sheet_update_automation.py  &&  python tools/export_data.py

Config: automation_cost (1) of automation_currency (glass) for every automated roll / deal / spin / flip, in
any game. Shown on each game's automation ON/OFF toggle.
"""
import sys

import openpyxl

X = sys.argv[1] if len(sys.argv) > 1 else "Against the House Spreadsheet.xlsx"
wb = openpyxl.load_workbook(X)
ws = wb["Config"]
rows = {ws.cell(r, 1).value: r for r in range(2, ws.max_row + 1)}
for key, v, note in [("automation_cost", 1, "Game-wide: each automated play (roll / deal / spin / flip) costs this much "
                                            "of automation_currency, on top of the game's own cost. Shown on the toggle"),
                     ("automation_currency", "glass", "Game-wide: what automation is paid in")]:
    if key in rows:
        ws.cell(rows[key], 3).value = note
    else:
        ws.append([key, v, note])

ws = wb["Decisions"]
done = {ws.cell(r, 2).value: r for r in range(2, ws.max_row + 1)}
d = ("2026-12-17", "Automation cost",
     "Game-wide: every automated play (roll / deal / spin / flip) costs 1 Glass on top of the game's own cost; with "
     "too little Glass, automation waits. The cost shows on each game's automation toggle. Cardboard icon: light brown "
     "everywhere.")
if d[1] in done:
    ws.cell(done[d[1]], 3).value = d[2]
else:
    ws.append(list(d))
wb.save(X)
print("updated", X)
