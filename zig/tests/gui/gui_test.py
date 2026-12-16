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
    settings_test()
    failed = [n for n, ok in RESULTS if not ok]
    print(f"\n{len(RESULTS) - len(failed)} passed, {len(failed)} failed")
    return 1 if failed else 0


# ---------------------------------------------------------------- settings view

S_HOST, S_PORT, S_LANG, S_DOMAIN, S_SAVE, S_RESTART = 200, 201, 212, 219, 230, 232
TAB_SETTINGS, TAB_OVERVIEW = 113, 112
S_ORD_CHECK0, S_ORD_UP0, S_ORD_DEFAULT = 236, 240, 248
WM_SETTEXT, WM_GETTEXT, BM_CLICK = 0x000C, 0x000D, 0x00F5
CB_SETCURSEL, CB_FINDSTRINGEXACT, CBN_SELCHANGE = 0x014E, 0x0158, 1


def descendants(root):
    found = {}
    proto = ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)

    def cb(h, _):
        found.setdefault(user32.GetDlgCtrlID(ctypes.c_void_p(h)), h)
        return True
    user32.EnumChildWindows(ctypes.c_void_p(root), proto(cb), 0)
    return found


def get_text(h):
    buf = ctypes.create_unicode_buffer(512)
    user32.SendMessageW(ctypes.c_void_p(h), WM_GETTEXT, 512, buf)
    return buf.value


def set_text(h, text):
    user32.SendMessageW(ctypes.c_void_p(h), WM_SETTEXT, 0, ctypes.c_wchar_p(text))


def click(h):
    user32.SendMessageW(ctypes.c_void_p(h), BM_CLICK, 0, 0)


def pick_language(ctl, name):
    i = user32.SendMessageW(ctypes.c_void_p(ctl), CB_FINDSTRINGEXACT, -1, ctypes.c_wchar_p(name))
    user32.SendMessageW(ctypes.c_void_p(ctl), CB_SETCURSEL, i, 0)
    parent = user32.GetParent(ctypes.c_void_p(ctl))
    user32.SendMessageW(ctypes.c_void_p(parent), WM_COMMAND, (CBN_SELCHANGE << 16) | S_LANG, ctypes.c_void_p(ctl))


def settings_test():
    import socket
    work = os.path.join(WORK, "settings")
    ws = os.path.join(work, "ws")
    os.makedirs(ws, exist_ok=True)
    cfg = os.path.join(work, "devspace.toml")
    p1, busy, p2 = PORT + 1, PORT + 2, PORT + 3
    with open(cfg, "w", encoding="utf-8") as f:
        f.write(f"""# komentarz użytkownika
[server]
host = '127.0.0.1'
port = {p1} # mój port
secret_path = '{SECRET}'
lang = 'pl'
future_key = 'zostaje'
[workspaces]
roots = ['{ws}']
[tunnel]
provider = 'off'
""")
    shot = os.path.join(WORK, "settings-real.bmp")
    if os.path.exists(shot):
        os.remove(shot)

    def up_on(port):
        try:
            urllib.request.urlopen(f"http://127.0.0.1:{port}/healthz", timeout=2).read()
            return True
        except Exception:
            return False

    def file_text():
        return open(cfg, encoding="utf-8").read()

    blocker = socket.socket()
    blocker.bind(("127.0.0.1", busy))
    blocker.listen(1)
    proc = subprocess.Popen([EXE, "--config", cfg, "--theme=dark", f"--shot={shot}", "--shot-after=16000"])
    try:
        wait_for(lambda: up_on(p1), 15)
        wait_for(lambda: window_of(proc.pid) is not None, 5)
        hwnd = window_of(proc.pid)
        user32.SendMessageW(ctypes.c_void_p(hwnd), WM_COMMAND, TAB_SETTINGS, 0)
        c = descendants(hwnd)
        before = file_text()
        set_text(c[S_PORT], "0")
        click(c[S_SAVE])
        check("G11 invalid port is refused, file unchanged", file_text() == before)
        set_text(c[S_PORT], str(busy))
        click(c[S_SAVE])
        check("G12 port in use is refused, file unchanged", file_text() == before)
        set_text(c[S_PORT], str(p2))
        click(c[S_SAVE])
        text = file_text()
        check("G13 save writes the port, keeps comments and unknown keys",
              f"port = {p2} # mój port" in text and "# komentarz użytkownika" in text and "future_key = 'zostaje'" in text, text.replace("\n", " | ")[:200])
        check("G14 restart is offered", wait_for(lambda: user32.IsWindowVisible(ctypes.c_void_p(c[S_RESTART])) != 0, 3))
        click(c[S_RESTART])
        check("G15 restart serves on the new port", wait_for(lambda: up_on(p2), 15) and not up_on(p1))
        with open(cfg, "a", encoding="utf-8") as f:
            f.write("[tunnel.ngrok]\ndomain = 'reczna-edycja.ngrok-free.app'\n")
        check("G16 a hand edit of the file shows up", wait_for(lambda: get_text(c[S_DOMAIN]) == "reczna-edycja.ngrok-free.app", 6))
        # Tunnel order: tick the quick tunnel (slot 3), move it to the top.
        click(c[S_ORD_CHECK0 + 2])
        click(c[S_ORD_UP0 + 2])
        click(c[S_ORD_UP0 + 1])
        click(c[S_SAVE])
        text = file_text()
        check("G19 tunnel order: ticked and moved provider saved as tunnel.order", "order = ['cloudflare-quick']" in text, text.replace("\n", " | ")[-160:])
        click(c[S_ORD_DEFAULT])
        click(c[S_SAVE])
        check("G20 'Przywróć domyślną' removes tunnel.order", "order =" not in file_text())
        pick_language(c[S_LANG], "English")
        check("G17 language switches at once", wait_for(lambda: get_text(c[TAB_OVERVIEW]) == "Overview", 3), get_text(c[TAB_OVERVIEW]))
        pick_language(c[S_LANG], "Polski")
        set_text(c[S_PORT], "70000")
        click(c[S_SAVE])
        try:
            proc.wait(40)
        except subprocess.TimeoutExpired:
            pass
        check("G18 settings picture saved, window closed", os.path.exists(shot) and proc.poll() == 0 and not up_on(p2))
    finally:
        blocker.close()
        if proc.poll() is None:
            proc.kill()


if __name__ == "__main__":
    sys.exit(main())
