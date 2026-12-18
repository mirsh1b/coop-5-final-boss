"""Audit fantasy enemy glTFs without a Blender or Godot dependency."""
import json
from pathlib import Path
import math
import sys
from check_glb import load, vals

TRACKS = {'idle','walk','run','attack_1','cast','hurt','death'}
EXPECTED = {'general':(2.44,1.08),'dragon_slayer':(2.79,1.29),'twins':(2.45,1.05), 'twins_moon':(2.45,1.05), 'banner': (1.92,.91), 'engineer': (1.69,1.12), 'swordsman': (1.78,.64), 'shieldbearer': (1.9,.78), 'archer': (1.72,.91),
            'captain': (2.46,1.10), 'king': (3.68,1.42), 'archmage': (2.36,1.22),
            'paladin': (2.74,1.25), 'golem': (2.78,1.14), 'frost_mage': (1.87,1.09), 'fire_mage': (1.87,1.12), 'healer': (1.81,1.08)}


def check(path):
    d,b=load(path)
    assert len(d['skins'])==1,path
    names=[n['name'] for n in d['nodes']]
    joints={names[j] for j in d['skins'][0]['joints']}
    assert len(joints)==(27 if path.stem=='general' else 25 if path.stem in ('dragon_slayer','banner') else 23) and {'Root','Foot.L','Foot.R','Hand.L','Hand.R'}<=joints, path
    if path.stem=='general':
        assert {'Kit.Tower','Kit.Furnace','Kit.Prism','Kit.Standard'} <= joints,path
    if path.stem=='dragon_slayer':
        assert {'Vane.L','Vane.R'} <= joints,path
    if path.stem=='banner':
        assert {'Pennon','PennonTip'} <= joints,path
    assert len(d['meshes'])==1,path
    tri=0
    positions=[]
    for p in d['meshes'][0]['primitives']:
        attr=p['attributes']
        tri+=d['accessors'][p['indices']]['count']//3
        positions+=vals(d,b,attr['POSITION'])
        for w in vals(d,b,attr['WEIGHTS_0']):
            assert abs(sum(w)-1.)<.001 and all(0.<=v<=1. for v in w),(path,w)
    assert tri<=2400,(path,tri)
    floor=min(p[1] for p in positions)
    height=max(p[1] for p in positions)
    expected,windup=EXPECTED[path.stem]
    assert 0<=floor<.02,path
    assert expected*.90<height<expected*1.22,(path,height,expected)
    tracks = TRACKS | ({'kneel'} if path.stem in ('twins','twins_moon') else set())
    if path.stem=='general':
        tracks |= {'cast_censer','cast_prism','cast_standard','cast_command','ready_censer','ready_prism','ready_standard'}
    if path.stem=='dragon_slayer':
        tracks |= {'cast_crosswind','cast_downbeat','open_single','open_double'}
    assert {a['name'] for a in d['animations']}==tracks,path
    for a in d['animations']:
        name=a['name']
        if name in ('attack_1','cast','cast_crosswind','cast_downbeat','cast_censer','cast_prism','cast_standard','cast_command'):
            when=a.get('extras',{}).get('visible_contact_seconds')
            assert when is not None and abs(when-windup)<1/60,(path,name,when)
        changed=set()
        for ch in a['channels']:
            t=ch['target']
            bone=names[t['node']]
            samples=vals(d,b,a['samplers'][ch['sampler']]['output'])
            assert all(math.isfinite(x) for s in samples for x in s), (path,name,bone)
            if bone=='Root' and t['path']=='translation':
                assert all(max(map(abs,s))<.001 for s in samples),(path,name,'root movement')
            if any(sum(abs(x-y) for x,y in zip(samples[0],s))>.006 for s in samples[1:]):
                changed.add(bone)
        assert len(changed)>=5,(path,name,changed)
        if path.stem=='banner':
            assert {'Pennon','PennonTip'} <= changed,(path,name,'inactive cloth')
        if name in ('run','walk'):
            assert {'Thigh.L','Shin.L','Thigh.R','Shin.R'}<=changed,(path,name)
    assert path.stat().st_size<(710_000 if path.stem=='general' else 660_000 if path.stem=='dragon_slayer' else 500_000),path
    return {'model':path.stem,'triangles':tri,'joints':len(joints),'clips':len(tracks),
            'height':round(height,3),'floor':round(floor,3),'bytes':path.stat().st_size}


if __name__=='__main__':
    paths=[Path(p) for p in sys.argv[1:]]
    assert paths
    for p in paths:
        print('LEGION-GLB '+json.dumps(check(p)))
