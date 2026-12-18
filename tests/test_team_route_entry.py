#!/usr/bin/env python3
"""Actual two-process co-op charter, from source or an exact player pack.

Default: four bounded choice/rejoin/expiry regressions; add --recap-ui for real results.
Optional play probe: --case field --field-tier nightmare, from original gate and player positions.
Both roles always have isolated profiles. No Windows/Radmin certification is implied.
"""
import argparse
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
ENTRY = ROOT / 'tests' / 'team_route_entry.gd'


def run(case, engine, pack=None, terminal=False, recap_ui=False, field_tier="hard"):
    with tempfile.TemporaryDirectory(prefix='bb-charter-'+case+'-') as name, socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as probe:
        scratch = Path(name)
        probe.bind(('127.0.0.1',0)); port=probe.getsockname()[1];probe.close()
        peers={}; started=time.monotonic()
        def launch(role):
            home=scratch/role;home.mkdir();log=scratch/(role+'.log')
            game=['--main-pack',str(pack)] if pack else ['--path',str(ROOT)]
            env=dict(os.environ,XDG_DATA_HOME=str(home),XDG_CACHE_HOME=str(home),XDG_CONFIG_HOME=str(home),GODOT_SILENCE_ROOT_WARNING='1')
            with log.open('wb') as stream:
                cmd=[engine,'--headless',*game,'--max-fps','62' if role=='host' else '47','--script',str(ENTRY),'--',role,str(port),case,str(scratch)]
                if terminal or recap_ui:cmd.append('terminal')
                if recap_ui:cmd.append('recap_ui')
                if case=='field':cmd.append('field:'+field_tier)
                p=subprocess.Popen(cmd,cwd=home,env=env,stdout=stream,stderr=subprocess.STDOUT,stdin=subprocess.DEVNULL)
            peers[role]=(p,log)
        def guard():
            for who,(p,f) in peers.items():
                t=f.read_text(errors='replace');code=p.poll()
                if (code is not None and code!=0) or any(x in t for x in ('SCRIPT ERROR:', 'CHARTER ENTRY FAIL', 'Parse Error:', 'ERROR:', 'WARNING:')):
                    raise RuntimeError(f'{who}: {t[-3500:]}')
        try:
            launch('host'); end=time.monotonic()+15
            while not (scratch/'host-open').is_file():
                guard()
                if time.monotonic()>=end:raise TimeoutError('host did not open')
                time.sleep(.04)
            launch('guest');end=time.monotonic()+80
            while not all(p.poll() is not None for p,_ in peers.values()):
                guard()
                if time.monotonic()>=end:raise TimeoutError(f'{case} pair timed out')
                time.sleep(.07)
            guard()
            for who,(p,f) in peers.items():
                t=f.read_text(errors='replace'); assert f'CHARTER PASS {case} {who}' in t and p.returncode==0,(who,t)
                print(next(x for x in t.splitlines() if x.startswith('CHARTER PASS')),flush=True)
        except BaseException:
            for who,(_,f) in peers.items(): print(f'--- {who} '+f.read_text(errors='replace')[-3500:],flush=True)
            raise
        finally:
            for p,_ in peers.values():
                if p.poll() is None:p.terminate()
                try:p.wait(timeout=3)
                except subprocess.TimeoutExpired:p.kill();p.wait(timeout=3)
        print(f'PASS native team route {case} / UDP {port}, {time.monotonic()-started:.1f}s (normal two-seat HUD, original wallet and independent cards)',flush=True)


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--godot',default=os.getenv('GODOT') or shutil.which('godot4') or 'godot');p.add_argument('--pack',type=Path)
    p.add_argument('--case',choices=['default','split','agree','lapse','field'],action='append',dest='cases')
    p.add_argument('--terminal',action='store_true',help='also verify the real result packet and both private ledgers after each case')
    p.add_argument('--recap-ui',action='store_true',help='also read the actual outcome label on both players’ result screens; implies --terminal')
    p.add_argument('--field-tier',choices=('hard','nightmare'),default='hard',help='genuine challenge difficulty for the optional unstaged --case field')
    args=p.parse_args()
    for c in args.cases or ('default','split','agree','lapse'):run(c,args.godot,args.pack.resolve(strict=True) if args.pack else None,args.terminal,args.recap_ui,args.field_tier)
