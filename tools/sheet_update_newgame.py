"""New Game vs Debug start values, Coin Flip returns the wager, the new opening lines (idempotent). Close Excel, then:
    python tools/sheet_update_newgame.py  &&  python tools/export_data.py"""
import sys

import openpyxl

X = sys.argv[1] if len(sys.argv) > 1 else "Against the House Spreadsheet.xlsx"
wb = openpyxl.load_workbook(X)

# --- Config: start_* = New Game, debug_start_* = Play (DEBUG)
ws = wb["Config"]
rows = {ws.cell(r, 1).value: r for r in range(2, ws.max_row + 1)}
NEW = {"cash": 10, "blood": 10, "karma": 0, "cardboard": 0, "glass": 0, "steel": 0}
if "debug_start_cash" not in rows:
    for cur in NEW:
        r = rows.get("start_" + cur)
        old = ws.cell(r, 2).value if r else 0
        ws.append(["debug_start_" + cur, old, "Play (DEBUG): starting " + cur])
for cur, v in NEW.items():
    r = rows.get("start_" + cur)
    if r is None:
        ws.append(["start_" + cur, v, "New Game: starting " + cur])
    else:
        ws.cell(r, 2, v)
        ws.cell(r, 3, "New Game: starting " + cur + (" (Blood = health; 0 loses the game)" if cur == "blood" else ""))

# --- Coin Flip pays the wager back; base payout matches the 2 of Spades L0 (1:1)
ws = wb["Game Stats"]
for r in range(3, ws.max_row + 1):
    g, s = ws.cell(r, 1).value, ws.cell(r, 2).value
    if g == "coin_flip" and s == "returns_ante":
        ws.cell(r, 3, 1)
        ws.cell(r, 4, "1 = heads also gives the coin back (exception to the winnings-only rule)")
    if g == "coin_flip" and s == "payout_ratio":
        ws.cell(r, 3, 1)
        ws.cell(r, 4, "Heads pays coin value x this, plus the coin back (2 of Spades)")
ws = wb["Games"]
for r in range(3, ws.max_row + 1):
    if ws.cell(r, 1).value == "coin_flip":
        ws.cell(r, 7, "Unlocked by The Fool (given in the opening). Click to zoom in, click the coin to flip. A flip "
                      "costs the coin's value; heads pays value x payout ratio plus the coin back. 2 of Cups automation "
                      "can be switched on and off.")

# --- Dialogue: the opening, as written
ws = wb["Dialogue"]
hdr = 2
keep = [ws.cell(r, 1).value for r in range(hdr + 1, ws.max_row + 1)]
if "intro_05" not in keep:
    lines = [("intro_01", "intro", 1, "I thought you would have learned by now...", "He walks out of the dark to his seat"),
             ("intro_02", "intro", 2, "You never bet against the house.", None),
             ("intro_03", "intro", 3, "...", None),
             ("intro_04", "intro", 4, "So be it, strange pilgrim.", "Then he places The Fool on the table"),
             ("intro_05", "intro_card", 1, "For the querent:", "The Fool is on the table"),
             ("intro_06", "intro_card", 2, "<i>The Fool.</i>", "<i>...</i> = italics. Then the player picks it up -> Embark")]
    # clear the old intro rows (intro_01..intro_04 incl. intro_after_card)
    for r in range(ws.max_row, hdr, -1):
        if str(ws.cell(r, 2).value) in ("intro", "intro_after_card"):
            ws.delete_rows(r)
    ws.insert_rows(hdr + 1, len(lines))
    for i, (id_, trig, order, text, note) in enumerate(lines):
        for c, v in enumerate([id_, trig, order, "man", text, note]):
            ws.cell(hdr + 1 + i, c + 1, v)

ws = wb["Decisions"]
done = {ws.cell(r, 2).value for r in range(2, ws.max_row + 1)}
for d in [("2026-12-13", "Coin Flip returns the wager", "Heads gives the coin back plus value x payout (returns_ante = 1). Payouts 1/3/5/7/10:1."),
          ("2026-12-13", "New Game / Play (DEBUG)", "New Game: fresh save, opening cutscene, start with 10 Cash and 10 Blood. "
                                                    "Play (DEBUG): no dialogue or cutscenes, debug_start_* values, no save."),
          ("2026-12-13", "Empty table until The Fool", "Coin Flip only appears once The Fool is in the collection (end of the opening)."),
          ("2026-12-13", "Automation toggle", "2 of Cups automation can be switched on/off in the Coin Flip close-up.")]:
    if d[1] not in done:
        ws.append(list(d))
wb.save(X)
print("updated", X)
