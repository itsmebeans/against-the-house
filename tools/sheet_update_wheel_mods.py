"""The Wheel's modifiers: the four basic 10s (idempotent). Close Excel, then:
    python tools/sheet_update_wheel_mods.py  &&  python tools/export_data.py

- Spin timing split into phases: spin_accel (speeding up), spin_full (full speed), spin_decel (slowing to a
  stop). A caught peg adds its own time on top. 10 of Hearts sets spin_accel and spin_full (two rows).
- Wheel Slivers gets an amount_stat column: a sliver with one pays that stat instead of its amount
  (green = green_prize, 10 of Spades; brown = brown_prize, 10 of Diamonds).
- 10 of Clubs: empty_slivers. Each one fewer removes an Empty1 and widens that quadrant's Green by 1.
"""
import sys

import openpyxl

X = sys.argv[1] if len(sys.argv) > 1 else "Against the House Spreadsheet.xlsx"
wb = openpyxl.load_workbook(X)


def header(ws, first):
    r = next(r for r in range(1, 6) if ws.cell(r, 1).value == first)
    return r, {ws.cell(r, c).value: c for c in range(1, ws.max_column + 1) if ws.cell(r, c).value}


# ---- base stats
ws = wb["Game Stats"]
rows = {(ws.cell(r, 1).value, ws.cell(r, 2).value): r for r in range(3, ws.max_row + 1)}
stats = [("the_wheel", "spin_accel", 3, "Seconds smoothly speeding up to full speed (10 of Hearts)"),
         ("the_wheel", "spin_full", 3, "Seconds at full speed (10 of Hearts)"),
         ("the_wheel", "spin_time", 11, "The whole spin without a catch, for the 10 of Hearts tooltip only "
                                        "(= spin_accel + spin_full + spin_decel)"),
         ("the_wheel", "spin_decel", 5, "Seconds smoothly slowing from full speed to a stop, ending tick-tick-tick "
                                        "(the same at every Wheel Speed). A catch adds 1.6s after it"),
         ("the_wheel", "spin_speed", 1.8, "Full speed, turns per second (nudged a little each spin so it lands where planned)"),
         ("the_wheel", "green_prize", 25, "What a Green sliver pays, $ (10 of Spades)"),
         ("the_wheel", "brown_prize", 1, "What a Brown sliver pays, Cardboard (10 of Diamonds)"),
         ("the_wheel", "empty_slivers", 4, "Empty1 slivers on the wheel; each one removed widens its quadrant's Green "
                                           "(10 of Clubs)")]
for g, st, v, note in stats:
    if (g, st) in rows:
        ws.cell(rows[(g, st)], 3, v)
        ws.cell(rows[(g, st)], 4, note)
    else:
        ws.append([g, st, v, note])

# ---- modifiers
ws = wb["Card Modifiers"]
hr, h = header(ws, "card_id")
mods = [("10_hearts", "spin_accel", [3, 2.5, 2, 1.5, 1], "Seconds speeding up to full speed (spins of 11 / 10 / 9 / "
         "8 / 7s with spin_full and spin_decel 5s)", "Speed-up Time", "seconds", ""),
        ("10_hearts", "spin_full", [3, 2.5, 2, 1.5, 1], "Seconds at full speed. Slowing down (spin_decel 5s) never "
         "changes", "Full Speed Time", "seconds", ""),
        ("10_hearts", "spin_time", [11, 10, 9, 8, 7], "For the Collection tooltip only: the whole spin (spin_accel + "
         "spin_full + spin_decel). Keep in step by hand; the game times the spin from those three", "Spin Time", "sec",
         "The Wheel: Spin Time"),
        ("10_spades", "green_prize", [25, 50, 150, 250, 500], "What a Green sliver pays", "Green Payout", "cash",
         "The Wheel: Green Payout"),
        ("10_diamonds", "brown_prize", [1, 2, 3, 4, 5], "Cardboard a Brown sliver pays", "Brown Payout", "number",
         "The Wheel: Cardboard Payout"),
        ("10_clubs", "empty_slivers", [4, 3, 2, 1, 0], "Empty slivers left; each removed one becomes a width of "
         "its quadrant's Green (Green3 -> Green4)", "Empty Slivers", "number", "The Wheel: Empty Slivers")]
# a card may have more than one row (one per stat); the 10 of Hearts' old single row becomes its first
at = {(ws.cell(r, h["card_id"]).value, ws.cell(r, h["stat"]).value): r for r in range(hr + 1, ws.max_row + 1)}
for r in range(hr + 1, ws.max_row + 1):
    if ws.cell(r, h["card_id"]).value == "10_hearts" and ws.cell(r, h["stat"]).value in ("spin_time", "spin_full") \
            and ("10_hearts", "spin_accel") not in at:
        at.pop(("10_hearts", ws.cell(r, h["stat"]).value), None)
        at[("10_hearts", "spin_accel")] = r
for cid, st, levels, note, name, fmt, tip in mods:
    r = at.get((cid, st)) or ws.max_row + 1
    vals = {"card_id": cid, "game": "the_wheel", "stat": st, "L0": levels[0], "L1": levels[1], "L2": levels[2],
            "L3": levels[3], "L4": levels[4], "active": "TRUE", "notes": note, "name": name, "format": fmt,
            "tooltip label": tip}
    for k, v in vals.items():
        ws.cell(r, h[k]).value = v if v != "" else None

ws = wb["Card Catalogue"]
hr, h = header(ws, "id")
summ = {"10_hearts": "The Wheel: shorter spins (less time at full speed)",
        "10_spades": "The Wheel: Green slivers pay more",
        "10_diamonds": "The Wheel: Brown slivers pay more Cardboard",
        "10_clubs": "The Wheel: fewer Empty slivers (the Greens widen)"}
for r in range(hr + 1, ws.max_row + 1):
    cid = ws.cell(r, h["id"]).value
    if cid in summ:
        ws.cell(r, h["linked_game"], "the_wheel")
        ws.cell(r, h["effect_summary"], summ[cid])
        ws.cell(r, h["status"], "Built")

# ---- slivers: amount_stat column; green/brown follow the stats, labels come from the amounts
ws = wb["Wheel Slivers"]
hr, h = header(ws, "order")
if "amount_stat" not in h:
    c = ws.max_column + 1
    ws.cell(hr, c, "amount_stat")
    ws.cell(hr, c).font = openpyxl.styles.Font(bold=True)
    h["amount_stat"] = c
for r in range(hr + 1, ws.max_row + 1):
    kind = ws.cell(r, h["kind"]).value
    if kind == "green":
        ws.cell(r, h["amount_stat"], "green_prize")
        ws.cell(r, h["label"]).value = None
        ws.cell(r, h["notes"], "Win $ (green_prize, 10 of Spades). Widened by 1 when its quadrant's Empty is removed (10 of Clubs)")
    elif kind == "brown":
        ws.cell(r, h["amount"], 1)
        ws.cell(r, h["amount_stat"], "brown_prize")
        ws.cell(r, h["notes"], "Win Cardboard (brown_prize, 10 of Diamonds)")
    elif kind == "red":
        ws.cell(r, h["label"]).value = None
ws.cell(1, 1, "Wheel Slivers - the wheel's slivers in order going round. Widths (10 degrees each) must add up to 36; "
              "the game fills any gap with empty space. amount_stat: pay that Game Stats value instead of amount. "
              "label: printed instead of the amount (cash shows as $, other currencies as amount + icon).")

ws = wb["Decisions"]
done = {ws.cell(r, 2).value for r in range(2, ws.max_row + 1)}
d = ("2026-12-13", "The Wheel modifiers",
     "10 of Hearts = Wheel Speed: speeding up 3 / 2.5 / 2 / 1.5 / 1s and full speed 3 / 2.5 / 2 / 1.5 / 1s; "
     "slowing down is always 5s (spins 11 / 10 / 9 / 8 / 7s). A catch adds 1.6s on top. 10 of Spades = Green $25/50/150/250/500. "
     "10 of Diamonds = Brown 1-5 Cardboard (base changed from 5 to 1). 10 of Clubs = Empty slivers 4-0, each removed "
     "Empty widens its quadrant's Green to 4. No in-game tooltips for these.")
rows_d = {ws.cell(r, 2).value: r for r in range(2, ws.max_row + 1)}
if d[1] in rows_d:
    ws.cell(rows_d[d[1]], 3, d[2])
else:
    ws.append(list(d))
wb.save(X)
print("updated", X)
