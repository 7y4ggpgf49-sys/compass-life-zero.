from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from record_simulator import record


class RecordingTests(unittest.TestCase):
    def run_fixture(self,body,**options):
        with tempfile.TemporaryDirectory() as directory:
            path=Path(directory)/'test.mp4'
            record([sys.executable,'-u','-c',body,str(path)],path,**options)
            return path.read_text()

    def test_slow_launch_split_signal_and_delayed_close(self):
        raw=self.run_fixture("""
import signal,sys,time
def finish(*args):
    elapsed=time.monotonic()-ready
    time.sleep(.1)
    with open(sys.argv[1],"w") as out:
        out.write(str(elapsed))
    sys.exit(0)
signal.signal(signal.SIGINT,finish)
time.sleep(.25)
print("Recording ",end="",file=sys.stderr)
time.sleep(.05)
ready=time.monotonic()
print("started")
time.sleep(5)
""",duration=.12,startup=3,finalize=3)
        self.assertGreaterEqual(float(raw),.11)

    def test_timeout_before_and_after_start(self):
        with self.assertRaises(TimeoutError):
            self.run_fixture('import time;time.sleep(5)',startup=.2)
        with self.assertRaises(subprocess.TimeoutExpired):
            self.run_fixture("import signal,time;signal.signal(signal.SIGINT,signal.SIG_IGN);print('Recording started');time.sleep(5)",
                             startup=2,duration=.1,finalize=.2)

    def test_early_exit_is_not_evidence(self):
        with self.assertRaises(RuntimeError):
            self.run_fixture('print("Recording started")',duration=1)
