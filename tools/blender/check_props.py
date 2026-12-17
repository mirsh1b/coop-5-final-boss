"""Validate lightweight original environment props and museum-only metadata."""
import argparse
from pathlib import Path
import json,math
from check_glb import load,vals

BOUNDS={
    'crystal_arch': (5.0,5.5,1.4),
    'ice_monolith': (1.8,3.5,1.5),
    'wind_bell': (.72,2.11,.65),
}


def check(path, limits=None):
    doc,binary=load(path)
    assert not any(doc.get(key) for key in ['skins','animations','textures','images','cameras','lights']),(path,'external or moving asset')
    assert len(doc['meshes'])==1 and len(doc['materials'])<=2,(path,'multiple meshes or surfaces')
    points=[];colors=set();triangles=0
    for primitive in doc['meshes'][0]['primitives']:
        attributes=primitive['attributes']
        assert set(attributes)=={'POSITION','NORMAL','COLOR_0'},(path,attributes)
        p=vals(doc,binary,attributes['POSITION'])
        color=vals(doc,binary,attributes['COLOR_0'])
        assert len(p)==len(color)
        points+=p;colors.update(color)
        triangles+=doc['accessors'][primitive['indices']]['count']//3
    assert triangles < 2250 and len(colors)>=5
    assert all(math.isfinite(x) for p in points for x in p)
    lo=[min(p[i] for p in points) for i in range(3)]
    hi=[max(p[i] for p in points) for i in range(3)]
    ext=[hi[i]-lo[i] for i in range(3)]
    assert -.002<=lo[1]<.035,(path,'floor',lo[1])
    if path.parent.name=='workshop':
        assert 1.20<=ext[1]<=2.50, (path,'height',ext[1])
        max_radius=max(math.hypot(q[0],q[2]) for q in points)
        assert max_radius<=1.35, (path,'radius',max_radius)
    if limits:
        assert all(ext[i]<=limits[i]+.001 for i in range(3)),(path,ext,limits)
    return {'file':path.name,'size':path.stat().st_size,'triangles':triangles,
            'bounds_m':list(map(lambda u:round(u,3),ext)),'palette_swatches':len(colors),
            'surfaces':len(doc['meshes'][0]['primitives'])}


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('paths',nargs='+',type=Path)
    args=p.parse_args()
    total=0
    for path in args.paths:
        spec=check(path,BOUNDS.get(path.stem))
        total+=spec['size']
        print('PROP QA '+json.dumps(spec))
    assert total<600_000,total
