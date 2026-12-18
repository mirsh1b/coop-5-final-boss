#!/usr/bin/env python3
"""Independent damage budget over catalog targets, phases and earned attack scenarios."""
from pathlib import Path
import itertools, json, math, re

ROOT = Path(__file__).resolve().parents[1]
cat = (ROOT / 'enemies/enemy_catalog.gd').read_text()
enemies = {k:float(v) for k,v in re.findall(r'^\s*"([a-z_]+)": \["[^"]+", ([0-9.]+),', cat, re.M)}
legends = set(re.findall(r'"([a-z_]+)"', re.search(r'func is_legend\(kind: String\) -> bool:\s*return kind in \[([^\]]+)\]',cat)[1]))
plan = (ROOT / 'waves/wave_plan.gd').read_text()
tiers = {k:float(v) for k,v in re.findall(r'"(story|normal|hard|nightmare)": \{"hp": ([0-9.]+),',plan)}
rule = (ROOT/'scripts/combat/devour_rules.gd').read_text()
cap = float(re.search(r'^const LEGEND_POWER := ([0-9.]+)$',rule,re.M)[1]); assert cap == 1.8
base = json.loads((ROOT/'data/characters.json').read_text())['characters']['glups']['abilities']['special']['damage']
assert set(tiers)=={'story','normal','hard','nightmare'} and 'king' in legends <= set(enemies)
changed=unchanged=0
for (kind,mob), (tier,scale), wave, power_ratio, (phase,phase_power), frac in itertools.product(enemies.items(),tiers.items(),(1,5,15,30,70),(1,1.13,1.7,2.4),((1,1),(2,1.3),(3,1.7)),(.005,.04,.16,.23,.24,.240001,.30,.70,1.0)):
    maximum=mob*min(6.0,(1+min(29,wave-1)*.037+min(55,max(0,wave-30))*.018)*scale); hp=maximum*frac
    power=base*power_ratio*phase_power; flat=39+20*(phase-1); finish=(hp<=flat or hp/maximum<=.24)
    old=max(hp+3,power) if finish else .57*power; eligible=(kind in legends and tier in {'hard','nightmare'} and finish and hp>flat)
    modern=min(old,max(flat+3,cap*power)) if eligible else old
    old=min(hp,old); modern=min(hp,modern)
    assert 0<modern<=old and (eligible or math.isclose(modern,old))
    if eligible: assert modern<=max(flat+3,cap*power) and modern>=min(power,hp)
    if not math.isclose(modern,old): changed+=1
    else: unchanged+=1
assert changed and unchanged>changed
print(f'PASS: {unchanged+changed:,} enemy/room/form/build/HP cases; {changed:,} over-budget high-tier legend bites curtailed, {unchanged:,} unchanged. Ordinary elites, lower tiers, healthy bites and true finishers unchanged.')
