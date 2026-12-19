#!/usr/bin/env python3
"""Release-only exact-PCK LAN diagnostics, through production application resources."""
from pathlib import Path
import argparse, hashlib, json, os, re, signal, socket, subprocess, threading, time

p=argparse.ArgumentParser();p.add_argument('--pack', type=Path, required=True)
p.add_argument('--old-pack', type=Path);p.add_argument('--out', type=Path, required=True)
p.add_argument('--case', choices=['all','timeout','restore','version'], default='all')
p.add_argument('--driver', type=Path, default=Path(__file__).with_name('lan_report_entry.gd'))
p.add_argument('--godot', default='godot4'); a=p.parse_args()
if a.case in ('all','version') and a.old_pack is None:
    p.error('--old-pack from a published incompatible build is required to exercise version rejection')
pack=a.pack.resolve(strict=True);old=a.old_pack.resolve(strict=True) if a.old_pack else None;driver=a.driver.resolve(strict=True)
a.out=a.out.resolve();a.out.mkdir(parents=True, exist_ok=False)

def sha(path):
    with path.open('rb') as f: return hashlib.file_digest(f,'sha256').hexdigest()

def run(case):
    folder=a.out/case;folder.mkdir()
    with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as probe:
        probe.bind(('127.0.0.1',0));port=probe.getsockname()[1]
    processes={}
    stats={'forwarded_to_host':0,'forwarded_to_guest':0,'dropped_during_outage':0}
    relay=worker=None
    stop=threading.Event()
    if case=='restore':
        relay=socket.socket(socket.AF_INET,socket.SOCK_DGRAM)
        relay.bind(('127.0.0.1',0));relay.settimeout(.05)
        front=relay.getsockname()[1]
        backend=('127.0.0.1',port)
        def forward():
            guest=None
            while not stop.is_set():
                try:data,sender=relay.recvfrom(65536)
                except TimeoutError:continue
                if not sender[0]=='127.0.0.1':continue
                if (folder/'drop-traffic').exists() and not (folder/'resume-traffic').exists():
                    stats['dropped_during_outage']+=1
                    continue
                if sender==backend:
                    if guest is not None:
                        relay.sendto(data,guest);stats['forwarded_to_guest']+=1
                else:
                    guest=sender
                    relay.sendto(data,backend);stats['forwarded_to_host']+=1
        worker=threading.Thread(target=forward,daemon=True);worker.start()
    def start(role, payload=pack, connect_port=port):
        data=folder/role;data.mkdir()
        env=dict(os.environ,XDG_DATA_HOME=str(data),XDG_CACHE_HOME=str(data/'cache'),XDG_CONFIG_HOME=str(data/'config'),GODOT_SILENCE_ROOT_WARNING='1')
        args=[a.godot,'--headless','--main-pack',str(payload),'--max-fps','55','--script',str(driver),'--',role,str(connect_port),str(folder)]
        with (folder/(role+'.log')).open('wb') as f:
            processes[role]=subprocess.Popen(args,cwd=data,env=env,stdout=f,stderr=subprocess.STDOUT,start_new_session=True)
    def wait_for(test,t):
        until=time.monotonic()+t
        while time.monotonic()<until and not any(proc.poll() not in (0,None) for proc in processes.values()):
            if test(): return True
            time.sleep(.045)
        return False
    start_at=time.monotonic();success=False
    try:
        if case=='timeout':
            start('timeout')
            if wait_for(lambda:(folder/'listener-missing').exists(),10):
                start('timeout-host')
                if wait_for(lambda:(folder/'normal-admitted').exists(),11):start('full')
        elif case=='version':
            start('old-host',old)
            if wait_for(lambda:(folder/'host-open').exists(),6):start('version')
        else:
            start('restore-host')
            if wait_for(lambda:(folder/'host-open').exists(),6):start('restore-guest',connect_port=front)
        wait_for(lambda:all(proc.poll() is not None for proc in processes.values()),55)
        logs={role:(folder/(role+'.log')).read_text(errors='replace') for role in processes}
        expect=3 if case=='timeout' else 2
        success=len(processes)==expect and all(proc.poll()==0 and f'LAN REPORT PASS {role} ' in logs[role] and not re.search(r'^\s*ERROR:|^SCRIPT ERROR|Parse Error|ObjectDB instances.*leaked|resources still in use',logs[role],re.M) for role,proc in processes.items())
        if case=='restore':
            success=success and all(n>0 for n in stats.values())
            print('RESTORE native loopback datagrams',stats,flush=True)
        print(('PASS' if success else 'FAIL'), 'LAN report',case,round(time.monotonic()-start_at,2),flush=True)
        if not success:
            for k,v in logs.items(): print(k,v[-2200:],flush=True)
        return {'case':case,'passed':success,'seconds':round(time.monotonic()-start_at,2),'processes':list(processes),'relay':stats if case=='restore' else None,'last':{r:v.strip().splitlines()[-4:] for r,v in logs.items()}}
    finally:
        if relay is not None:
            stop.set();worker.join(timeout=1);relay.close()
        for proc in processes.values():
            if proc.poll() is None:
                os.killpg(proc.pid,signal.SIGTERM)
                try:proc.wait(timeout=3)
                except subprocess.TimeoutExpired:os.killpg(proc.pid,signal.SIGKILL);proc.wait(timeout=3)

results=[run(case) for case in (['timeout','version','restore'] if a.case=='all' else [a.case])]
(a.out/'receipt.json').write_text(json.dumps({'pck_sha256':sha(pack),'old_pck_sha256':sha(old) if old else None,'native_loopback_enet':True,'physical_windows_radmin':False,'results':results},indent=2)+'\n')
raise SystemExit(0 if all(row['passed'] for row in results) else 1)
