"""Exercise the real session shell with a disposable fake pmset. No privileges."""
import os
from pathlib import Path
import re
import subprocess
import tempfile
import time
from contextlib import contextmanager

root = Path(__file__).resolve().parents[1]
source = (root / '.build/guard.sh').read_text()
simulator = '''#!/bin/sh
case "$*" in
    '-g')
        echo 'System-wide power settings:'
        [ -e unreadable ] && exit 1
        if [ -e state ]; then echo " SleepDisabled   $(cat state)"; fi
        ;;
    '-g batt')
        echo "Now drawing from 'Battery Power'"
        echo " -InternalBattery-0 (id=1234) $(cat battery)%; discharging; present: true"
        ;;
    '-a disablesleep 1')
        echo on >> calls
        [ -e deny ] && exit 1
        echo 1 > state
        ;;
    '-a disablesleep 0')
        echo off >> calls
        [ -e broken ] && exit 1
        echo 0 > state
        ;;
    'sleepnow')
        echo sleep >> calls
        if [ -e refuse ]; then exit 1; fi
        ;;
    *) exit 127 ;;
esac
'''
@contextmanager
def run(percent, flags=(), state=None):
    with tempfile.TemporaryDirectory() as path:
        d = Path(path)
        (d/'lease').mkdir()
        (d/'battery').write_text(str(percent))
        (d/'calls').touch()
        (d/'mock').write_text(simulator)
        (d/'mock').chmod(0o700)
        for flag in flags:
            (d/flag).touch()
        if state is not None:
            (d/'state').write_text(str(state))
        owner = subprocess.Popen(['/bin/sleep','20'])
        script = re.sub(r'(?m)^owner=.*$', f'owner={owner.pid}', source)
        script = re.sub(r'(?m)^lease=.*$', 'lease=./lease', script)
        script = re.sub(r'(?m)^ready=.*$', 'ready=./ready', script)
        script = script.replace('/usr/bin/pmset', './mock').replace('/bin/sleep 2', '/bin/sleep .02').replace('/bin/sleep 1','/bin/sleep .02')
        assert '/usr/bin/pmset' not in script and '/private/' not in script
        proc = subprocess.Popen(['/bin/sh','-c',script],cwd=d,stdout=subprocess.PIPE,text=True)
        def done(expected,calls):
            actual = proc.communicate(timeout=5)[0].strip()
            assert expected in actual, (expected, actual)
            assert (d/'calls').read_text().split() == calls, (expected,(d/'calls').read_text())
            print('PASS', expected, calls)
        try:
            yield d,owner,proc,done
        finally:
            for child in (owner,proc):
                if child.poll() is None:
                    child.kill()
                child.wait()
def publish(file, value):
    # The monitor reads concurrently. Never expose a truncated intermediate
    # file as an empty battery reading during a valid level change.
    temp = file.with_suffix('.next')
    temp.write_text(str(value))
    os.replace(temp, file)


def active(d):
    for _ in range(150):
        if (d/'ready').is_dir(): return
        time.sleep(.01)
    raise AssertionError('session failed to start')
for level in [0,14,15]:
    with run(level) as (_,_,_,done): done('low', [])
with run('missing') as (_,_,_,done): done('unknown', [])
with run(50,state=1) as (_,_,_,done): done('conflict', [])
with run(80,flags=['unreadable']) as (_,_,_,done): done('unreadable', [])
with run(80,flags=['deny']) as (_,_,_,done): done('denied',['on','off'])
for level in [15,14,0]:
    with run(16) as (d,_,_,done):
        active(d)
        publish(d/'battery', level)
        if level == 15: (d/'lease').rmdir()
        done('reserve',['on','off','sleep'])
with run(100) as (d,_,_,done):
    active(d)
    (d/'lease').rmdir()
    done('stopped',['on','off'])
with run(75) as (d,owner,_,done):
    active(d)
    owner.terminate()
    owner.wait()
    done('stopped',['on','off'])
with run(75) as (d,_,_,done):
    active(d)
    publish(d/'battery', 'missing')
    done('unknown',['on','off'])
with run(75) as (d,_,_,done):
    active(d)
    publish(d/'state', 0)
    done('changed',['on','off'])
with run(75,flags=['broken']) as (d,_,_,done):
    active(d)
    (d/'lease').rmdir()
    done('restoreFailed',['on','off','off','off'])
with run(75,flags=['refuse']) as (d,_,_,done):
    active(d)
    publish(d/'battery', 15)
    done('sleepFailed',['on','off','sleep'])
with run(75) as (d,_,proc,done):
    active(d)
    proc.terminate()
    done('',['on','off'])
