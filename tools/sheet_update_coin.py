"""Coin Flip rework spreadsheet changes (idempotent). Close Excel, then:
    python tools/sheet_update_coin.py  &&  python tools/export_data.py"""
import copy
import sys

import openpyxl

X = sys.argv[1] if len(sys.argv) > 1 else "Against the House Spreadsheet.xlsx"
wb = openpyxl.load_workbook(X)

# --- Card Modifiers: add name / format columns, switch on the four 2s
ws = wb["Card Modifiers"]
hdr = {c.value: i + 1 for i, c in enumerate(ws[2]) if c.value}
for col_name in ("name", "format"):
    if col_name not in hdr:
        c = ws.cell(2, ws.max_column + 1, col_name)
        c._style = copy.copy(ws.cell(2, 1)._style)
        hdr[col_name] = c.column
ws.cell(1, 1, "L1-L4 = value with 1-4 copies owned; it replaces the Game Stats base value. L0 = the base (0 copies). "
              "active FALSE = ignored. name/format = how the in-game Modifiers panel shows it "
              "(format: seconds, cash, ratio, percent, number).")
rows = {
    "2_hearts": ("flip_time", [3, 2.5, 2, 1.5, 1], "Flip Speed", "seconds", "Seconds per flip; each copy is 0.5s faster"),
    "2_pentacles": ("coin_value", [0.01, 0.05, 0.10, 0.25, 1.00], "Coin Value", "cash",
                    "Penny > Nickel > Dime > Quarter > Golden Dollar. A flip costs the coin; the coin skin follows this"),
    "2_spades": ("payout_ratio", [2, 4, 6, 8, 10], "Payout", "ratio", "Heads pays coin value x this (plus the coin back)"),
    "2_clubs": ("heads_chance", [0.5, 0.525, 0.55, 0.575, 0.6], "Heads Chance", "percent", "Chance the coin lands heads"),
}
for r in range(3, ws.max_row + 1):
    cid = ws.cell(r, hdr["card_id"]).value
    if ws.cell(r, hdr["game"]).value == "coin_flip" and cid in rows:
        stat, levels, name, fmt, note = rows[cid]
        ws.cell(r, hdr["stat"], stat)
        for i, v in enumerate(levels):
            ws.cell(r, hdr["L%d" % i], v)
        ws.cell(r, hdr["active"], "TRUE")
        ws.cell(r, hdr["name"], name)
        ws.cell(r, hdr["format"], fmt)
        ws.cell(r, hdr["notes"], note)

# --- Game Stats: coin_flip base values
ws = wb["Game Stats"]
want = {"coin_value": (0.01, "Coin Value: what a flip costs, and what payouts are based on (2 of Pentacles)"),
        "payout_ratio": (2, "Heads pays coin value x this, plus the coin back - 2:1 (2 of Spades)"),
        "flip_time": (3, "Seconds per flip (2 of Hearts)"),
        "heads_chance": (0.5, "Chance of heads (2 of Clubs)"),
        "payout_mult": (1, "Extra multiplier on the heads payout (1 = none)")}
renames = {"ante": "coin_value", "win_return": "payout_ratio"}
for r in range(3, ws.max_row + 1):
    if ws.cell(r, 1).value != "coin_flip":
        continue
    stat = ws.cell(r, 2).value
    stat = renames.get(stat, stat)
    ws.cell(r, 2, stat)
    if stat in want:
        ws.cell(r, 3, want[stat][0])
        ws.cell(r, 4, want[stat][1])

# --- Games / Decisions
ws = wb["Games"]
hdr = {c.value: i + 1 for i, c in enumerate(ws[1]) if c.value}
for r in range(2, ws.max_row + 1):
    if ws.cell(r, 1).value == "coin_flip":
        ws.cell(r, hdr["notes"], "Click to zoom in, click the coin to flip. A flip costs the coin's value; "
                                 "heads pays value x payout ratio plus the coin back. Modifiers: 2 of Hearts/Pentacles/Spades/Clubs.")
ws = wb["Decisions"]
done = {ws.cell(r, 2).value for r in range(2, ws.max_row + 1)}
for d in [("2026-12-13", "Coin Flip rework",
           "Zoom in to play. Flip 3s (-0.5s per 2 of Hearts). Coin value $0.01 > 0.05 > 0.10 > 0.25 > 1.00 (2 of Pentacles), "
           "with Penny/Nickel/Dime/Quarter/Golden Dollar skins. Heads pays 2:1 > 4:1 > 6:1 > 8:1 > 10:1 (2 of Spades). "
           "Heads chance 50% > 52.5 > 55 > 57.5 > 60% (2 of Clubs)."),
          ("2026-12-13", "Coin Flip cost", "A flip costs the coin's value; tails loses it, heads returns it plus value x ratio."),
          ("2026-12-13", "Modifiers panel", "Each game's close-up lists its card modifiers: level pips when owned, a padlock and ? when not.")]:
    if d[1] not in done:
        ws.append(list(d))
wb.save(X)
print("updated", X)
