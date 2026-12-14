"""Windows CI: execute the frozen backend and exercise the offline protocol."""
import os
import subprocess
import tempfile
import time
from pathlib import Path
import server

def wait_for(path, process):
    deadline = time.monotonic() + 60
    while time.monotonic() < deadline:
        if process.poll() is not None:
            raise RuntimeError("Packaged backend exited early")
        if path.is_file():
            return
        time.sleep(0.2)
    raise TimeoutError(str(path))

with tempfile.TemporaryDirectory() as temp:
    folder = Path(temp)
    env = dict(os.environ, POB_AI_OFFLINE="1")
    exe = Path("dist/PoB AI Edition/PoB AI Edition.exe").resolve()
    process = subprocess.Popen([str(exe), "--backend", str(folder)], env=env)
    try:
        wait_for(folder / "ready", process)
        raw = "\n".join(["1-2-3", "Editor", server.enc("/level 90"),
                         server.enc("Level 1"), server.enc("")]) + "\n"
        server.atomic(folder / "request", raw)
        wait_for(folder / "response", process)
        lines = (folder / "response").read_text(encoding="utf-8").splitlines()
        assert lines[:2] == ["1-2-3", "ok"], lines
        assert lines[3].split("\t") == ["level", server.enc("90")], lines
        print("Packaged backend offline request passed")
    finally:
        process.terminate()
        process.wait(timeout=20)
