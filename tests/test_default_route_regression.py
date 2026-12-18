#!/usr/bin/env python3
"""Compare the default native wave director on two player packs, with a non-vacuous opted-in control."""
import argparse,hashlib,json,os,re,shutil,subprocess,tempfile
from pathlib import Path
p=argparse.ArgumentParser(description=__doc__);p.add_argument('--old',type=Path,required=True);p.add_argument('--new',type=Path,required=True);p.add_argument('--godot',default=shutil.which('godot4') or 'godot4');a=p.parse_args()
fixture=Path(__file__).with_name('default_route_fingerprint.gd')
def digest(path):
 with path.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
bad=re.compile(r'^\s*ERROR:|^SCRIPT ERROR|\bParse Error\b|ObjectDB instances.*leaked|resources still in use',re.M)
def native(pack,positive):
 pack=pack.resolve(strict=True)
 with tempfile.TemporaryDirectory(prefix='bb-route-fingerprint-') as name:
  home=Path(name);env=dict(os.environ,XDG_DATA_HOME=name,XDG_CACHE_HOME=str(home/'cache'),XDG_CONFIG_HOME=str(home/'config'),GODOT_SILENCE_ROOT_WARNING='1')
  r=subprocess.run([a.godot,'--headless','--main-pack',str(pack),'--script',str(fixture)]+(['--','--positive-control'] if positive else []),cwd=home,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=140)
  if r.returncode or bad.search(r.stdout) or 'PASS complete native director' not in r.stdout:raise RuntimeError(r.stdout[-5000:])
  records={line.split(' ',1)[0]:json.loads(line.split(' ',1)[1]) for line in r.stdout.splitlines() if line.startswith(('DEFAULT_ROUTE_FINGERPRINT ','OPTED_ROUTE_FINGERPRINT '))}
  return {'pck':digest(pack),**records}
prior=native(a.old,False);now=native(a.new,True)
left=prior['DEFAULT_ROUTE_FINGERPRINT'];right=now['DEFAULT_ROUTE_FINGERPRINT'];control=now['OPTED_ROUTE_FINGERPRINT']
if left!=right:raise AssertionError(f'Unselected route changed: {left} != {right}')
if control['route_guards']!=72 or control['spawns']!=left['spawns']+72:raise AssertionError(control)
print(json.dumps({'old':prior,'new':now,'driver_sha256':digest(fixture)},sort_keys=True))
print(f"PASS neutral wave director: {left['waves']} seeded waves, {left['spawns']} emitted actors, {left['ticks']} quarter-second steps; 24 opted-in controls produced exactly 72 additional marked actors. No human or two-peer test is claimed here.")
