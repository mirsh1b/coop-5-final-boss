#!/usr/bin/env python3
"""Independent, no-engine sanity checks: paid gates, contact invariants, geometric crossings and budgets."""
from pathlib import Path
import itertools,json,math,re,random
ROOT=Path(__file__).resolve().parents[1]
D=lambda n:json.loads((ROOT/'data'/(n+'.json')).read_text())
H=D('characters')['characters']; C=D('upgrades'); R=D('relics')['relics']; SHOP={x['id']:x for x in D('meta_unlocks')['items'] if x.get('category')=='draft_pack' and x['implemented']}; SCRIPT=(ROOT/'scripts/progression/duet_relics.gd').read_text(); WORLD=(ROOT/'scripts/combat/combat_world.gd').read_text(); FX=(ROOT/'scripts/combat/combat_fx.gd').read_text()
IDS={'half_throne.relay_seal':('draft.half_throne','relay_seal',frozenset(H)),'bone_registry.wake_bell':('draft.bone_registry','wake_bell',{'mortis','glups'}),'storm_mason.storm_wire':('draft.storm_mason','storm_wire',{'gromm','zevron'})}

def flatdot(a,b):return sum(x*y for x,y in zip(a,b))
def mul(a,k):return tuple(x*k for x in a)
def add(a,b):return tuple(x+y for x,y in zip(a,b))
def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def project(p,a,b):
 axis=sub(b,a);gap=math.sqrt(flatdot(axis,axis));u=sub(p,a)
 return flatdot(u,axis)/(gap*gap),(axis[0]*u[1]-axis[1]*u[0])/gap

def crosses(a,b,p,q):
 u,s=project(p,a,b);v,t=project(q,a,b)
 return .04<=u<=.96 and .04<=v<=.96 and min(abs(s),abs(t))>=.32 and s*t<0 and flatdot(sub(p,q),sub(p,q))<=25

def reference_crosses(a,b,p,q):
 # Independent explicit line intersection on the two open segments, then the
 # specified dead-band/teleport conditions; no sign test on the input x/y axes.
 axis=sub(b,a);perp=(-axis[1],axis[0]);denom=flatdot(sub(q,p),perp)
 if abs(denom)<1e-8:return False
 c=flatdot(sub(a,p),perp)/denom
 if not 0<c<1:return False
 hit=add(p,mul(sub(q,p),c));sg=flatdot(axis,axis);ap=flatdot(sub(p,a),axis)/sg;aq=flatdot(sub(q,a),axis)/sg
 if not .04<=ap<=.96 or not .04<=aq<=.96:return False
 def perpendicular_dist(t):
  along=flatdot(sub(t,a),axis)/sg;foot=add(a,mul(axis,along));return math.dist(t,foot)
 return math.dist(p,q)<=5 and min(perpendicular_dist(p),perpendicular_dist(q))>=.32 and min(math.dist(hit,a),math.dist(hit,b))>0

def sequence_model(trace,window):
 tags={};cool=0.;fires=[]
 for n,(clock,who,target,real) in enumerate(trace):
  if who==-1:tags.clear();continue
  if not real or clock<cool:continue
  stage,expires=tags.get(target,(0,-1.))
  if clock>expires:stage=0
  if who==0 and stage in (0,1):tags[target]=(1,clock+window)
  elif who==1 and stage==1:tags[target]=(2,expires)
  elif who==0 and stage==2:fires.append(n);tags.clear();cool=clock+round(R['relay_seal']['interval']*1000)
 return fires

def sequence_oracle(trace,window):
 # Brute-force matching indices instead of carrying a mark/stage per target.
 enabled=0.;base=0;fires=[]
 for z,(end,who,target,valid) in enumerate(trace):
  if who==-1:base=z+1;continue
  if who!=0 or not valid or end<enabled:continue
  if any(trace[x][1:]==(0,target,True) and trace[y][1:]==(1,target,True) and trace[x][0]>=enabled and end-trace[x][0]<=window for x,y in itertools.combinations(range(base,z),2)):
   fires.append(z);base=z+1;enabled=end+round(R['relay_seal']['interval']*1000)
 return fires

def main():
 assert len(C['order'])==len(C['upgrades'])==len(set(C['order']))==82 and len(R)==8 and len(SHOP)==4
 assert 'source.is_empty()' in WORLD and 'and source != "duet_relic"' in WORLD and 'slot' not in R['storm_wire'];assert '"wire_preview"' in FX and 'now + 0.80' in SCRIPT
 gates=permitted=0
 for hero,size,w in itertools.product(H,range(3),range(31)):
  for packs in itertools.combinations(SHOP,size):
   for card,(decree,relic,eligible) in IDS.items():
    obj=C['upgrades'][card]; spec=R[relic]
    actual=(obj.get('unlock') in packs and w>=obj['min_wave'] and hero in obj.get('characters',H)); expected=(decree in packs and w>=2 and hero in eligible)
    assert actual==expected and obj['max_stacks']==1 and obj['relic']==relic and obj['name']==spec['name'] and len(spec['summary'])>30 and obj['min_wave']==2
    assert not any(key in obj for key in ('multiply','add','variant','boon')) and not any(k in spec for k in ('heal','revive','currency'))
    gates+=1;permitted+=actual
 rng=random.Random(31055);crossn=matches=0
 for i in range(24_000):
  theta=rng.uniform(-math.pi,math.pi);u=(math.cos(theta),math.sin(theta));v=(-u[1],u[0]);a=(rng.uniform(-20,20),rng.uniform(-20,20));b=add(a,mul(u,rng.uniform(5,14)))
  def pos():return add(add(a,mul(sub(b,a),rng.uniform(-.3,1.3))),mul(v,rng.uniform(-3.2,3.2)))
  p,q=pos(),pos(); actual=crosses(a,b,p,q); assert actual==reference_crosses(a,b,p,q)==crosses(b,a,p,q)==crosses(a,b,q,p)
  assert not crosses(a,b,p,p);crossn+=1;matches+=actual
 tr_count=triggers=0;win=round(R['relay_seal']['window']*1000)
 for i in range(12_000):
  trace=[];clock=0
  for _ in range(24):
   clock+=rng.choice([80,220,850,1100,2950]);who=rng.choices([-1,0,1],[.025,.49,.485])[0];trace.append((clock,who,rng.choice([1,1,2]),rng.random()>.13))
  result=sequence_model(trace,win);expect=sequence_oracle(trace,win);assert result==expect,(trace,result,expect)
  assert all(trace[right][0]-trace[left][0]>=round(R['relay_seal']['interval']*1000) for left,right in zip(result,result[1:]));tr_count+=1;triggers+=len(result)
 assert R['storm_wire']['max_targets']==3 and R['storm_wire']['interval']==7.5 and R['wake_bell']['interval']==11.0
 print(f'PASS: {gates:,} paid hero/wave/loadout eligibility checks ({permitted:,} eligible), {crossn:,} independent geometric crossings ({matches:,} genuine), {tr_count:,} fight histories/{tr_count*24:,} events ({triggers:,} actual bounded combos). 82 cards, 8 real relics; no flat modifiers or automatic HP/F.')
if __name__=='__main__':main()
