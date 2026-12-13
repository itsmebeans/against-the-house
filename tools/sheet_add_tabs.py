"""One-time helper: adds the structured data tabs to the design spreadsheet.

Safe to re-run: a tab that already exists is left alone, so your edits are never overwritten.
Usage:  python tools/sheet_add_tabs.py
"""
import os
import openpyxl
from openpyxl.styles import Alignment, Font, PatternFill
from openpyxl.utils import get_column_letter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
XLSX = os.path.join(ROOT, "Against the House Spreadsheet.xlsx")

HEADER_FILL = PatternFill("solid", fgColor="2B1D14")
HEADER_FONT = Font(bold=True, color="F2E6C9")
NOTE_FONT = Font(italic=True, color="7F7F7F")

SUITS_BASIC = ["hearts", "spades", "diamonds", "clubs"]
SUITS_MINOR = ["cups", "swords", "pentacles", "wands"]
RANKS = ["2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"]
RANK_NAMES = {"J": "Jack", "Q": "Queen", "K": "King", "A": "Ace"}
# From the "Cards" tab: what each rank is associated with.
RANK_GAME = {"2": "coin_flip", "5": "stud", "6": "dice", "7": "slots", "J": "jackpots",
             "Q": "(unique mechanic)", "K": "(game variant)", "A": "(aesthetic variant)"}
MAJORS = [
    ("00", "The Fool", "game:coin_flip"), ("01", "The Magician", "pack:minor_wands"),
    ("02", "The High Priestess", ""), ("03", "The Empress", "pack:minor_cups"),
    ("04", "The Emperor", ""), ("05", "The Hierophant", ""), ("06", "The Lovers", ""),
    ("07", "The Chariot", "game:racing"), ("08", "Strength", ""), ("09", "The Hermit", ""),
    ("10", "Wheel of Fortune", "game:the_wheel"), ("11", "Justice", "pack:minor_swords"),
    ("12", "The Hanged Man", ""), ("13", "Death", ""), ("14", "Temperance", ""),
    ("15", "The Devil", "pack:minor_pentacles"), ("16", "The Tower", ""), ("17", "The Star", ""),
    ("18", "The Moon", "game:press"), ("19", "The Sun", "game:roulette"),
    ("20", "Judgement", "game:d20"), ("21", "The World", "game:twenty_one"),
]


def write_table(ws, headers, rows, widths=None, note=None):
    start = 1
    if note:
        ws.cell(row=1, column=1, value=note).font = NOTE_FONT
        start = 2
    for c, h in enumerate(headers, 1):
        cell = ws.cell(row=start, column=c, value=h)
        cell.fill = HEADER_FILL
        cell.font = HEADER_FONT
        cell.alignment = Alignment(horizontal="center")
    for r, row in enumerate(rows, start + 1):
        for c, v in enumerate(row, 1):
            ws.cell(row=r, column=c, value=v)
    ws.freeze_panes = ws.cell(row=start + 1, column=1)
    for c, h in enumerate(headers, 1):
        w = (widths or {}).get(h) or max(12, len(h) + 4)
        ws.column_dimensions[get_column_letter(c)].width = w


def card_rows():
    rows = []
    for suit in SUITS_BASIC + SUITS_MINOR:
        kind = "basic" if suit in SUITS_BASIC else "minor"
        for rank in RANKS:
            cid = f"{rank.lower()}_{suit}"
            name = f"{RANK_NAMES.get(rank, rank)} of {suit.capitalize()}"
            rows.append([cid, name, kind, suit, rank, 4, RANK_GAME.get(rank, "TBD"), "", "", "Planned"])
    for num, name, unlock in MAJORS:
        cid = f"major_{num}"
        rows.append([cid, f"{int(num)} - {name}", "major", "major", num, 1, "", "", unlock,
                     "Built" if num == "00" else "Planned"])
    return rows


TABS = {}

TABS["README"] = dict(
    color="F2E6C9",
    headers=["Topic", "Notes"],
    rows=[
        ["What this is", "The tabs listed below are read by the game. Edit values here, then run the exporter to update the game."],
        ["Exporter", "python tools/export_data.py  ->  writes data/game_data.json (the game reads that file)."],
        ["Hot reload", "While the game is running in a debug build, press F5 to reload data/game_data.json."],
        ["Data tabs", "Config, Currencies, Card Catalogue, Card Modifiers, Game Stats, Games, Packs, Dialogue"],
        ["Planning tabs", "Decisions, Open Questions (the game does not read these)."],
        ["Old tabs", "Cards, Coin, Dice, Card Games, Wheel Games, Slots, Racing, Game Template are your original notes - untouched, not read by the game."],
        ["IDs", "Lowercase ids with underscores. Cards: <rank>_<suit> e.g. 2_hearts, q_cups; Major Arcana: major_00 .. major_21."],
        ["Pack slots", "Each slot is a pool: basic, basic:hearts, minor, minor:cups, major, or a mix with | e.g. minor|basic."],
        ["Unlocks", "game:<game_id> or pack:<pack_id>. Several separated by ;"],
        ["Card levels", "Card Modifiers: L1..L4 = value with 1..4 copies (replaces the Game Stats base). With 0 copies the base is used. active FALSE = ignored."],
    ],
    widths={"Topic": 18, "Notes": 120},
)

TABS["Config"] = dict(
    color="C9A227",
    headers=["key", "value", "notes"],
    rows=[
        ["start_cash", 10, "Cash given at the start of a new game"],
        ["start_blood", 10, "Blood = health. Reaching 0 loses the game."],
        ["start_karma", 0, "Karma can go negative."],
        ["win_cash", 1000000, "Escape condition"],
        ["cardboard_card_cost", 5, "Cardboard to buy one copy of a chosen card (will scale later)"],
        ["max_copies_basic", 4, ""],
        ["max_copies_minor", 4, ""],
        ["max_copies_major", 1, ""],
        ["autosave_seconds", 15, ""],
        ["offline_earnings", "FALSE", "Not built yet"],
        ["move_time", 0.55, "Seconds to slide to the next station"],
        ["station_spacing", 2.6, "Metres between stations on the table"],
    ],
    widths={"key": 24, "value": 14, "notes": 70},
)

TABS["Currencies"] = dict(
    color="2E7D32",
    headers=["id", "name", "linked_suit", "icon", "purpose", "always_show", "notes"],
    rows=[
        ["cash", "Cash", "", "cash", "Ante, payouts, pack purchases. Win at win_cash.", "TRUE", ""],
        ["cardboard", "Cardboard", "diamonds", "cardboard", "Buy specific cards in the Collection", "FALSE", "Earned through Diamond upgrades"],
        ["glass", "Glass", "cups", "glass", "TBD meta purpose", "FALSE", ""],
        ["steel", "Steel", "swords", "steel", "TBD meta purpose", "FALSE", ""],
        ["blood", "Blood", "pentacles", "blood", "Health - 0 loses the game", "TRUE", ""],
        ["karma", "Karma", "wands", "karma", "Spent to cheat. Can go negative; the man treats you worse.", "FALSE", ""],
    ],
    widths={"purpose": 50, "notes": 40},
)

TABS["Card Catalogue"] = dict(
    color="1565C0",
    headers=["id", "name", "type", "suit", "rank", "max_copies", "linked_game", "effect_summary", "unlocks", "status"],
    rows=card_rows(),
    widths={"name": 24, "effect_summary": 50, "unlocks": 22, "linked_game": 18},
)

TABS["Card Modifiers"] = dict(
    color="6A1B9A",
    note="L1-L4 = value with 1-4 copies owned; it replaces the Game Stats base value. L0 is for reference only (0 copies always uses the Game Stats base). active FALSE = ignored.",
    headers=["card_id", "game", "stat", "L0", "L1", "L2", "L3", "L4", "active", "notes"],
    rows=[
        ["2_hearts", "coin_flip", "flip_time", 5, 4, 3, 2, 1, "FALSE", "Speed (seconds per flip)"],
        ["2_spades", "coin_flip", "payout_mult", 1, 2.5, 5, 7.5, 10, "FALSE", "Payout multiplier"],
        ["2_diamonds", "coin_flip", "cardboard_chance", 0, 0.0625, 0.125, 0.1875, 0.25, "FALSE", "Chance a win also drops cardboard"],
        ["2_clubs", "coin_flip", "heads_chance", 0.5, 0.525, 0.55, 0.575, 0.6, "FALSE", ""],
        ["2_cups", "coin_flip", "auto_interval", 0, 10, 7, 4, 0.01, "FALSE", "0 = no automation; else seconds between auto flips"],
        ["2_swords", "coin_flip", "pity_refund", 0, 0.2, 0.4, 0.6, 0.8, "FALSE", "Fraction of ante returned on tails"],
        ["2_pentacles", "coin_flip", "ante", 0.01, 0.05, 0.1, 0.25, 1, "FALSE", "Coin type - higher cost, higher payout"],
        ["2_wands", "coin_flip", "cheat_karma_cost", 0, 5, 4, 3, 2, "FALSE", "Karma to force heads (0 = cannot cheat)"],
    ],
    widths={"notes": 50},
)

TABS["Game Stats"] = dict(
    color="AD1457",
    note="Base values for each game before any card modifiers.",
    headers=["game", "stat", "value", "notes"],
    rows=[
        ["coin_flip", "ante", 1, "Cash paid per flip"],
        ["coin_flip", "win_return", 3, "Heads returns ante x this x payout_mult"],
        ["coin_flip", "payout_mult", 1, ""],
        ["coin_flip", "heads_chance", 0.5, ""],
        ["coin_flip", "flip_time", 2.0, "Seconds the flip animation takes / cooldown"],
        ["coin_flip", "cardboard_chance", 0, ""],
        ["coin_flip", "auto_interval", 0, "0 = manual only"],
        ["coin_flip", "pity_refund", 0, ""],
        ["coin_flip", "cheat_karma_cost", 0, ""],
    ],
    widths={"notes": 50},
)

TABS["Games"] = dict(
    color="EF6C00",
    headers=["id", "name", "order", "unlocked_by", "status", "variant_of", "notes"],
    rows=[
        ["coin_flip", "Coin Flip", 1, "major_00", "Built", "", "Base version: pay ante, 50/50 heads pays out"],
        ["dice", "Dice", 2, "TBD", "Planned", "", "6s associated"],
        ["bones", "Bones", 3, "TBD", "Planned", "dice", "Craps-like; K of a suit unlocks the die?"],
        ["yacht", "Yacht Dice", 4, "TBD", "Planned", "dice", ""],
        ["d20", "D20", 5, "major_20", "Planned", "dice", ""],
        ["slots", "Slots", 6, "TBD", "Planned", "", "7s associated"],
        ["the_wheel", "The Wheel", 7, "major_10", "Planned", "", ""],
        ["roulette", "Roulette", 8, "major_19", "Planned", "", ""],
        ["press", "Press Your Luck", 9, "major_18", "Planned", "", ""],
        ["racing", "Racing", 10, "major_07", "Planned", "", ""],
        ["twenty_one", "21", 11, "major_21", "Planned", "", ""],
        ["stud", "5-Card Stud", 12, "TBD", "Planned", "", "Note in old tab: 5x 5's to unlock"],
    ],
    widths={"notes": 50, "name": 18},
)

TABS["Packs"] = dict(
    color="00838F",
    note="Costs are placeholders. Slots: one pool per card in the pack (see README).",
    headers=["id", "name", "cost_currency", "cost", "slots", "unlocked_by", "order", "notes"],
    rows=[
        ["basic", "Basic Pack", "cash", 25, "basic;basic;basic", "", 1, "3 random basic suit cards"],
        ["suited_hearts", "Hearts Pack", "cash", 60, "basic:hearts;basic;basic", "", 2, "1 guaranteed Hearts"],
        ["suited_spades", "Spades Pack", "cash", 60, "basic:spades;basic;basic", "", 3, "1 guaranteed Spades"],
        ["suited_diamonds", "Diamonds Pack", "cash", 60, "basic:diamonds;basic;basic", "", 4, "1 guaranteed Diamonds"],
        ["suited_clubs", "Clubs Pack", "cash", 60, "basic:clubs;basic;basic", "", 5, "1 guaranteed Clubs"],
        ["minor_cups", "Cups Pack", "cash", 150, "minor:cups;basic;basic", "major_03", 6, "1 guaranteed Cups"],
        ["minor_swords", "Swords Pack", "cash", 150, "minor:swords;basic;basic", "major_11", 7, "1 guaranteed Swords"],
        ["minor_pentacles", "Pentacles Pack", "cash", 150, "minor:pentacles;basic;basic", "major_15", 8, "1 guaranteed Pentacles"],
        ["minor_wands", "Wands Pack", "cash", 150, "minor:wands;basic;basic", "major_01", 9, "1 guaranteed Wands"],
        ["major", "Major Arcana Pack", "cash", 500, "major;minor;minor|basic", "", 10, "1 Major, 1 Minor, 1 Minor or Basic"],
    ],
    widths={"slots": 30, "notes": 40, "name": 20},
)

TABS["Dialogue"] = dict(
    color="4E342E",
    note="Write the man's lines in 'text'. Lines with the same trigger play in 'order'.",
    headers=["id", "trigger", "order", "speaker", "text", "notes"],
    rows=[
        ["intro_01", "intro", 1, "man", "[placeholder]", "Player wakes at the table"],
        ["intro_02", "intro", 2, "man", "[placeholder]", "Explains the deal: earn enough to escape"],
        ["intro_03", "intro", 3, "man", "[placeholder]", "Slides The Fool across the table"],
        ["intro_04", "intro_after_card", 1, "man", "[placeholder]", "After The Fool unlocks Coin Flip"],
        ["shop_open", "shop_open", 1, "man", "[placeholder]", "Said when the Pack Shop opens"],
        ["shop_broke", "shop_cannot_afford", 1, "man", "[placeholder]", "Tried to buy without enough currency"],
        ["first_major", "first_major", 1, "man", "[placeholder]", "First Major Arcana pulled"],
        ["win", "win", 1, "man", "[placeholder]", "Reached the escape goal"],
        ["lose", "lose", 1, "man", "[placeholder]", "Blood reached 0"],
    ],
    widths={"text": 60, "notes": 40, "trigger": 20},
)

TABS["Decisions"] = dict(
    color="455A64",
    headers=["date", "topic", "decision"],
    rows=[
        ["2026-12-13", "Goal", "Escape at 1,000,000 cash. No prestige for now (maybe later, with Tickets)."],
        ["2026-12-13", "Intro", "The man gives The Fool in a short cutscene; it unlocks base Coin Flip."],
        ["2026-12-13", "Copies", "Basic and Minor cards: up to 4 copies (4 pips). Major Arcana: 1 copy."],
        ["2026-12-13", "Discovery", "Collection slot is empty until discovered; discovered-but-unowned shows dimmed with empty pips."],
        ["2026-12-13", "Face cards", "Q = unique mechanic, K = game variant, A = cosmetic skin (subject to change)."],
        ["2026-12-13", "Currencies", "Cash, Cardboard (Diamonds), Glass=Cups, Steel=Swords, Blood=Pentacles (health), Karma=Wands (cheating, can go negative). Tickets removed for now."],
        ["2026-12-13", "Packs", "Basic, 4 Suited, 4 Minor, Major (1 Major, 1 Minor, 1 Minor-or-Basic)."],
        ["2026-12-13", "Table", "Stations in a row; new ones appear as they unlock."],
        ["2026-12-13", "Controls", "A/D next station; hold side buttons for a jump list with blurred move. W = Pack Shop, S = Collection; buttons too."],
        ["2026-12-13", "Art", "Low-poly, pixelated, creepy-leaning. Wooden table, dark background, bright game pieces. Refs: Mouthwashing, Clover Pit."],
        ["2026-12-13", "Dialogue", "All in-game dialogue uses [placeholder] until written by Quinn."],
        ["2026-12-13", "New games", "Build the most basic version first, then add modifiers."],
        ["2026-12-13", "Data", "Game reads data/game_data.json exported from this spreadsheet; ships inside the game build."],
    ],
    widths={"topic": 14, "decision": 110},
)

TABS["Open Questions"] = dict(
    color="B71C1C",
    headers=["question", "context", "status"],
    rows=[
        ["What happens to a pulled card you already have 4 copies of?", "For now maxed cards are left out of pack rolls.", "Open"],
        ["What do the 3, 4, 8, 9 and 10 ranks affect?", "Old Cards tab only maps 2, 5, 6, 7, J, Q, K, A.", "Open"],
        ["What unlocks Dice and Slots?", "No Major Arcana is listed for them.", "Open"],
        ["What are the other 2 cards in a Suited/Minor pack?", "Currently random basic cards.", "Open"],
        ["Do Minor packs also cost the matching meta currency?", "The Figma prototype charged 1000 cash + 1 glass/steel/blood/karma.", "Open"],
        ["How is Blood lost / gained?", "Blood is health; no game drains it yet.", "Open"],
        ["How is Karma earned?", "Spent to cheat; source TBD.", "Open"],
        ["Can cardboard buy undiscovered cards?", "Currently: any card not at max copies.", "Open"],
        ["What do Major Arcana without an unlock do?", "High Priestess, Emperor, Hierophant, Lovers, Strength, Hermit, Hanged Man, Death, Temperance, Tower, Star.", "Open"],
    ],
    widths={"question": 60, "context": 70},
)


def main():
    wb = openpyxl.load_workbook(XLSX)
    added = []
    for title, spec in TABS.items():
        if title in wb.sheetnames:
            continue
        ws = wb.create_sheet(title)
        ws.sheet_properties.tabColor = spec["color"]
        write_table(ws, spec["headers"], spec["rows"], spec.get("widths"), spec.get("note"))
        added.append(title)
    # README first so it is the first tab people see.
    if "README" in added:
        wb.move_sheet("README", offset=-wb.sheetnames.index("README"))
        wb.active = 0
    wb.save(XLSX)
    print("Added tabs:", added or "none (all exist)")


if __name__ == "__main__":
    main()
