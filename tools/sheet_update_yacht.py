"""Yacht (Dice variant, King of Diamonds), Re-Rolls (9 of Clubs), Dice Locks (9 of Swords), Payout Multiplier
(9 of Spades) (idempotent).
Close Excel, then:
    python tools/sheet_update_yacht.py  &&  python tools/export_data.py

- Games: yacht unlocked by k_diamonds, renamed Yacht.
- Game Stats: one hand_* row per scoring hand (Cardboard it pays), rerolls 0, locks 0, payout_mult 1.
- Card Modifiers: 9_clubs rerolls 0-4, 9_swords locks 0-4, 9_spades payout_mult x1-x5. Locked Modifiers: reroll, lock.
  (Re-Rolls were on the 9 of Hearts at first: those rows move to the 9 of Clubs, and the 9 of Hearts is free again.)
"""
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
    if ws.cell(r, h["id"]).value == "yacht":
        ws.cell(r, h["name"]).value = "Yacht"
        ws.cell(r, h["unlocked_by"]).value = "k_diamonds"
        ws.cell(r, h["status"]).value = "Built"
        ws.cell(r, h["notes"]).value = ("Dice variant (switch with the arrows in the Dice close-up). Choose exactly 5 dice and "
                                       "roll (buy-in = the Dice ante for them). Click one of the lit scoring hands for its "
                                       "Cardboard. Re-Rolls (9 of Hearts) are free; Locks (9 of Swords) keep dice in place.")

# the scoring hands, easiest first: (stat, Cardboard, note). The game lists them in this order.
HANDS = [("hand_pair", 1, "Pair: two dice the same"),
         ("hand_two_pair", 2, "Two Pair: two different pairs (a Full House counts)"),
         ("hand_three", 3, "Three of a Kind (or more)"),
         ("hand_small_straight", 5, "Small Straight: four in a row (1-2-3-4, 2-3-4-5, 3-4-5-6)"),
         ("hand_full_house", 8, "Full House: three of a kind and a pair"),
         ("hand_large_straight", 12, "Large Straight: five in a row (1-5 or 2-6)"),
         ("hand_four", 15, "Four of a Kind (or more)"),
         ("hand_yacht", 50, "Yacht: five of a kind")]
ws = wb["Game Stats"]
rows = {(ws.cell(r, 1).value, ws.cell(r, 2).value): r for r in range(3, ws.max_row + 1)}
for stat, v, note in [(s, v, "Cardboard paid for " + n) for s, v, n in HANDS] + [
        ("rerolls", 0, "Free Re-Rolls after the roll (9 of Hearts): re-roll every die that isn't locked"),
        ("locks", 0, "Dice you may lock (9 of Swords): click a die in the tray; locked dice stay put on a Re-Roll"),
        ("payout_mult", 1, "Every hand's Cardboard is multiplied by this (9 of Spades)"),
        ("returns_ante", 0, "1 = scoring also gives the buy-in back. Game-wide rule: 0 (winnings only)")]:
    if ("yacht", stat) in rows:
        ws.cell(rows[("yacht", stat)], 4).value = note
    else:
        ws.append(["yacht", stat, v, note])

ws = wb["Card Modifiers"]
hr, h = header(ws, "card_id")
at = {(ws.cell(r, h["card_id"]).value, ws.cell(r, h["stat"]).value): r for r in range(hr + 1, ws.max_row + 1)}
if ("9_hearts", "rerolls") in at and ("9_clubs", "rerolls") not in at:
    at[("9_clubs", "rerolls")] = at.pop(("9_hearts", "rerolls"))
for cid, st, levels, note, name, fmt, tip in [
        ("9_spades", "payout_mult", [1, 2, 3, 4, 5], "Every Yacht hand's Cardboard is multiplied by this",
         "Payout Multiplier", "mult", "Yacht: Payout"),
        ("9_clubs", "rerolls", [0, 1, 2, 3, 4], "Free Re-Rolls after each Yacht roll (the Re-Roll button by Roll)",
         "Re-Rolls", "rerolls", "Yacht: Re-Rolls"),
        ("9_swords", "locks", [0, 1, 2, 3, 4], "Dice you may lock in the tray (click one); they stay put on a Re-Roll",
         "Dice Locks", "locks", "Yacht: Dice Locks")]:
    r = at.get((cid, st)) or ws.max_row + 1
    vals = {"card_id": cid, "game": "yacht", "stat": st, "L0": levels[0], "L1": levels[1], "L2": levels[2],
            "L3": levels[3], "L4": levels[4], "active": "TRUE", "notes": note, "name": name, "format": fmt,
            "tooltip label": tip}
    for k, v in vals.items():
        ws.cell(r, h[k]).value = v

ws = wb["Locked Modifiers"]
hr, h = header(ws, "game")
at = {(ws.cell(r, h["game"]).value, ws.cell(r, h["id"]).value): r for r in range(hr + 1, ws.max_row + 1)}
for mid, name, by, desc in [("reroll", "Re-Roll", "9_clubs", "Re-roll the dice that aren't locked, free (1 to 4 a round)."),
                            ("lock", "Lock Dice", "9_swords", "Click dice in the tray to lock them in place for Re-Rolls (1 to 4).")]:
    r = at.get(("yacht", mid)) or ws.max_row + 1
    for k, v in {"game": "yacht", "id": mid, "name": name, "unlocked_by": by, "status": "Built", "description": desc}.items():
        ws.cell(r, h[k]).value = v

ws = wb["Card Catalogue"]
hr, h = header(ws, "id")
for r in range(hr + 1, ws.max_row + 1):
    cid = ws.cell(r, h["id"]).value
    for want, summary in [("k_diamonds", "Unlocks Yacht (a Dice variant). More copies do nothing yet"),
                          ("9_clubs", "Yacht: free Re-Rolls (1 / 2 / 3 / 4)"),
                          ("9_spades", "Yacht: Payout Multiplier (x2 / x3 / x4 / x5)"),
                          ("9_swords", "Yacht: lock dice for Re-Rolls (1 / 2 / 3 / 4)")]:
        if cid == want:
            ws.cell(r, h["linked_game"]).value = "yacht" if want != "k_diamonds" else "(game variant)"
            ws.cell(r, h["effect_summary"]).value = summary
            ws.cell(r, h["status"]).value = "Built"
    if cid == "9_hearts" and ws.cell(r, h["linked_game"]).value == "yacht":   # Re-Rolls moved to the 9 of Clubs
        ws.cell(r, h["linked_game"]).value = "TBD"
        ws.cell(r, h["effect_summary"]).value = None
        ws.cell(r, h["status"]).value = "Planned"

ws = wb["Decisions"]
done = {ws.cell(r, 2).value: r for r in range(2, ws.max_row + 1)}
d = ("2026-12-17", "Yacht",
     "King of Diamonds unlocks it (a Dice variant). Choose exactly 5 of your dice from the row under the tray; the "
     "buy-in is the Dice ante for them. One roll; the scoring hands on the right light up and you click one for its "
     "Cardboard (Pair 1 ... Yacht 50, Game Stats hand_*). 9 of Clubs: free Re-Rolls (1-4). 9 of Swords: lock up to "
     "1-4 dice by clicking them in the tray; locked dice stay put on a Re-Roll. 9 of Spades: Payout Multiplier x1-x5 "
     "on every hand's Cardboard.")
if d[1] in done:
    ws.cell(done[d[1]], 3).value = d[2]
else:
    ws.append(list(d))
wb.save(X)
print("updated", X)
