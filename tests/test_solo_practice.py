#!/usr/bin/env python3
"""Normal one-seat practice entry or assisted full coverage, with an exact player pack."""
from argparse import ArgumentParser
import os
from pathlib import Path
import re
from shutil import which
from tempfile import TemporaryDirectory
from native_check_process import run_native_check

def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('--pack', type=Path, required=True)
    parser.add_argument('--godot', default=which('godot4') or 'godot4')
    parser.add_argument('--case', choices=('defeat', 'campaign'), required=True)
    a = parser.parse_args()
    pack = a.pack.resolve(strict=True)
    exe = which(str(a.godot))
    assert exe, 'Godot 4.8 binary not found'
    with TemporaryDirectory(prefix='BB practice QA ') as name:
        session = Path(name)
        env = dict(os.environ, XDG_DATA_HOME=name, XDG_CONFIG_HOME=str(session/'config'),
                   XDG_CACHE_HOME=str(session/'cache'), GODOT_SILENCE_ROOT_WARNING='1')
        size = ['680','440'] if a.case=='defeat' else ['1280','720']
        args = [exe,'--headless','--main-pack',str(pack),'--max-fps','55','--script',
                str(Path(__file__).with_name('solo_practice_entry.gd').resolve()),
                '--',a.case,'citadel','2',*size]
        log=session/'solo.log'
        code,stopped=run_native_check(args,cwd=session,env=env,log=log,timeout=82)
        output=log.read_text(errors='replace');print(output,end='')
        bad=re.search(r'^\s*ERROR:|^SCRIPT ERROR|Parse Error|ObjectDB instances.*leaked|resources still in use',output,re.M)
        if stopped:
            print(stopped)
        return bool(code!=0 or stopped or bad or not re.search(r'^SOLO PRACTICE PASS '+a.case+r'\b',output,re.M))

if __name__=='__main__':
    raise SystemExit(main())
