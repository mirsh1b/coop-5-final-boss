"""Bound the process group created for this one native Linux/WSL QA case."""
import os
import re
import signal
import subprocess
import time

# These errors cannot turn into a passing gameplay case. A custom SceneTree
# can survive its own failed script constructor and would otherwise idle for
# the whole timeout, while every other serialized two-player check waits.
COMPILER_STOP = re.compile(rb"^\s*SCRIPT ERROR:\s*(?:Parse|Compile) Error:|^ERROR:\s*Failed to load script[^\n]*[Cc]ompilation failed", re.M)


def run_native_check(command, *, cwd, env, log, timeout):
    with log.open('wb') as output, log.open('rb') as observe:
        child = subprocess.Popen(command, cwd=cwd, env=env, stdout=output, stderr=subprocess.STDOUT, start_new_session=True)
        end = time.monotonic() + timeout
        previous = b''
        reason = None
        while child.poll() is None:
            current = observe.read(65536)
            if current and COMPILER_STOP.search(previous + current):
                reason = 'native compilation failed'
                break
            previous = (previous + current)[-1200:]
            if time.monotonic() >= end:
                reason = 'deadline exceeded'
                break
            time.sleep(.12)
        if reason is None:
            return child.wait(), None
        # The pid is the unique session/process-group leader created above.
        # Do not signal a name match, the caller's group, or other game sessions.
        try:
            os.killpg(child.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        try:
            child.wait(timeout=2)
        except subprocess.TimeoutExpired:
            try:
                os.killpg(child.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            child.wait(timeout=3)
        return (124 if reason == 'deadline exceeded' else 1), reason
