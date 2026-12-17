"""Compare a regenerated glTF inside its compact art-only release envelope."""
import argparse
import hashlib
import json
import math
from pathlib import Path

from check_glb import load, vals

LOOPS = {"idle", "walk", "run"}


def digest(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":"),
                                    ensure_ascii=False).encode()).hexdigest()


def static_contract(doc, data):
    primitive_keys = set()
    for mesh in doc["meshes"]:
        for primitive in mesh["primitives"]:
            primitive_keys.update(primitive["attributes"].values())
            if "indices" in primitive:
                primitive_keys.add(primitive["indices"])
            for target in primitive.get("targets", ()):
                primitive_keys.update(target.values())
    for skin in doc["skins"]:
        primitive_keys.add(skin["inverseBindMatrices"])
    structure = {key:value for key,value in doc.items()
                 if key not in {"animations", "accessors", "bufferViews", "buffers"}}
    structure["static_attributes"] = {
        i: {"format": {key:value for key,value in doc["accessors"][i].items() if key != "bufferView"},
            "data": vals(doc, data, i)}
        for i in sorted(primitive_keys)
    }
    return digest(structure)


def q_distance(a, b):
    dot = abs(sum(x*y for x,y in zip(a,b))) / (math.hypot(*a)*math.hypot(*b))
    return 2.0*math.acos(min(1.0,dot))


def clip_contract(doc, data):
    result={}
    for clip in doc["animations"]:
        name=clip["name"]
        rows=[]
        longest=0.0
        seam=0.0
        for channel in clip["channels"]:
            target=channel["target"]
            sampler=clip["samplers"][channel["sampler"]]
            times=vals(doc,data,sampler["input"])
            samples=vals(doc,data,sampler["output"])
            longest=max(longest,times[-1][0])
            if target["path"]=="rotation":
                jump=q_distance(samples[0],samples[-1])
            else:
                jump=math.dist(samples[0],samples[-1])
            seam=max(seam,jump)
            rows.append([target["node"],target["path"],sampler.get("interpolation","LINEAR"),times,samples])
        rows.sort(key=lambda row: (row[0],row[1]))
        result[name]=(digest([clip.get("extras",{}),rows]),longest,seam)
    return result


def validate(before, after):
    assert before.name==after.name
    old, old_bin=load(before)
    new, new_bin=load(after)
    old_static=static_contract(old,old_bin)
    assert old_static==static_contract(new,new_bin),(after,"static geometry, skin or materials changed")
    old_clips=clip_contract(old,old_bin)
    new_clips=clip_contract(new,new_bin)
    assert old_clips.keys()==new_clips.keys(),(after,"clip names changed")
    stable={}
    changed={}
    for name in old_clips:
        oh,ot,od=old_clips[name]
        nh,nt,nd=new_clips[name]
        assert abs(ot-nt)<.00001,(after,name,"duration changed",ot,nt)
        if name in LOOPS:
            assert nd < .005,(after,name,"loop does not close",nd)
        if oh==nh:
            stable[name]=nh
        else:
            assert name in LOOPS,(after,name,"nonloop action changed")
            changed[name]={"pre_end": round(od,6), "post_end":round(nd,6), "seconds":round(nt,6),
                           "before_clip_sha256":oh,"after_clip_sha256":nh}
    assert changed,(after,"no differing authored loop")
    return {"asset":after.name,"static_sha256":old_static,
            "old_glb_sha256":hashlib.sha256(before.read_bytes()).hexdigest(),
            "new_glb_sha256":hashlib.sha256(after.read_bytes()).hexdigest(),
            "delta_bytes":after.stat().st_size-before.stat().st_size,
            "changed":changed,"identical_actions":stable}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before",type=Path)
    parser.add_argument("after",type=Path)
    args=parser.parse_args()
    if args.before.is_dir():
        targets=sorted(args.after.glob("*.glb"))
        assert targets
        output=[validate(args.before/file.name,file) for file in targets]
    else:
        output=[validate(args.before,args.after)]
    for result in output:
        print(json.dumps(result,sort_keys=True))
    print(f"GAIT-DELTA PASS assets={len(output)} delta_bytes={sum(row['delta_bytes'] for row in output)}")

if __name__=="__main__":
    main()
