#!/usr/bin/env python3
"""Offline walkable ink routes and original opaque Astral sign geometry, no engine required."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
import re
from check_glb import load, vals

ROOT = Path(__file__).resolve().parents[2]
TOWN = ROOT/'arena/astral_borough.gd'
WORK = ROOT/'arena/borough_opening.gd'
ASSETS = ROOT/'assets/models/arena/astral_borough'
GODOT_TEST = ROOT/'tests/astral_opening_world.gd'
MARK = re.compile(r'Vector2\(\s*([-.\d]+)\s*,\s*([-.\d]+)\s*\)')
P0 = ('moon_bindery_sign','meridian_exchange_sign')
RIM_M = 32.52
FLOOR_DETAIL_M = .040


def _point(xz: tuple[float,float], at: tuple[float,float], angle: float) -> tuple[float,float]:
    x,z = xz[0]-at[0], xz[1]-at[1]
    co,si = math.cos(angle),math.sin(angle)
    return x*co-z*si, x*si+z*co


def _body_distance(point, at, yaw, half):
    x,z = _point(point,at,yaw)
    if half is None:
        return math.hypot(x,z)-.64
    return math.hypot(max(0,abs(x)-half[0]),max(0,abs(z)-half[1]))


def native_path_geometry() -> tuple[list[dict],list[tuple]]:
    work = WORK.read_text(encoding='utf-8')
    town = TOWN.read_text(encoding='utf-8')
    test = GODOT_TEST.read_text(encoding='utf-8')
    required = re.search(r'^const RAILS := (.*?)\nvar',test,re.M|re.S)
    assert required
    expected = MARK.findall(required[1])
    paths: dict[str,list[tuple[float,float]]] = {}
    seen: list[tuple[str,str]] = []
    for name in ('AVENUE','BINDERY','EXCHANGE'):
        literal = re.search(r'^const '+name+r':[^=]+=\s*(\[[^\n]+\])',work,re.M)
        assert literal is not None
        points = MARK.findall(literal[1])
        seen.extend(points)
        paths[name] = [(float(x),float(z)) for x,z in points]
    assert seen==expected, 'native physics paths must sample the signed route, not a second hand sketch'
    start_list = [(-3.,2.),(3.,2.)]
    sites = [(float(x),float(z)) for x,z in re.findall(
        r'Vector3\(([-.\d]+),0,([-.\d]+)\)',
        town.split('const WORK_SITES:',1)[1].split('const STALLS',1)[0])]
    stretches = [(kind,(float(x),float(z)),float(yaw),None if kind=='ward_lamp' else (.69,.525))
                 for kind,x,z,yaw in re.findall(
                     r'\["(ward_lamp|book_counter)",Vector3\(([-.\d]+),0,([-.\d]+)\),([-.\d]+)\]',town)]
    assert len(stretches)==10 and len(sites)==6
    wards = [((float(x),float(z)),float(yaw)) for x,z,yaw in re.findall(
        r'\[Vector3\(([-.\d]+),0,([-.\d]+)\), ([-.\d]+)\]',town)]
    assert len(wards)==2
    for (x,z), yaw in wards:
        a,b = math.cos(yaw),math.sin(yaw)
        for side in (-1,1):
            d=2.67*side; stretches.append(('permanent counter',(x+d*a,z-d*b),yaw,(.695,.785)))
        stretches.append(('closed shutter',(x,z),yaw,(1.94,.18)))
    roster = json.loads((ROOT/'data/characters.json').read_text(encoding='utf-8'))['characters']
    largest = max(float(row['physical_radius']) for row in roster.values())
    records=[]
    for index,(name,trail) in enumerate(paths.items()):
        best, nearest = math.inf, None
        old_workshop_distance=math.inf
        # The path is sampled every ≤.02 m; reserve another .021 m for unsampled center points.
        samples=0
        for a,b in list(zip(trail,trail[1:]))+[(start,trail[0 if index else 2]) for start in start_list]:
            n=math.ceil(math.dist(a,b)/.02)
            for i in range(n+1):
                t=i/n;p=(a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t)
                samples+=1
                dist,why=min([(32.10-math.hypot(*p),'perimeter')]+[
                    (_body_distance(p,anchor,yaw,half),kind) for kind,anchor,yaw,half in stretches])
                if dist<best: best,nearest=dist,why
                old_workshop_distance=min(old_workshop_distance,min(math.dist(p,k) for k in sites))
        residual=best-largest-.021
        assert residual>=1.0,(name,residual,nearest)
        assert old_workshop_distance>2.65,(name,old_workshop_distance)
        if index:
            x,z = _point(trail[-1],*wards[index-1])
            assert abs(x)<.03 and -2.80 < z < -2.60,(name,x,z)
        records.append(dict(path=name,native_waypoints=len(trail),sampled_positions=samples,map_length_m=round(
            sum(math.dist(a,b) for a,b in zip(trail,trail[1:])),3),
            conservative_widest_growth_clearance_m=round(residual,3),nearest_kind=nearest,
            unchanged_workshop_distance_m=round(old_workshop_distance,3)))
    stations = re.search(r'^const STATIONS := (.*)$',work,re.M)
    sides = [tuple(map(float,k)) for k in re.findall(r'Vector3\(([-.\d]+),([-.\d]+),([-.\d]+)\)',stations[1])]
    assert len(sides)==2
    floor_heights=[float(y) for y in re.findall(r'width,([.\d]+),ink',work)]
    floor_heights.extend(float(y) for y in re.findall(r',\.077,([.\d]+),joint',work))
    assert floor_heights and 0<max(floor_heights)<FLOOR_DETAIL_M
    return records,sides


def scan_asset(name, at):
    origin=ASSETS/(name+'.glb')
    doc, binary = load(origin)
    assert not any(doc.get(x) for x in ('lights','cameras','textures','images','animations','skins'))
    assert len(doc['meshes'])==1 and len(doc['meshes'][0]['primitives'])==1
    assert len(doc['materials'])==1 and not doc['materials'][0].get('emissiveFactor') and doc['materials'][0].get('alphaMode','OPAQUE')=='OPAQUE'
    # Vertices are actually baked in local coordinates; separate TransformNode
    # scaling would make the art/rail clearance calculation invalid.
    assert not any(set(n)&{'translation','rotation','scale','matrix'} for n in doc['nodes'])
    m=doc['meshes'][0]['primitives'][0]; vertex=vals(doc,binary,m['attributes']['POSITION'])
    colours=vals(doc,binary,m['attributes']['COLOR_0'])
    assert len(vertex)==len(colours)
    lo=[min(q[i] for q in vertex) for i in range(3)]
    hi=[max(q[i] for q in vertex) for i in range(3)]
    x,y,z=at
    angle=math.atan2(-x,-z)
    co,si=math.cos(angle),math.sin(angle)
    radius=min(math.hypot(x+a*co+c*si,z-a*si+c*co) for a,b,c in vertex)
    assert radius>RIM_M and 3.78<hi[1]+y<4.2 and abs(lo[1])<.001
    tri=doc['accessors'][m['indices']]['count']//3
    assert 400<tri<800 and 6<len(set(colours))<20
    return dict(asset=origin.name,triangles=tri,opaque_draws=1,size_bytes=origin.stat().st_size,
                sha256=hashlib.sha256(origin.read_bytes()).hexdigest(),
                authored_bounds_m=[round(high-low,3) for low,high in zip(lo,hi)],
                closest_vertex_to_arena_center_m=round(radius,3))


def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--json',type=Path);args=parser.parse_args()
    routes,positions=native_path_geometry()
    signs=[scan_asset(n,k) for n,k in zip(P0,positions)]
    assert sum(a['size_bytes'] for a in signs)<110000
    items=dict(offline_continuous_geometry=True,signs=signs,paths=routes,presentational_only=True)
    if args.json:args.json.write_text(json.dumps(items,indent=2)+'\n')
    print(f"PASS: {len(signs)} original opaque civic signs ({sum(x['size_bytes'] for x in signs)} bytes); "
          f"{sum(x['sampled_positions'] for x in routes)} signed route positions clear, "
          f"worst widest-avatar margin {min(x['conservative_widest_growth_clearance_m'] for x in routes):.3f} m.")
    for row in signs: print('ASTRAL SIGN GEOMETRY',json.dumps(row,ensure_ascii=False))


if __name__=='__main__':main()
