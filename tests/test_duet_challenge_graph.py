#!/usr/bin/env python3
"""Check every possible six-boss partnership history with two independent models."""
from itertools import combinations
from pathlib import Path
import json

ROOT=Path(__file__).resolve().parents[1]
heroes=json.loads((ROOT/'data/characters.json').read_text())['characters']
assert len([x for x in heroes.values() if x['enabled']])==6
rows=json.loads((ROOT/'data/achievements.json').read_text())['achievements']; assert len(rows)==len({r['id'] for r in rows})==29
last={r['metric']:r['target'] for r in rows[-5:]}
assert last==dict(same_hero_duet=1,triangle_duets=3,disjoint_duets=3,three_fronts=3,nightmare_formats=2)
vertices=range(6); pairs=list(combinations(vertices,2)); bit={p:1<<i for i,p in enumerate(pairs)}
triples=[tuple(bit[e] for e in combinations(t,2)) for t in combinations(vertices,3)]
solutions={n:[sum(bit[p] for p in group) for group in combinations(pairs,n) if len({v for p in group for v in p})==2*n] for n in (1,2,3)}
triangle_count=relay_count=both_count=0
for graph in range(1<<15):
    edges={p for p in pairs if graph & bit[p]}
    # Model the implementation as attainable sets of disjoint participants.
    used_masks={0:0}
    for a,b in pairs:
        if (a,b) not in edges: continue
        pair=1<<a|1<<b
        for used,count in list(used_masks.items()):
            if not used & pair: used_masks[used|pair]=count+1
    relay=max(used_masks.values())
    # Independent reference explicitly enumerates all admissible partitions.
    expected=max((n for n,solutions_n in solutions.items() if any(graph & combo == combo for combo in solutions_n)),default=0)
    assert relay==expected
    triangle=max(sum(e in edges for e in combinations(t,2)) for t in combinations(vertices,3))
    assert triangle==max(sum(bool(graph & e) for e in triple) for triple in triples)
    triangle_count+=triangle==3; relay_count+=relay==3; both_count+=triangle==3 and relay==3
assert 0<both_count<min(triangle_count,relay_count)<32768
print(f'PASS: all 32,768 six-boss partnership graphs; {triangle_count:,} actual triangles, {relay_count:,} disjoint three-duo histories, {both_count:,} qualify for both. 29 unique career goals.')
