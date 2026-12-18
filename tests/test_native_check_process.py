#!/usr/bin/env python3
"""Real private process groups, a controlled split compiler message, timeout and ordinary success."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

from native_check_process import run_native_check


if __name__ == '__main__':
    with tempfile.TemporaryDirectory(prefix='bb-process-guard-') as name:
        d=Path(name)
        other=subprocess.Popen([sys.executable,'-c','import time;time.sleep(20)'],start_new_session=True)
        try:
            broken="import sys,time;print('SCRIPT ERR',end='',flush=True);time.sleep(.2);print('OR: Compile Error: controlled fixture',flush=True);time.sleep(30)"
            for case,body,limit,code,why in [('success',"print('PASS')",4,0,None),('compile',broken,20,1,'native compilation failed'),('timeout','import time;time.sleep(20)',.35,124,'deadline exceeded')]:
                started=time.monotonic()
                result=run_native_check([sys.executable,'-c',body],cwd=d,env=os.environ.copy(),log=d/(case+'.log'),timeout=limit)
                assert result==(code,why) and time.monotonic()-started<4 and other.poll() is None,(case,result)
            print('PASS native QA process guard: clean completion, split compiler error, hard cap; unrelated control session stayed alive.')
        finally:
            other.terminate()
            other.wait(timeout=4)
