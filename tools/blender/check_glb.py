"""Check the uncompressed glTF skin/animation contract without third-party tools."""
import argparse,json,struct,math
from pathlib import Path

CLIPS={'idle','walk','run','attack_1','attack_2','attack_3','special','cast','jump','land','dash','hurt','death','transform','revive','ultimate'}
MARKERS={'Hand_R','Hand_L','Cast','Head','FX_Chest'}
TYPES={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
FORMATS={5120:'b',5121:'B',5122:'h',5123:'H',5125:'I',5126:'f'}


def load(path):
    blob=path.read_bytes();magic,version,total=struct.unpack_from('<4sII',blob)
    assert (magic,version,total)==(b'glTF',2,len(blob)),path
    n,kind=struct.unpack_from('<I4s',blob,12);assert kind==b'JSON'
    doc=json.loads(blob[20:20+n]);b,kind=struct.unpack_from('<I4s',blob,20+n);assert kind==b'BIN\x00'
    binary=blob[28+n:28+n+b]
    assert b>=doc['buffers'][0]['byteLength']
    return doc,binary


def vals(doc,blob,idx):
    a=doc['accessors'][idx];v=doc['bufferViews'][a['bufferView']]
    fmt='<'+TYPES[a['type']]*FORMATS[a['componentType']];length=struct.calcsize(fmt)
    off=v.get('byteOffset',0)+a.get('byteOffset',0);stride=v.get('byteStride',length)
    return [struct.unpack_from(fmt,blob,off+i*stride) for i in range(a['count'])]


def check(path):
    d,b=load(path);nodes=d['nodes'];clips={a['name']:a for a in d['animations']}
    assert set(clips)==CLIPS,(path,sorted(set(clips)^CLIPS))
    assert len(d['skins'])==1,path
    skin=d['skins'][0];joint_ids=set(skin['joints']);joints={nodes[j]['name'] for j in joint_ids}
    assert len(joints)>=14 and 'Root' in joints,path
    parents={c:i for i,n in enumerate(nodes) for c in n.get('children',[])}
    markers={n.get('extras',{}).get('boss_attachment'):i for i,n in enumerate(nodes) if n.get('extras',{}).get('boss_attachment')}
    assert set(markers)==MARKERS,path
    for marker,index in markers.items():assert parents[index] in joint_ids,marker
    count=0;tri=0;poses=[]
    for mesh in d['meshes']:
        for primitive in mesh['primitives']:
            a=primitive['attributes'];idx=primitive['indices'];tri+=d['accessors'][idx]['count']//3
            count+=d['accessors'][a['POSITION']]['count'];poses+=vals(d,b,a['POSITION'])
            for ws in vals(d,b,a['WEIGHTS_0']):assert abs(sum(ws)-1)<1e-3 and all(0<=w<=1 for w in ws),(path,ws)
            for js in vals(d,b,a['JOINTS_0']):assert all(0<=j<len(joint_ids) for j in js),(path,js)
    assert 0<=min(p[1] for p in poses)<=.03, (path,min(p[1] for p in poses))
    assert max(p[1] for p in poses)>4.0,path
    for name,clip in clips.items():
        animated=set()
        for ch in clip['channels']:
            targ=ch['target'];sampler=clip['samplers'][ch['sampler']]
            key=nodes[targ['node']]['name']; samples=vals(d,b,sampler['output'])
            assert all(math.isfinite(x) for sample in samples for x in sample),(name,key)
            if key=='Root' and targ['path']=='translation':
                assert all(max(map(abs,s))<1e-3 for s in samples),(path,name,samples)
            if any(sum(abs(x-y) for x,y in zip(samples[0],row))>.015 for row in samples[1:]):
                animated.add(key)
        assert len(animated)>=4,(path,name,animated)
        if name in ('walk','run'):
            knees=({'Body','Lobe.L','Lobe.R','Crown'} if path.stem.startswith('glups') else
                    {'Thigh.L','Thigh.R','Shin.L','Shin.R','RearThigh.L','RearThigh.R'} if path.stem.startswith('drakar') else
                    {'Thigh.L','Thigh.R','Shin.L','Shin.R'})
            assert knees.issubset(animated),(path,name,animated)
    return {'actor':path.name,'bytes':path.stat().st_size,'joints':len(joints),'triangles':tri,'vertices':count,
            'animations':len(clips),'materials':len(d['materials']),'rest_floor':round(min(p[1] for p in poses),4),
            'markers':len(markers),'joint_list':joints}


if __name__=='__main__':
    cli=argparse.ArgumentParser();cli.add_argument('paths',nargs='+',type=Path);args=cli.parse_args();seen={}
    for p in args.paths:
        row=check(p);joints=row.pop('joint_list');print(json.dumps(row));actor=p.stem.removesuffix('_evo').removesuffix('_apex')
        if actor in seen:assert seen[actor]==joints, actor
        seen[actor]=joints
