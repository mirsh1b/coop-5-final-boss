#!/usr/bin/env python3
"""Independent, no-engine economy model. Does not claim human playtime or exercise the engine."""
import ast
import itertools
import json
from math import floor
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
STORE = (ROOT / 'scripts/progression/profile_store.gd').read_text()
RULES = ast.literal_eval(re.search(r'const RULES := (\{.*?^\})', (ROOT / 'scripts/progression/roster_school.gd').read_text(), re.M | re.S)[1])
FIXTURE = (ROOT / 'tests/progression_roster_school_test.gd').read_text()
PLAN = ast.literal_eval(re.search(r'^const Plan = (.+)$', FIXTURE, re.M)[1])
SHOP = ast.literal_eval(re.search(r'^const Shop = (.+)$', FIXTURE, re.M)[1])
CHARACTERS = json.loads((ROOT / 'data/characters.json').read_text())['characters']
PACKS = json.loads((ROOT / 'data/meta_unlocks.json').read_text())['items']
FACTORS = ast.literal_eval(re.search(r'^const DIFFICULTY_FACTORS: Array\[float\] = (.+)$', STORE, re.M)[1])


def payout(waves, won, tier):
    m = waves // 5
    return tuple(floor(x * FACTORS[tier - 1] + .5) for x in (2 * waves + m + (6 if won else 0), 28 * waves + 20 * m + (110 if won else 0)))


def qualified(rule, active):
    values = [xp for xp, best in active.values() if best >= rule['wave'] and xp > 0]
    return len(values) >= rule['heroes_goal'] and sum(min(x, rule['per_hero']) for x in values) >= rule['xp_goal']


def splits(total, count=6, minimum=0):
    """All ordered hero distributions, independent of order played."""
    if count == 1:
        if total >= minimum:
            yield (total,)
        return
    for n in range(minimum, total - minimum * (count - 1) + 1):
        for rest in splits(total - n, count - 1, minimum):
            yield (n,) + rest


def main():
    assert FACTORS == [.85, 1, 1.15, 1.28] and len(CHARACTERS) == 6
    prices = {f'hero.{h}': int(v['unlock_cost']) for h, v in CHARACTERS.items() if not v['starter']}
    prices.update({v['id']: v['cost'] for v in PACKS if v['category'] == 'draft_pack' and v['implemented']})
    assert set(SHOP) == set(prices) and sum(prices.values()) == 320
    owned = {h for h, v in CHARACTERS.items() if v['starter']}
    pending = list(SHOP)
    active = {}
    coins = 0
    thresholds = {}
    for i, hero in enumerate(PLAN, 1):
        assert hero in owned
        gain, xp = payout(15, True, 2)
        assert (gain, xp) == (39, 590)
        coins += gain
        active[hero] = (active.get(hero, (0, 0))[0] + xp, 15)
        for level, rule in RULES.items():
            if qualified(rule, active):
                thresholds.setdefault(level, i)
        while pending and prices[pending[0]] <= coins:
            item = pending.pop(0)
            coins -= prices[item]
            if item.startswith('hero.'):
                owned.add(item.split('.')[1])
    assert not pending and coins == 304 and len(owned) == 6 and thresholds == {10: 4, 25: 16}
    assert max(x[0] for x in active.values()) < 3336  # none reached personal level 25
    assert all(len(CHARACTERS[x]['mastery_openings']) == 2 for x in owned)
    assert all(rule.get('requires_pack', '') in ('', *SHOP) for h in owned for rule in CHARACTERS[h]['mastery_openings'])
    normal = 0
    valid = 0
    for profile in splits(16, 6, 1):
        normal += 1
        dist = {n: (v * 590, 15) for n, v in enumerate(profile)}
        valid += qualified(RULES[25], dist)
    assert normal == 3003 and 0 < valid < normal
    # Uncapped theoretical lower bounds must be attainable under per-hero caps
    # with a balanced, legal sequence; one maxed hero cannot earn either tier.
    pace = []
    for waves, tier in itertools.product((15, 30), range(1, 5)):
        _, xp = payout(waves, True, tier)
        first = (RULES[25]['xp_goal'] + xp - 1) // xp
        best = [first // 6 + (n < first % 6) for n in range(6)]
        assert qualified(RULES[25], {i:(v * xp, waves) for i,v in enumerate(best)})
        pace.append((waves, tier, first))
    assert not any(qualified(rule,{0:(10**8,1000)}) for rule in RULES.values())
    assert [w for waves,t,w in pace if t==2] == [16,9]
    print(f'PASS economy model: progression receipts 4 / 16; all 12 selectable; coins earned/spent/left=624/320/304. Advanced tier at 16 in {valid}/{normal} possible all-six Normal splits; max personal XP in example {max(x[0] for x in active.values())}.')
    print('Balanced successes by difficulty (first Nightmare unlock assumed already earned):', pace)


if __name__ == '__main__':
    main()
