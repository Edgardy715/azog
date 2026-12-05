#!/usr/bin/env python3
"""Linux lifecycle regressions; build the Rust release helper before running."""
import json
import os
from pathlib import Path
import select
import signal
import subprocess
import sys
import tempfile
import time

SERVICES = Path(__file__).resolve().parents[1] / 'services'
BACKENDS = {'python': [sys.executable, str(SERVICES / 'perf_sampler.py')],
            'rust': [str(SERVICES / 'perf-sampler/target/release/azog-perf-sampler')]}
failures = []


def check(name, ok):
    print(('PASS ' if ok else 'FAIL ') + name, flush=True)
    if not ok:
        failures.append(name)


def wait_for(fn, timeout=4):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if fn():
            return True
        time.sleep(.02)
    return False


def alive(pid):
    try:
        return Path(f'/proc/{pid}/stat').read_text().rsplit(') ', 1)[1][0] != 'Z'
    except FileNotFoundError:
        return False


def ask(p, req):
    p.stdin.write(json.dumps(req) + '\n')
    p.stdin.flush()
    assert select.select([p.stdout], [], [], 4)[0], 'sampler response timed out'
    return json.loads(p.stdout.readline())


def start(cmd, root):
    proc, sysd = root / 'proc', root / 'sys'
    proc.mkdir(exist_ok=True)
    (proc / 'stat').write_text('cpu 1 0 0 1 0 0 0 0\nbtime 1\n')
    (proc / 'meminfo').write_text('MemTotal: 100 kB\nMemAvailable: 50 kB\n')
    dev = sysd / 'class/drm/card0/device'
    (dev / 'power').mkdir(parents=True, exist_ok=True)
    (dev / 'vendor').write_text('0x10de\n')
    (dev / 'power/runtime_status').write_text('active\n')
    bindir = root / 'bin'
    bindir.mkdir(exist_ok=True)
    smi = bindir / 'nvidia-smi'
    smi.write_text(f'#!{sys.executable}\nimport os,time\nopen({str(root / "probe.pid")!r},"w").write(str(os.getpid()))\ntime.sleep(60)\n')
    smi.chmod(0o755)
    env = dict(os.environ, ISLA_PERF_PROC=str(proc), ISLA_PERF_SYS=str(sysd),
               PATH=str(bindir) + os.pathsep + os.environ['PATH'])
    return subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, env=env)


for backend, cmd in BACKENDS.items():
    for mode in ('eof', 'term', 'kill', 'parent', 'timeout'):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            launch = cmd
            if mode == 'parent':
                launch = [sys.executable, '-c', 'import subprocess,sys; subprocess.Popen(sys.argv[1:]).wait()', *cmd]
            p = start(launch, root)
            pid = None
            try:
                response = ask(p, {'op': 'sample', 'gpu': True, 'procs': False})
                assert response['gpus'][0]['note'] == 'pending', response
                assert wait_for(lambda: (root / 'probe.pid').exists())
                pid = int((root / 'probe.pid').read_text())
                if mode == 'eof':
                    p.stdin.close()
                    check(f'{backend}: EOF exits cleanly', p.wait(timeout=4) == 0)
                elif mode == 'term':
                    p.terminate()
                    p.wait(timeout=4)
                elif mode in ('kill', 'parent'):
                    p.kill()
                    p.wait(timeout=4)
                check(f'{backend}: {mode} leaves no NVIDIA probe', wait_for(lambda: not alive(pid), 3))
                if mode == 'timeout':
                    response = ask(p, {'op': 'sample', 'gpu': False, 'procs': False})
                    check(f'{backend}: timeout reports GPU error', response['gpus'][0]['note'] == 'error')
            finally:
                if p.poll() is None:
                    p.stdin.close()
                    p.wait(timeout=4)
                if pid and alive(pid):
                    os.kill(pid, signal.SIGKILL)

    # A FIFO pins validation in flight: the target must already have a pidfd.
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        target = subprocess.Popen(['sleep', '60'])
        p = start(cmd, root)
        stat = Path(f'/proc/{target.pid}/stat').read_text()
        starttime = stat.rsplit(') ', 1)[1].split()[19]
        target_dir = root / f'proc/{target.pid}'
        target_dir.mkdir()
        fifo = target_dir / 'stat'
        os.mkfifo(fifo)
        try:
            p.stdin.write(json.dumps({'op': 'signal', 'key': f'{target.pid}:{starttime}', 'sig': 'TERM'}) + '\n')
            p.stdin.flush()
            # A nonblocking writer opens only once the sampler is waiting for stat.
            writer = [None]
            def validation_waiting():
                try:
                    writer[0] = os.open(fifo, os.O_WRONLY | os.O_NONBLOCK)
                    return True
                except OSError:
                    return False
            assert wait_for(validation_waiting)
            fdinfo = Path(f'/proc/{p.pid}/fdinfo')
            pinned = any(f'Pid:\t{target.pid}\n' in f.read_text() for f in fdinfo.iterdir())
            check(f'{backend}: pidfd pins target before identity read', pinned)
            target.kill()
            target.wait()
            os.write(writer[0], stat.encode())
            os.close(writer[0])
            assert select.select([p.stdout], [], [], 4)[0]
            response = json.loads(p.stdout.readline())
            check(f'{backend}: target exiting during validation returns gone', response.get('error') == 'gone')
        finally:
            if target.poll() is None:
                target.kill()
                target.wait()
            p.stdin.close()
            p.wait(timeout=4)

sys.exit(bool(failures))
