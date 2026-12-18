#!/usr/bin/env python3
"""Switch to the new arena in a real lobby, open its physical cover with player inputs,
restore the broken geometry in a rejoined guest, then reopen the host's saved selector.
Use --pack to test the shipped game data externally on native Linux Godot (not Windows).
"""
import argparse
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time

ROOT=Path(__file__).resolve().parents[1]
GODOT=os.getenv('GODOT',shutil.which('godot4') or 'godot4')
BOOT='''extends SceneTree
func _initialize() -> void: call_deferred("boot")
func boot() -> void:
    var s:=load(OS.get_environment("BB_PALACE_FIXTURE")) as GDScript
    if s==null or not s.can_instantiate():
        quit(2)
        return
    root.add_child(s.new())
'''
BAD=re.compile(r'^ERROR:|^SCRIPT ERROR:|resources still in use|ObjectDB instances were leaked',re.M)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--arena',choices=('sun_palace','sky_terrace','astral_borough'),default='sun_palace')
    p.add_argument('--shutter',action='store_true',help='City only: break the paired shutter from the far side using primary melee only')
    p.add_argument('--pack',type=Path);p.add_argument('--host-fps',type=int,default=23);p.add_argument('--guest-fps',type=int,default=65)
    opts=p.parse_args()
    if not sys.platform.startswith('linux') or not all(12<=v<=240 for v in (opts.host_fps,opts.guest_fps)):
        p.error('Linux/WSL and FPS caps from 12 to 240 required (isolated XDG saves).')
    if opts.pack and not opts.pack.is_file():p.error('PCK not found')
    if opts.shutter and opts.arena!='astral_borough':p.error('--shutter requires --arena astral_borough')
    with tempfile.TemporaryDirectory(prefix='Boss Brothers — Дворец полудня ') as directory:
        scratch=Path(directory);boot=scratch/'entry.gd';boot.write_text(BOOT)
        with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as probe:
            probe.bind(('127.0.0.1',0));port=probe.getsockname()[1]
        units=[]
        def start(role):
            host=role in ('host','home');home=scratch/('profile-host' if host else 'profile-guest');home.mkdir(exist_ok=True)
            log=scratch/f'{role}.log';args=[GODOT,'--headless','--max-fps',str(opts.host_fps if host else opts.guest_fps)]
            args+=['--main-pack',str(opts.pack.resolve())] if opts.pack else ['--path',str(ROOT)]
            args+=['--script',str(boot),'--',role,str(port)]
            with log.open('wb') as out:
                proc=subprocess.Popen(args,cwd=scratch,stdout=out,stderr=subprocess.STDOUT,stdin=subprocess.DEVNULL,
                    env={**os.environ,'XDG_DATA_HOME':str(home),'XDG_CONFIG_HOME':str(home/'config'),'XDG_CACHE_HOME':str(home/'cache'),
                         'BB_QA_REGION':opts.arena,'BB_QA_SHUTTER':'1' if opts.shutter else '0','BB_PALACE_FIXTURE':str(ROOT/'tests/sun_palace_entry.gd'),'GODOT_SILENCE_ROOT_WARNING':'1'})
            unit=proc,log;units.append(unit);return unit
        def marker(unit,key,duration=22):
            proc,path=unit;deadline=time.monotonic()+duration
            while True:
                text=path.read_text(errors='replace');found=re.search(rf'^PALACE {key} (.*)$',text,re.M)
                if BAD.search(text):raise AssertionError(f'game error in {path.name}')
                if found:return found[1].strip()
                if time.monotonic()>deadline or proc.poll() is not None:raise AssertionError(f'{path.name}: missing {key}')
                time.sleep(.055)
        def exits(unit):
            proc,path=unit
            assert proc.wait(timeout=10)==0 and not BAD.search(path.read_text(errors='replace')),path.name
        try:
            host=start('host');marker(host,'OPEN');guest=start('guest')
            marker(host,'CONSENT');marker(guest,'CONSENT')
            match=marker(host,'MATCH');assert match==marker(guest,'MATCH') and match
            run=marker(host,'LIVE');assert run==marker(guest,'LIVE') and run
            if opts.arena=='astral_borough':
                marker(host,'SEALED');marker(guest,'SEALED')
            if opts.shutter:marker(host,'SHUTTER_AIM',35)
            assert run==marker(host,'CLEAR',50)==marker(guest,'CLEAR')
            guest[0].kill();guest[0].wait(timeout=5);marker(host,'GAP',30)
            resumed=start('return');assert marker(resumed,'MATCH')==match
            assert marker(resumed,'RESUMED',36)==run
            marker(host,'HOST_DONE',25);exits(resumed);exits(host)
            home=start('home');marker(home,'PREFERENCES');exits(home)
            print(f'PASS {opts.arena}: actual lobby map change & fresh consent, two real native peers and enemies, player-cast cover opening, '
                  f'physical passability on fresh guest rejoin, saved pick on host restart; caps {opts.host_fps}/{opts.guest_fps}.')
        except BaseException:
            for _,path in units: print(f'--- {path.name}\n{path.read_text(errors="replace")[-4000:]}',flush=True)
            raise
        finally:
            for proc,_ in units:
                if proc.poll() is None:proc.kill()
                proc.wait(timeout=6)


if __name__=='__main__':main()
