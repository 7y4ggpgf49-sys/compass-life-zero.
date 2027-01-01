"""Bound simulator recorder startup and finalization separately from captured duration."""
import os
from pathlib import Path
import selectors
import signal
import subprocess
import sys
import time


def record(command, output, duration=6, startup=75, finalize=75):
    if output.exists():
        raise FileExistsError(output)
    with subprocess.Popen(command,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                          start_new_session=True) as recorder:
        try:
            started=time.monotonic()
            deadline=started+startup
            with selectors.DefaultSelector() as events:
                events.register(recorder.stdout,selectors.EVENT_READ)
                tail=b''
                while b'recording started' not in tail:
                    remaining=deadline-time.monotonic()
                    if remaining<=0 or not events.select(remaining):
                        raise TimeoutError('Recorder never reported readiness')
                    chunk=os.read(recorder.stdout.fileno(),4096)
                    if not chunk:
                        raise RuntimeError('Recorder stopped before readiness')
                    tail=tail[-64:]+chunk.lower()
            print(f'Recorder ready after {time.monotonic()-started:.2f} seconds',flush=True)
            try:
                recorder.wait(timeout=duration)
            except subprocess.TimeoutExpired:
                recorder.send_signal(signal.SIGINT)
            else:
                raise RuntimeError('Recorder exited before the requested interval')
            recorder.communicate(timeout=finalize)
            if recorder.returncode not in (0,-signal.SIGINT,130) or not output.is_file() or not output.stat().st_size:
                raise RuntimeError('No finalized simulator recording')
        finally:
            if recorder.poll() is None:
                try:
                    os.killpg(recorder.pid,signal.SIGKILL)
                except ProcessLookupError:
                    pass
                recorder.wait()


if __name__=='__main__':
    target=Path(sys.argv[2])
    record(['xcrun','simctl','io',sys.argv[1],'recordVideo','--codec=h264',str(target)],target)
