#!/usr/bin/env python3
"""Offline asset/physics alignment for the Frostkeep side passage; requires no Blender/Godot.

Read the actual packed glTF vertex accessors, not the sculptor's nominal AABBs.
Every bottom/crest support used by the native colliders must have a real vertex
on the visible cold surface. This complements rather than replaces the native
capsule, ray, combat and reconnect fixtures.
"""
from __future__ import annotations

import ast
import json
import math
from pathlib import Path
import re
from check_glb import load, vals

ROOT = Path(__file__).resolve().parents[2]
DIR = ROOT / 'assets/models/arena/frostkeep'
SCRIPT = (ROOT / 'arena/frost_pressure_pass.gd').read_text(encoding='utf-8')
BLUEPRINT = ast.parse((ROOT / 'tools/blender/build_frost_pass.py').read_text(encoding='utf-8'))


def constant(name: str, vector: bool = False) -> list:
    match = re.search(rf'^const {name}\s*:=\s*\[([^\n]+)\]$', SCRIPT, re.M)
    if match is None:
        raise ValueError(f'no recognized ascent profile {name}')
    if vector:
        return [(float(x), float(z)) for x, z in re.findall(r'Vector2\(\s*([-.\d]+)\s*,\s*([-.\d]+)\s*\)', match[1])]
    return list(ast.literal_eval('[' + match[1] + ']'))


def original_literal(owner: ast.AST, name: str) -> list:
    for node in ast.walk(owner):
        if isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == name for t in node.targets):
            return list(ast.literal_eval(node.value))
    raise ValueError(f'no original Blender blueprint {name}')


def vertices(asset: str) -> set[tuple[float, float, float]]:
    g, blob = load(DIR / (asset + '.glb'))
    return {tuple(round(float(v), 4) for v in p)
            for mesh in g['meshes'] for primitive in mesh['primitives']
            for p in vals(g, blob, primitive['attributes']['POSITION'])}


def verify(asset: str, anchors: list[tuple]) -> int:
    actual = vertices(asset)
    missing = [a for a in anchors if min(math.dist(a, v) for v in actual) > .00014]
    assert not missing, f'{asset} no longer matches authored physical contact vertices: {missing[:2]}'
    return len(anchors)


def main() -> None:
    wall = next(node for node in BLUEPRINT.body if isinstance(node, ast.FunctionDef) and node.name == 'wall')
    x, behind, ahead, crest = (constant(k) for k in ('SECTIONS', 'FAR_FACE', 'NEAR_FACE', 'RIDGE'))
    assert [x, behind, ahead, crest] == [original_literal(wall, k) for k in ('xs', 'front', 'back', 'tops')]
    assert len(x) == 8 and all(x[i] < x[i+1] for i in range(len(x)-1))
    checks = verify('icefall_plug', [(x[i], y, z) for i in range(len(x))
                                    for y in (0.0, crest[i]) for z in (behind[i], ahead[i])])
    for name, asset, side in [('WEST', 'moraine_west', -1), ('EAST', 'moraine_east', 1)]:
        ring = constant(name, True)
        assert ring == original_literal(BLUEPRINT, name)
        cx, cz = (sum(p[k] for p in ring)/len(ring) for k in range(2))
        lo, hi = min(p[0] for p in ring), max(p[0] for p in ring)
        support = [(px, 0.0, pz) for px, pz in ring]
        for i, (px, pz) in enumerate(ring):
            inward = (px-lo)/(hi-lo) if side < 0 else (hi-px)/(hi-lo)
            support.append((cx+(px-cx)*.84, 1.20+.80*inward+.13*(i%3), cz+(pz-cz)*.84))
        support.append((cx, 2.0, cz))
        checks += verify(asset, support)
    width = min(p[0] for p in constant('EAST', True)) - max(p[0] for p in constant('WEST', True))
    lift_match = re.search(r'shards\.position\.y\s*=\s*([.\d]+)', SCRIPT)
    assert lift_match is not None
    max_rubble = max(v[1] for v in vertices('broken_bluefall')) + float(lift_match[1])
    characters = json.loads((ROOT/'data/characters.json').read_text(encoding='utf-8'))
    widest = max(float(row['physical_radius']) for row in characters['characters'].values())
    assert width >= 2*widest+1.20 and max_rubble < .13
    print(f'PASS: {checks} original glTF/native hull support vertices; closed crest {min(crest):.2f}–{max(crest):.2f} m; '
          f'open sill {width:.2f} m wide, {width-2*widest:.2f} m wider than the widest boss, rubble ≤{max_rubble:.3f} m.')


if __name__ == '__main__':
    main()
