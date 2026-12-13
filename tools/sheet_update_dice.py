"""Dice-milestone spreadsheet changes (idempotent). Close Excel, then:  python tools/sheet_update_dice.py  &&  python tools/export_data.py"""
import sys, openpyxl
X=sys.argv[1] if len(sys.argv) > 1 else "Against the House Spreadsheet.xlsx"
wb=openpyxl.load_workbook(X)
ws=wb['Config']
rows={ws.cell(r,1).value:r for r in range(2,ws.max_row+1)}
def setcfg(k,v,note):
    r=rows.get(k)
    if r is None:
        r=ws.max_row+1; rows[k]=r; ws.cell(r,1,k)
    ws.cell(r,2,v); ws.cell(r,3,note)
setcfg('start_blood',100,'Blood = health. Reaching 0 loses the game. (Pentacles resource)')
setcfg('start_karma',100,'Karma can go negative. (Wands resource)')
setcfg('start_cardboard',1000,'Testing value')
setcfg('start_glass',100,'Cups resource')
setcfg('start_steel',100,'Swords resource')
ws=wb['Packs']
hdr=[c.value for c in ws[2]]
if 'cost2_currency' not in hdr:
    ws.insert_cols(5,2)
    ws.cell(2,5,'cost2_currency'); ws.cell(2,6,'cost2')
    for c in (5,6):
        ws.cell(2,c)._style=ws.cell(2,4)._style
    hdr=[c.value for c in ws[2]]
col={h:i+1 for i,h in enumerate(hdr) if h}
res={'cups':'glass','swords':'steel','pentacles':'blood','wands':'karma'}
for r in range(3,ws.max_row+1):
    pid=ws.cell(r,col['id']).value
    if pid and pid.startswith('minor_'):
        ws.cell(r,col['cost2_currency'],res[pid.split('_')[1]]); ws.cell(r,col['cost2'],5)
        ws.cell(r,col['notes'],str(ws.cell(r,col['notes']).value).split(' (')[0]+' (costs cash + 5 of its Minor resource - placeholder)')
ws.cell(1,1,'Costs are placeholders. cost2 = optional second currency (Minor packs also cost their resource). Slots: one pool per card (see README).')
ws=wb['Games']
hdr=[c.value for c in ws[1]]; col={h:i+1 for i,h in enumerate(hdr) if h}
for r in range(2,ws.max_row+1):
    gid=ws.cell(r,1).value
    if gid=='dice':
        ws.cell(r,col['unlocked_by'],'rank:6'); ws.cell(r,col['status'],'Built')
        ws.cell(r,col['notes'],"Unlocks with your first 6. Dice per suit = copies of that suit's 6. d20 from Judgement.")
    if gid=='d20':
        ws.cell(r,col['status'],'Built'); ws.cell(r,col['variant_of'],'dice'); ws.cell(r,col['unlocked_by'],'')
        ws.cell(r,col['notes'],'Not a station: the d20 is a die inside the Dice game (owning Judgement adds it).')
ws=wb['Card Catalogue']
hdr=[c.value for c in ws[1]]; col={h:i+1 for i,h in enumerate(hdr) if h}
for r in range(2,ws.max_row+1):
    cid=ws.cell(r,1).value
    if cid=='major_20':
        ws.cell(r,col['unlocks'],'die:d20'); ws.cell(r,col['effect_summary'],'Adds the d20 to the Dice game'); ws.cell(r,col['status'],'Built')
    if cid and cid.startswith('6_'):
        ws.cell(r,col['effect_summary'],'Each copy = 1 %s die in the Dice game (max 4)'%cid[2:].capitalize()); ws.cell(r,col['status'],'Built')
ws=wb['Game Stats']
have={(ws.cell(r,1).value,ws.cell(r,2).value) for r in range(3,ws.max_row+1)}
for g,s,v,n in [('dice','ante_basic',3,'Cash per basic-suit die rolled'),
                ('dice','ante_minor',1,'Minor resource per Minor die rolled (Cups=glass, Swords=steel, Pentacles=blood, Wands=karma)'),
                ('dice','ante_d20',3,'Cash for the d20 (placeholder)'),
                ('dice','payout_mult',1,'Payout = total of all dice x this, in cash')]:
    if (g,s) not in have: ws.append([g,s,v,n])
ws=wb['Decisions']
done={ws.cell(r,2).value for r in range(2,ws.max_row+1)}
for d in [('2026-12-13','Testing start','Start with 1000 cardboard and 100 of each Minor resource (glass, steel, blood, karma).'),
          ('2026-12-13','Dice game',"Dice per suit = copies of that suit's 6 (max 4) + d20. Ante $3 per basic die, 1 Minor resource per Minor die. Roll in a tray with physics; payout = total in $."),
          ('2026-12-13','Dice look','Basic dice white with suit-coloured pips; Minor dice primary colour with secondary pips; d20 purple with yellow numbers.')]:
    if d[1] not in done: ws.append(list(d))
ws=wb['Open Questions']
done={ws.cell(r,1).value for r in range(2,ws.max_row+1)}
for q in [('What unlocks the Dice station?','Currently your first 6 of any suit (rank:6 in the Games tab).','Open'),
          ('What does the d20 cost to roll?','Placeholder $3 (Game Stats: dice/ante_d20).','Open'),
          ('Should Minor packs be open from the start?','They are locked behind Magician/Empress/Justice/Devil as in your Cards tab; clear unlocked_by to open them.','Open')]:
    if q[0] not in done: ws.append(list(q))
wb.save(X)
print('updated', X)
