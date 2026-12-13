"""No-ante-back rule + Coin Flip automation (idempotent). Close Excel, then:
    python tools/sheet_update_auto.py  &&  python tools/export_data.py"""
import sys

import openpyxl

X = sys.argv[1] if len(sys.argv) > 1 else "Against the House Spreadsheet.xlsx"
wb = openpyxl.load_workbook(X)

ws = wb["Game Stats"]
have = {(ws.cell(r, 1).value, ws.cell(r, 2).value) for r in range(3, ws.max_row + 1)}
for g in ("coin_flip", "dice", "twenty_one"):
    if (g, "returns_ante") not in have:
        ws.append([g, "returns_ante", 0, "1 = a win also gives the ante back. Game-wide rule: 0 (winnings only) unless set here"])
for r in range(3, ws.max_row + 1):
    if ws.cell(r, 1).value == "coin_flip" and ws.cell(r, 2).value == "payout_ratio":
        ws.cell(r, 4, "Heads pays coin value x this - winnings only, the coin is not returned (2 of Spades)")
    if ws.cell(r, 1).value == "coin_flip" and ws.cell(r, 2).value == "auto_interval":
        ws.cell(r, 4, "Automation: seconds between automatic flips. 0 = off; tiny = straight after the last flip ends (2 of Cups)")

ws = wb["Card Modifiers"]
hdr = {c.value: i + 1 for i, c in enumerate(ws[2]) if c.value}
for r in range(3, ws.max_row + 1):
    if ws.cell(r, hdr["card_id"]).value == "2_cups" and ws.cell(r, hdr["game"]).value == "coin_flip":
        ws.cell(r, hdr["stat"], "auto_interval")
        for i, v in enumerate([0, 10, 7, 4, 0.01]):
            ws.cell(r, hdr["L%d" % i], v)
        ws.cell(r, hdr["active"], "TRUE")
        ws.cell(r, hdr["name"], "Automation")
        ws.cell(r, hdr["format"], "auto")
        ws.cell(r, hdr["notes"], "Flips on its own on any screen: every 10s / 7s / 4s / as soon as the last flip ends")
ws.cell(1, 1, str(ws.cell(1, 1).value).replace("percent, number)", "percent, auto, number)"))

ws = wb["Decisions"]
done = {ws.cell(r, 2).value for r in range(2, ws.max_row + 1)}
for d in [("2026-12-13", "No ante back", "Game-wide: a win pays only the winnings; the ante is not returned unless a game's "
                                         "returns_ante (Game Stats) is 1. Applies to Coin Flip and 21 (wins, 21s and pushes)."),
          ("2026-12-13", "Coin automation", "2 of Cups: off / every 10s / 7s / 4s / no delay. Runs on any screen or menu."),
          ("2026-12-13", "Off-screen play", "Games not on screen only simulate costs and results. Arriving mid-flip restarts that "
                                            "flip with its animation, so nothing looks missed.")]:
    if d[1] not in done:
        ws.append(list(d))
ws = wb["Open Questions"]
done = {ws.cell(r, 1).value for r in range(2, ws.max_row + 1)}
q = ("21 under the no-ante-back rule", "A 1:1 win now nets $0 and a push loses the wager. Set twenty_one returns_ante = 1 "
     "in Game Stats to give the wager back on wins and pushes.", "Open")
if q[0] not in done:
    ws.append(list(q))
wb.save(X)
print("updated", X)
