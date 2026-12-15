r"""Drives devspace-gui.exe like a user: double-click start, tool calls from a
client, Restart, Stop, Start, close. Tunnel off, own port, own temp folder;
never touches the user's DevSpace.

    python tests\gui\gui_test.py <devspace-gui.exe> <work folder> [port]

Leaves a picture of the window with real activity lines in
<work>\gui-real.bmp (taken just before it closes itself).
"""
import ctypes
import json
import os
import subprocess
import sys
import time
import urllib.request

EXE, WORK = sys.argv[1], sys.argv[2]
PORT = int(sys.argv[3]) if len(sys.argv) > 3 else 17794
SECRET = "guitestsecret0000000000000000abc"
ACCEPT = "application/json, text/event-stream"
BASE = f"http://127.0.0.1:{PORT}"
RESULTS = []

user32 = ctypes.windll.user32
WM_COMMAND, WM_CLOSE = 0x0111, 0x0010
ID_START, ID_STOP, ID_RESTART = 100, 101, 102


def check(name, cond, detail=""):
    RESULTS.append((name, bool(cond)))
    print(f"{'PASS' if cond else 'FAIL'}  {name}  {detail}", flush=True)


def wait_for(fn, timeout=15.0, step=0.2):
    end = time.time() + timeout
    while time.time() < end:
        try:
            if fn():
                return True
        except Exception:
            pass
        time.sleep(step)
    return False


def up():
    try:
        urllib.request.urlopen(BASE + "/healthz", timeout=2).read()
        return True
    except Exception:
        return False


def call(name, args):
    if name != "open_default_workspace":
        args = dict(args, workspaceId="default")
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/call",
                       "params": {"name": name, "arguments": args}}).encode()
    req = urllib.request.Request(BASE + "/mcp", data=body,
                                 headers={"Content-Type": "application/json", "Accept": ACCEPT})
    with urllib.request.urlopen(req, timeout=60) as r:
        res = json.loads(r.read())["result"]
    return res["content"][0]["text"], bool(res.get("isError"))


def window_of(pid):
    found = []
    proto = ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)

    def cb(h, _):
        p = ctypes.c_ulong()
        user32.GetWindowThreadProcessId(ctypes.c_void_p(h), ctypes.byref(p))
        buf = ctypes.create_unicode_buffer(64)
        user32.GetClassNameW(ctypes.c_void_p(h), buf, 64)
        if p.value == pid and buf.value == "DevSpaceWindow":
            found.append(h)
        return True
    user32.EnumWindows(proto(cb), 0)
    return found[0] if found else None


def log_text():
    try:
        return open(os.path.join(WORK, ".devspace-state", "logs", "devspace.log"), encoding="utf-8").read()
    except OSError:
        return ""


def main():
    os.makedirs(WORK, exist_ok=True)
    ws = os.path.join(WORK, "ws")
    os.makedirs(ws, exist_ok=True)
    cfg = os.path.join(WORK, "devspace.toml")
    with open(cfg, "w", encoding="utf-8") as f:
        f.write(f"""[server]
host = '127.0.0.1'
port = {PORT}
secret_path = '{SECRET}'
lang = 'pl'
[workspaces]
roots = ['{ws}']
[access]
mode = 'roots'
[tunnel]
provider = 'off'
""")
    shot = os.path.join(WORK, "gui-real.bmp")
    if os.path.exists(shot):
        os.remove(shot)
    proc = subprocess.Popen([EXE, "--config", cfg, "--theme=light", f"--shot={shot}", "--shot-after=14000"])
    try:
        check("G1 starts serving on launch", wait_for(up, 15))
        hwnd = None
        wait_for(lambda: window_of(proc.pid) is not None, 5)
        hwnd = window_of(proc.pid)
        check("G2 window exists", hwnd is not None)

        call("open_default_workspace", {})
        _, err = call("write", {"path": "notatki-zażółć.md", "content": "TAJNA-TREŚĆ-PLIKU\n"})
        check("G3 write works", not err)
        call("read", {"path": "notatki-zażółć.md"})
        _, err = call("bash", {"command": "exit 3"})
        call("read", {"path": "brak.txt"})
        text = log_text()
        check("G4 activity lines in the log", "[activity] write" in text and "[activity] bash  exit 3  kod 3" in text, "")
        check("G5 no file contents, no secret", "TAJNA-TREŚĆ" not in text and SECRET not in text)

        user32.PostMessageW(ctypes.c_void_p(hwnd), WM_COMMAND, ID_RESTART, 0)
        check("G6 Restart: stopped then serving again",
              wait_for(lambda: log_text().count("zatrzymany") >= 1 and log_text().count("gotowy") >= 2, 15) and wait_for(up, 10))
        user32.PostMessageW(ctypes.c_void_p(hwnd), WM_COMMAND, ID_STOP, 0)
        check("G7 Stop frees the port", wait_for(lambda: not up(), 10))
        user32.PostMessageW(ctypes.c_void_p(hwnd), WM_COMMAND, ID_START, 0)
        check("G8 Start serves again", wait_for(up, 15))
        call("ls", {"path": "."})
        # The window takes its picture and closes itself (like the X button).
        try:
            proc.wait(30)
        except subprocess.TimeoutExpired:
            pass
        check("G9 closing stops the server and exits", proc.poll() == 0 and not up(), f"exit={proc.poll()}")
        check("G10 picture saved", os.path.exists(shot))
    finally:
        if proc.poll() is None:
            proc.kill()
    failed = [n for n, ok in RESULTS if not ok]
    print(f"\n{len(RESULTS) - len(failed)} passed, {len(failed)} failed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
