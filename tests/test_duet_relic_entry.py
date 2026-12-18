#!/usr/bin/env python3
"""Two real Godot LAN processes, isolated fixture careers, actual private choices and cast effects."""
import argparse
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time

ROOT=Path(__file__).resolve().parents[1]
ENTRY=ROOT/'tests/duet_relic_entry.gd'


def run(engine,pack=None):
    with tempfile.TemporaryDirectory(prefix='bb-duet-relics-') as name, socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as probe:
        scratch=Path(name)
        probe.bind(('127.0.0.1',0)); port=probe.getsockname()[1]; probe.close()
        peers={}
        def launch(role):
            home=scratch/role;home.mkdir();log=scratch/(role+'.log')
            where=['--main-pack',str(pack)] if pack else ['--path',str(ROOT)]
            env={**os.environ,'BB_RELIC_SYNC':str(scratch),'XDG_DATA_HOME':str(home),'XDG_CONFIG_HOME':str(home),'XDG_CACHE_HOME':str(home),'GODOT_SILENCE_ROOT_WARNING':'1'}
            with log.open('w') as stream:
                p=subprocess.Popen([engine,'--headless',*where,'--max-fps','65','-s',str(ENTRY),'--',role,str(port)],cwd=home,env=env,stdout=stream,stderr=subprocess.STDOUT,stdin=subprocess.DEVNULL)
            peers[role]=(p,log)
        def wait(role,marker,seconds):
            end=time.monotonic()+seconds
            while time.monotonic()<end:
                for who,(p,log) in peers.items():
                    out=log.read_text(errors='replace')
                    if (p.poll() is not None and (p.returncode != 0 or f'RELIC PASS {who}:' not in out)) or any(x in out for x in ('RELIC ENTRY FAIL:', 'SCRIPT ERROR:', 'Parse Error:', 'ERROR:', 'WARNING:')):
                        raise AssertionError(f'{who}: {out[-5000:]}')
                lines=peers[role][1].read_text(errors='replace').splitlines()
                if any(line.startswith(marker) for line in lines):return
                time.sleep(.075)
            raise AssertionError(f'{role}: timeout waiting for {marker}')
        try:
            launch('host');wait('host','RELIC OPEN',30);launch('guest')
            wait('host','RELIC PASS host',85);wait('guest','RELIC PASS guest',15)
            for who,(p,log) in peers.items():
                code=p.wait(timeout=12); out=log.read_text(errors='replace')
                if code!=0 or any(x in out for x in ('ERROR:', 'WARNING:', 'Parse Error:')):
                    raise AssertionError(f'{who}: unclean natural exit {code}: {out[-5000:]}')
        finally:
            for who,(p,log) in peers.items():
                print(who,log.read_text(errors='replace')[-5000:],flush=True)
                if p.poll() is None:p.terminate()
                try:p.wait(timeout=4)
                except subprocess.TimeoutExpired:p.kill();p.wait(timeout=4)
    print('PASS two real private drafts, one independently purchased deck, three normal-speed ENet projectile kills, genuine replicated enemy displacement conditional on a fallen partner, no automatic revive, a separate real held-F channel, unchanged wallets, both actual menu shutdowns and clean zero exits.')

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--godot',default=os.getenv('GODOT') or shutil.which('godot4') or 'godot');p.add_argument('--pack',type=Path);a=p.parse_args();run(a.godot,a.pack.resolve() if a.pack else None)
