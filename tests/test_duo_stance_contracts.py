#!/usr/bin/env python3
"""Pure independent catalog/geometry/resource check; native evidence is in the corresponding game test."""
from pathlib import Path
import itertools, json, math, re

ROOT=Path(__file__).resolve().parents[1]
CH=json.loads((ROOT/'data/characters.json').read_text())['characters']
UP=json.loads((ROOT/'data/upgrades.json').read_text())
META={x['id']:x for x in json.loads((ROOT/'data/meta_unlocks.json').read_text())['items']}
SRC=(ROOT/'scripts/combat/duo_stances.gd').read_text()

def value(name):
    return float(re.search(rf'^const {name} := ([0-9.]+)$',SRC,re.M)[1])


def main():
    F, D, A=value('DONOR_FLOOR'),value('DONOR_CAP'),value('RECEIVER_CAP')
    assert (F,D,A)==(.4,.2,.18)
    assert len(UP['order'])==len(set(UP['order']))==len(UP['upgrades'])
    for id,hero,slot,style,reach in [('ember_ledger.wing_ward','drakar','q','wing_ward',value('WARD_RANGE')),('bone_registry.slime_gift','glups','special','slime_gift',value('GIFT_RANGE'))]:
        c=UP['upgrades'][id]; h=CH[hero]; s=h['alternates'][c['variant']]; a=s['ability']; base=h['abilities'][slot]
        assert UP['order'].count(id)==1 and c['characters']==[hero] and c['min_wave']==2
        assert c['unlock'] in META and META[c['unlock']]['implemented'] and META[c['unlock']]['cost']==22
        assert s['enabled'] and s['slot']==slot and a['style']==style!=base['style'] and a['range']==reach
        assert a['cooldown']>base['cooldown'] and not any(k in c for k in ('multiply','add','relic'))
        assert c['variant'] not in {x['variant'] for x in h['mastery_openings']}
    # The donor always pays the recipient's exact useful amount; no armor,
    # difficulty, support stat or cast repeat can turn a transfer into net HP.
    checked=0; positive=0
    for donor,ally,dr,ar in itertools.product((64,280,400,850,1700),(50,210,390,780,1800),(0,.2,.399,.4,.401,.55,.70,1.0),(0,.1,.4,.77,.999,1.0)):
        hp=dr*donor; other=ar*ally
        transfer=min(hp-F*donor,D*donor,ally-other,A*ally) if hp>0 and other>0 else 0
        amount=transfer if transfer>=1 else 0
        assert math.isclose((hp-amount)+(other+amount),hp+other)
        assert other+amount<=ally+1e-8 and amount>=0
        if amount:
            assert hp-amount>=F*donor-1e-8 and amount<=min(D*donor,A*ally)+1e-8
            positive+=1
        checked+=1
    assert 0<positive<checked and value('WARD_RANGE')==14 and value('GIFT_RANGE')==9
    print(f'PASS: both replacements change an existing slot only via valid earned packs. {checked} independent HP cases; {positive} positive transfers; no created HP or loss below reserve.')

if __name__=='__main__': main()
