"""Packaged Windows launcher and side-by-side GitHub release updater."""
# cspell:words Ollama PyInstaller
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath

import server

REPO = "Vaezen/TestHelper"
ASSET = "PoB-AI-Edition-Windows.zip"
EXE = "PoB AI Edition.exe"
RUNTIME = Path("runtime/Path{space}of{space}Building.exe")
API = "https://api.github.com/repos/" + REPO + "/releases/latest"
LIMIT = 1_500_000_000

def version_tuple(value):
    match = re.fullmatch(r"(?:ai-v)?(\d+)\.(\d+)\.(\d+)", value.strip())
    if not match:
        raise ValueError("Invalid AI release version")
    return tuple(map(int, match.groups()))

def version_at(root):
    return (root / "AI-VERSION.txt").read_text(encoding="utf-8").strip()

def request(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={
        "User-Agent": "PoB-AI-Edition", "Accept": "application/vnd.github+json"}), timeout=45)

def latest():
    with request(API) as response:
        data = json.load(response)
    version = data["tag_name"]
    version_tuple(version)
    if data.get("draft") or data.get("prerelease") or not version.startswith("ai-v"):
        raise ValueError("No stable AI release found")
    assets = {a["name"]: a for a in data["assets"]}
    def url(name):
        value = assets[name]["browser_download_url"]
        if not value.startswith("https://github.com/" + REPO + "/releases/download/" + version + "/"):
            raise ValueError("Unexpected release asset address")
        return value
    return version, url(ASSET), url(ASSET + ".sha256")

def extract_verified(archive, dest):
    with zipfile.ZipFile(archive) as bundle:
        if sum(i.file_size for i in bundle.infolist()) > LIMIT:
            raise ValueError("Expanded update too large")
        for entry in bundle.infolist():
            path = PurePosixPath(entry.filename)
            if (path.is_absolute() or ".." in path.parts or "\\" in entry.filename or
                ":" in entry.filename or (entry.external_attr >> 16) & 0o170000 == 0o120000):
                raise ValueError("Unsafe archive entry")
        bundle.extractall(dest)

def install_update(release, versions):
    version, asset, checksum = release
    target = versions / version
    if (target / EXE).is_file() and version_tuple(version_at(target)) == version_tuple(version):
        return target
    with request(checksum) as response:
        expected = response.read(1024).decode("ascii").split()[0].lower()
    if not re.fullmatch(r"[0-9a-f]{64}", expected):
        raise ValueError("Invalid release checksum")
    versions.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=versions) as temp:
        work = Path(temp)
        archive = work / ASSET
        digest = hashlib.sha256()
        size = 0
        with request(asset) as response, archive.open("wb") as output:
            while chunk := response.read(1024 * 1024):
                size += len(chunk)
                if size > LIMIT:
                    raise ValueError("Update too large")
                digest.update(chunk)
                output.write(chunk)
        if digest.hexdigest() != expected:
            raise ValueError("Release checksum mismatch")
        extracted = work / "extract"
        extracted.mkdir()
        extract_verified(archive, extracted)
        if not all((extracted / name).is_file() for name in (
                EXE, RUNTIME, "src/Launch.lua", "AI-VERSION.txt")):
            raise ValueError("Incomplete AI release")
        if version_tuple(version_at(extracted)) != version_tuple(version):
            raise ValueError("Release version mismatch")
        if target.exists():
            raise ValueError("Update folder already exists; remove the incomplete version manually")
        extracted.rename(target)
    return target

def main():
    import tkinter as tk
    from tkinter import messagebox, ttk
    import queue

    root = Path(sys.executable).resolve().parent
    base = Path(os.environ["LOCALAPPDATA"]) / "PoB AI Edition"
    data = base / "UserData"
    versions = base / "Versions"
    data.mkdir(parents=True, exist_ok=True)
    (data / "Builds").mkdir(exist_ok=True)
    pointer = base / "current.txt"
    current = version_at(root)
    if pointer.is_file():
        selected = pointer.read_text(encoding="utf-8").strip()
        try:
            other = versions / selected
            if (re.fullmatch(r"ai-v\d+\.\d+\.\d+", selected) and
                version_tuple(selected) > version_tuple(current) and
                (other / EXE).is_file() and version_tuple(version_at(other)) == version_tuple(selected)):
                subprocess.Popen([str(other / EXE)], cwd=other)
                return
        except (OSError, ValueError):
            pass

    # Copy old builds from a source-based install only if they are alongside this launcher.
    old = root / "src" / "Builds"
    if old.is_dir():
        for file in old.rglob("*.xml"):
            destination = data / "Builds" / file.relative_to(old)
            if not destination.exists():
                destination.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(file, destination)

    gui = tk.Tk()
    gui.title("Path of Building AI Edition")
    gui.geometry("490x300")
    gui.resizable(False, False)
    frame = ttk.Frame(gui, padding=22)
    frame.pack(fill="both", expand=True)
    ttk.Label(frame, text="Path of Building AI Edition", font=("Segoe UI", 17, "bold")).pack(anchor="w")
    ttk.Label(frame, text="Version " + current + " | Choose your AI provider").pack(anchor="w", pady=(4,14))
    settings = data / "AI-settings.json"
    try:
        saved = json.loads(settings.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        saved = {}
    choices = ["Offline test", "OpenAI API", "Local Ollama"]
    provider = tk.StringVar(value=saved.get("provider") if saved.get("provider") in choices else choices[0])
    model = tk.StringVar(value=saved.get("model", "gpt-4.1-mini"))
    secret = tk.StringVar()
    ttk.Combobox(frame, textvariable=provider, values=choices, state="readonly").pack(fill="x")
    ttk.Label(frame, text="Model name (if using AI)").pack(anchor="w", pady=(9,0))
    ttk.Entry(frame, textvariable=model).pack(fill="x")
    ttk.Label(frame, text="OpenAI API key (not saved; optional for offline/local)").pack(anchor="w", pady=(8,0))
    ttk.Entry(frame, textvariable=secret, show="*").pack(fill="x")
    state = {"backend": None, "pob": None, "bridge": None, "update": None, "working": False}
    events = queue.Queue()

    def cleanup():
        backend = state["backend"]
        if backend and backend.poll() is None:
            backend.terminate()
            try:
                backend.wait(timeout=5)
            except subprocess.TimeoutExpired:
                backend.kill()
                backend.wait()
        if state["bridge"]:
            shutil.rmtree(state["bridge"], ignore_errors=True)

    def close():
        if state["pob"] and state["pob"].poll() is None:
            messagebox.showinfo("PoB is running", "Save your build and close Path of Building first.", parent=gui)
            return
        cleanup()
        gui.destroy()

    def start():
        if state["pob"]:
            return
        env = os.environ.copy()
        env.pop("OPENAI_API_KEY", None)
        env.pop("POB_AI_API_KEY", None)
        choice = provider.get()
        if choice != "Offline test" and not model.get().strip():
            messagebox.showerror("Missing model", "Enter the model name.", parent=gui)
            return
        if choice == "OpenAI API":
            key = secret.get().strip() or os.environ.get("OPENAI_API_KEY") or os.environ.get("POB_AI_API_KEY")
            if not key:
                messagebox.showerror("Missing API key", "Enter your OpenAI API key.", parent=gui)
                return
            env["POB_AI_API_KEY"] = key
        env["POB_AI_URL"] = "http://127.0.0.1:11434/v1/chat/completions" if choice == "Local Ollama" else "https://api.openai.com/v1/chat/completions"
        env["POB_AI_MODEL"] = model.get().strip()
        env["POB_AI_OFFLINE"] = "1" if choice == "Offline test" else "0"
        try:
            if not (root / RUNTIME).is_file():
                raise ValueError("Extract the complete Windows release before launching.")
            server.atomic(settings, json.dumps({"provider": choice, "model": model.get()}))
            bridge = Path(tempfile.mkdtemp(prefix="pob-ai-"))
            state["bridge"] = bridge
            env["POB_AI_BRIDGE"] = str(bridge)
            env["POB_AI_USER_PATH"] = data.as_posix() + "/"
            env["POB_AI_VERSION"] = current
            with (data / "backend.log").open("w", encoding="utf-8") as log:
                state["backend"] = subprocess.Popen([sys.executable, "--backend", str(bridge)],
                    env=env, cwd=root, stdout=log, stderr=log, creationflags=subprocess.CREATE_NO_WINDOW)
            env.pop("POB_AI_API_KEY", None)
            secret.set("")
            state["pob"] = subprocess.Popen([str(root / RUNTIME)], cwd=root, env=env)
            gui.withdraw()
        except Exception as error:
            cleanup()
            state.update(backend=None, pob=None, bridge=None)
            messagebox.showerror("Launch failed", str(error), parent=gui)

    def check():
        if state["working"] or state["update"]:
            return
        state["working"] = True
        def worker():
            try:
                events.put(("checked", latest()))
            except Exception as error:
                events.put(("error", str(error)))
        threading.Thread(target=worker, daemon=True).start()

    def download(release):
        state["working"] = True
        def worker():
            try:
                events.put(("installed", install_update(release, versions)))
            except Exception as error:
                events.put(("error", str(error)))
        threading.Thread(target=worker, daemon=True).start()

    def tick():
        bridge = state["bridge"]
        if bridge and (bridge / "update-request").exists():
            (bridge / "update-request").unlink(missing_ok=True)
            check()
        while not events.empty():
            kind, payload = events.get_nowait()
            state["working"] = False
            if kind == "error":
                messagebox.showerror("AI update", payload, parent=gui)
            elif kind == "checked":
                if version_tuple(payload[0]) <= version_tuple(current):
                    messagebox.showinfo("AI update", "You already have the latest AI Edition.", parent=gui)
                elif messagebox.askyesno("AI update available", "Install " + payload[0] + "? Your saved builds and settings stay in UserData.", parent=gui):
                    download(payload)
            elif kind == "installed":
                state["update"] = payload
                if state["pob"] and state["pob"].poll() is None:
                    messagebox.showinfo("Update ready", "Save any open build and close PoB normally. The updated version will open automatically.", parent=gui)
        if state["pob"] and state["pob"].poll() is not None and not state["working"]:
            cleanup()
            if state["update"]:
                target = state["update"]
                server.atomic(pointer, target.name)
                subprocess.Popen([str(target / EXE)], cwd=target)
            gui.destroy()
            return
        if state["update"] and not state["pob"]:
            target = state["update"]
            server.atomic(pointer, target.name)
            subprocess.Popen([str(target / EXE)], cwd=target)
            gui.destroy()
            return
        gui.after(350, tick)

    buttons = ttk.Frame(frame)
    buttons.pack(fill="x", pady=(14,0))
    ttk.Button(buttons, text="Launch PoB", command=start).pack(side="left")
    ttk.Button(buttons, text="Update AI", command=check).pack(side="right")
    gui.protocol("WM_DELETE_WINDOW", close)
    gui.after(350, tick)
    gui.mainloop()

if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--backend":
        if sys.stdout is None or sys.stderr is None:
            log = open(Path(sys.argv[2]) / "backend.log", "a", encoding="utf-8")
            sys.stdout = sys.stderr = log
        server.serve(Path(sys.argv[2]))
    else:
        try:
            main()
        except Exception as error:
            import tkinter as tk
            from tkinter import messagebox
            window = tk.Tk()
            window.withdraw()
            messagebox.showerror("PoB AI Edition", str(error))
            window.destroy()
