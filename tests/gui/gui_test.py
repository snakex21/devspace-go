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
import shutil
import subprocess
import sys
import time
import urllib.request
from ctypes import wintypes

EXE, WORK = sys.argv[1], sys.argv[2]
PORT = int(sys.argv[3]) if len(sys.argv) > 3 else 17794
SECRET = "guitestsecret0000000000000000abc"
ACCEPT = "application/json, text/event-stream"
BASE = f"http://127.0.0.1:{PORT}"
RESULTS = []

user32 = ctypes.windll.user32
WM_COMMAND, WM_CLOSE = 0x0111, 0x0010
ID_START, ID_STOP, ID_RESTART = 100, 101, 102
ID_JOB_STOP0 = 114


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
    if name not in ("open_default_workspace", "bash_jobs"):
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
    proc = subprocess.Popen([EXE, "--config", cfg, "--theme=light", f"--shot={shot}", "--shot-after=22000"])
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

        # Background job: shown with Stop; Stop ends it.
        call("bash", {"command": "Start-Sleep -Seconds 120", "background": True})
        stop_btn = descendants(hwnd).get(ID_JOB_STOP0)
        shown = stop_btn and wait_for(lambda: user32.IsWindowVisible(ctypes.c_void_p(stop_btn)) != 0, 5)
        user32.PostMessageW(ctypes.c_void_p(hwnd), WM_COMMAND, ID_JOB_STOP0, 0)
        gone = stop_btn and wait_for(lambda: user32.IsWindowVisible(ctypes.c_void_p(stop_btn)) == 0, 5)
        listing, _ = call("bash_jobs", {"action": "list"})
        check("G21 background job: listed with Stop; Stop ends it", shown and gone and "Start-Sleep" in listing and "running" not in listing.replace("not running", ""), listing.replace("\n", " | ")[:160])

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
    if os.environ.get("GUI_TEST_OTHER", "1") == "1":
        other_test()
    if os.environ.get("GUI_TEST_STARTUP", "1") == "1":
        startup_tray_test()
    if os.environ.get("GUI_TEST_RESET", "1") == "1":
        reset_test()
        secret_off_test()
        tool_status_test()
    if os.environ.get("GUI_TEST_X2") == "1":
        x2_test()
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


def gui_windows():
    """{pid: hwnd} of every DevSpace window."""
    found = {}
    proto = ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)

    def cb(h, _):
        buf = ctypes.create_unicode_buffer(64)
        user32.GetClassNameW(ctypes.c_void_p(h), buf, 64)
        if buf.value == "DevSpaceWindow":
            p = ctypes.c_ulong()
            user32.GetWindowThreadProcessId(ctypes.c_void_p(h), ctypes.byref(p))
            found[p.value] = h
        return True
    user32.EnumWindows(proto(cb), 0)
    return found


S_START_SERVER, S_WITH_WINDOWS, S_STARTUP_RUN, S_TRAY, S_SHORTCUT_FIX = 249, 250, 251, 252, 253
TRAY_SHOW, TRAY_EXIT = 140, 143


S_RESET_ALL, S_RESET_NEW_SECRET, S_RESET_DO, S_RESET_CANCEL, S_RESET_SERVER, S_RESET_LOOK, S_RESET_START = 254, 255, 256, 257, 258, 259, 260


def reset_test():
    """Restore default settings: asks first, keeps a .bak copy, keeps the
    secret path unless asked for a new one; per-section links."""
    work = os.path.join(WORK, "reset")
    ws = os.path.join(work, "ws")
    os.makedirs(ws, exist_ok=True)
    for n in os.listdir(work):
        if ".bak-" in n:
            os.remove(os.path.join(work, n))
    cfg = os.path.join(work, "devspace.toml")
    secret = "resettestsecret00000000000000abc"
    original = (f"[server]\nport = {PORT + 12}\nlang = 'pl'\nstate_dir = 'state'\nsecret_path = '{secret}'\n[workspaces]\nroots = ['{ws}']\n"
                "[tunnel]\nprovider = 'off'\n[gui]\ntheme = 'dark'\nstart_server = false\n")
    with open(cfg, "w", encoding="utf-8") as f:
        f.write(original)
    p = subprocess.Popen([EXE, "--config", cfg, "--theme=dark", "--no-supervise", "--view=settings"])
    try:
        h = wait_for(lambda: window_of(p.pid), 15) and window_of(p.pid)
        time.sleep(0.8)
        c = descendants(h)
        vis = lambda i: user32.IsWindowVisible(ctypes.c_void_p(c[i])) != 0
        click(c[S_RESET_ALL])
        asked = wait_for(lambda: vis(S_RESET_DO) and vis(S_RESET_CANCEL) and vis(S_RESET_NEW_SECRET), 3)
        click(c[S_RESET_CANCEL])
        time.sleep(0.3)
        check("R1 restore asks first; Cancel changes nothing", asked and not vis(S_RESET_DO) and open(cfg, encoding="utf-8").read() == original)
        click(c[S_RESET_ALL])
        click(c[S_RESET_DO])
        baks = lambda: sorted(n for n in os.listdir(work) if n.startswith("devspace.toml.bak-"))
        ok = wait_for(lambda: len(baks()) == 1, 5)
        text = open(cfg, encoding="utf-8").read()
        check("R2 restore: backup with the old settings, defaults written, secret path kept",
              ok and open(os.path.join(work, baks()[0]), encoding="utf-8").read() == original
              and "port = 7676" in text and secret in text and "# DevSpace settings" in text, str(baks()))
        time.sleep(1.1)
        click(c[S_RESET_ALL])
        click(c[S_RESET_NEW_SECRET])
        click(c[S_RESET_DO])
        ok = wait_for(lambda: len(baks()) == 2, 5)
        check("R3 with a new secret address: the secret changes", ok and secret not in open(cfg, encoding="utf-8").read())
        # Per section: Appearance back to defaults, then Save.
        with open(cfg, "w", encoding="utf-8") as f:
            f.write(original)
        time.sleep(2.5)  # the settings view notices the outside change
        click(c[S_RESET_LOOK])
        click(c[S_SAVE])
        check("R4 per-section restore (appearance): theme back to system after Save",
              wait_for(lambda: "theme = 'system'" in open(cfg, encoding="utf-8").read() or 'theme = "system"' in open(cfg, encoding="utf-8").read(), 5)
              and f"port = {PORT + 12}" in open(cfg, encoding="utf-8").read())
        user32.PostMessageW(ctypes.c_void_p(h), WM_CLOSE, 0, 0)
        p.wait(20)
    finally:
        if p.poll() is None:
            p.kill()


S_SECRET_OFF = 228
S_NGROK_PATH = 220


def dialog_of(pid):
    found = []

    @ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)
    def cb(h, _):
        p = ctypes.c_ulong()
        user32.GetWindowThreadProcessId(ctypes.c_void_p(h), ctypes.byref(p))
        cls = ctypes.create_unicode_buffer(64)
        user32.GetClassNameW(ctypes.c_void_p(h), cls, 64)
        if p.value == pid and cls.value == "#32770" and user32.IsWindowVisible(ctypes.c_void_p(h)):
            found.append(h)
        return True
    user32.EnumWindows(cb, 0)
    return found[0] if found else None


def secret_off_test():
    """Turning the secret off with a tunnel set up asks first (No keeps it)."""
    work = os.path.join(WORK, "secretoff")
    os.makedirs(os.path.join(work, "ws"), exist_ok=True)
    cfg = os.path.join(work, "devspace.toml")
    with open(cfg, "w", encoding="utf-8") as f:
        f.write(f"[server]\nport = {PORT + 14}\nlang = 'pl'\nstate_dir = 'state'\nsecret_path = 'secretofftest0000000000000000abc'\n"
                f"[workspaces]\nroots = ['{work}\\\\ws']\n[tunnel]\nprovider = 'auto'\n[gui]\nstart_server = false\n")
    p = subprocess.Popen([EXE, "--config", cfg, "--theme=dark", "--no-supervise", "--view=settings", "--no-start"])
    try:
        h = wait_for(lambda: window_of(p.pid), 15) and window_of(p.pid)
        time.sleep(0.8)
        c = descendants(h)
        parent = user32.GetParent(ctypes.c_void_p(c[S_SECRET_OFF]))
        def press(answer):
            user32.PostMessageW(ctypes.c_void_p(parent), 0x111, S_SECRET_OFF, ctypes.c_void_p(c[S_SECRET_OFF]))
            d = wait_for(lambda: dialog_of(p.pid), 5) and dialog_of(p.pid)
            if d:
                user32.PostMessageW(ctypes.c_void_p(d), 0x111, answer, 0)
                wait_for(lambda: not dialog_of(p.pid), 5)
            return bool(d)
        asked = press(7)  # IDNO
        time.sleep(0.3)
        kept = user32.IsWindowEnabled(ctypes.c_void_p(c[S_SAVE])) == 0
        check("S1 secret off with a tunnel asks first; No keeps the secret", asked and kept)
        asked = press(6)  # IDYES
        time.sleep(0.3)
        click(c[S_SAVE])
        off = wait_for(lambda: "secret_path = ''" in open(cfg, encoding="utf-8").read(), 5)
        check("S2 Yes turns it off (saved)", asked and off)
        user32.PostMessageW(ctypes.c_void_p(h), WM_CLOSE, 0, 0)
        p.wait(20)
    finally:
        if p.poll() is None:
            p.kill()


def tool_status_test():
    """Settings: under the ngrok.exe field (and for cloudflared and ssh) a
    live line says where the program was found, with its version, or that
    it is missing and how to get it."""
    work = os.path.join(WORK, "toolstatus")
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(os.path.join(work, "tools"))
    os.makedirs(os.path.join(work, "ws"))
    exe = os.path.join(work, "devspace-gui.exe")
    shutil.copy(EXE, exe)
    shutil.copy(os.path.join(os.path.dirname(EXE), "fake-ngrok.exe"), os.path.join(work, "tools", "ngrok.exe"))
    cfg = os.path.join(work, "devspace.toml")
    with open(cfg, "w", encoding="utf-8") as f:
        f.write(f"[server]\nport = {PORT + 16}\nlang = 'en'\nstate_dir = 'state'\n[workspaces]\nroots = ['ws']\n"
                "[tunnel]\nprovider = 'auto'\n[gui]\nstart_server = false\n")
    dump = os.path.join(work, "dump.txt")
    # Only the Windows folder on PATH: no cloudflared, and ssh (System32\OpenSSH) out of reach.
    env = dict(os.environ, DEVSPACE_TEST_SETTINGS_DUMP=dump, PATH=os.environ.get("SystemRoot", r"C:\Windows"))
    p = subprocess.Popen([exe, "--config", cfg, "--theme=dark", "--no-supervise", "--view=settings", "--no-start"], env=env)

    def lines():
        try:
            return [l.split("\t", 1) for l in open(dump, encoding="utf-8").read().splitlines() if "\t" in l]
        except OSError:
            return []

    def has(kind, *parts):
        return any(k == kind and all(x in t for x in parts) for k, t in lines())

    try:
        h = wait_for(lambda: window_of(p.pid), 15) and window_of(p.pid)
        c = descendants(h)
        ok = wait_for(lambda: has("good", "Found: tools\\ngrok.exe", "(version 3.99.0-test)"), 10)
        check("TS1 empty ngrok.exe field: 'Found: tools\\ngrok.exe (version ...)' from the tunnel's lookup, in green", ok,
              " | ".join(t for k, t in lines() if "ngrok" in t)[:200])
        check("TS2 cloudflared and ssh not found: red line and how to get them",
              has("err", "cloudflared.exe: Not found in the tools folder or in PATH") and has("hint", "github.com/cloudflare/cloudflared/releases")
              and has("err", "ssh.exe (pinggy): Not found") and has("hint", "OpenSSH"),
              " | ".join(t for k, t in lines() if "found" in t.lower())[:240])
        set_text(c[S_NGROK_PATH], os.path.join(work, "nowhere", "ngrok.exe"))
        check("TS3 a path that does not exist: 'The file does not exist.' at once",
              wait_for(lambda: has("err", "The file does not exist."), 5))
        set_text(c[S_NGROK_PATH], os.path.join(work, "tools", "ngrok.exe"))
        check("TS4 an existing path typed in: found again, with the version",
              wait_for(lambda: has("good", "ngrok.exe", "(version 3.99.0-test)") and not has("err", "The file does not exist."), 10))
        # 3.1: --version is asked only once the path is settled (the field
        # was left, Browse or Save), and only for .exe files.
        os.makedirs(os.path.join(work, "other"))
        other = os.path.join(work, "other", "ngrok.exe")
        shutil.copy(os.path.join(os.path.dirname(EXE), "fake-ngrok.exe"), other)
        set_text(c[S_NGROK_PATH], other)
        typed_ok = wait_for(lambda: has("good", "other\\ngrok.exe"), 5)
        time.sleep(2)
        no_version = not has("good", "other\\ngrok.exe", "(version")
        check("TS6 a path being typed: found, but its program is not run yet (no version)", typed_ok and no_version,
              " | ".join(t for k, t in lines() if "ngrok" in t)[:200])
        ct0 = user32.GetParent(ctypes.c_void_p(c[S_NGROK_PATH]))
        cid = user32.GetDlgCtrlID(ctypes.c_void_p(c[S_NGROK_PATH]))
        user32.SendMessageW(ctypes.c_void_p(ct0), 0x111, ctypes.c_size_t((0x0200 << 16) | cid), ctypes.c_void_p(c[S_NGROK_PATH]))  # EN_KILLFOCUS
        check("TS7 leaving the field: the version is asked and shown",
              wait_for(lambda: has("good", "other\\ngrok.exe", "(version 3.99.0-test)"), 10))
        script = os.path.join(work, "other", "ngrok.cmd")
        shutil.copy(os.path.join(os.path.dirname(EXE), "fake-ngrok.exe"), script)
        set_text(c[S_NGROK_PATH], script)
        user32.SendMessageW(ctypes.c_void_p(ct0), 0x111, ctypes.c_size_t((0x0200 << 16) | cid), ctypes.c_void_p(c[S_NGROK_PATH]))
        time.sleep(2)
        check("TS8 a file that is not an .exe is never run (found, no version)",
              has("good", "ngrok.cmd") and not has("good", "ngrok.cmd", "(version"),
              " | ".join(t for k, t in lines() if "ngrok" in t)[:200])
        set_text(c[S_NGROK_PATH], "")
        wait_for(lambda: has("good", "Found: tools\\ngrok.exe"), 5)
        # Scroll the form so the tunnel programs are in view, then take the picture.
        ct = user32.GetParent(ctypes.c_void_p(c[S_NGROK_PATH]))
        for _ in range(80):
            r = wintypes.RECT()
            user32.GetWindowRect(ctypes.c_void_p(c[S_NGROK_PATH]), ctypes.byref(r))
            wr = wintypes.RECT()
            user32.GetWindowRect(ctypes.c_void_p(h), ctypes.byref(wr))
            if r.top < wr.top + (wr.bottom - wr.top) * 0.55:
                break
            user32.SendMessageW(ctypes.c_void_p(ct), 0x020A, ctypes.c_size_t((-120 & 0xFFFF) << 16), 0)
        time.sleep(0.5)
        shot(h, os.path.join(WORK, "tool-status.bmp"))
        check("TS5 the field stays empty with auto-detection (no placeholder)", get_text(c[S_NGROK_PATH]) == "")
        user32.PostMessageW(ctypes.c_void_p(h), WM_CLOSE, 0, 0)
        if wait_for(lambda: dialog_of(p.pid), 3):
            user32.PostMessageW(ctypes.c_void_p(dialog_of(p.pid)), 0x111, 7, 0)  # discard unsaved: No
        p.wait(20)
    finally:
        if p.poll() is None:
            p.kill()


def startup_tray_test():
    """Start with Windows (shortcut in a TEMP folder standing in for the
    Startup folder, never the real one) and the tray."""
    real = os.path.join(os.environ["APPDATA"], "Microsoft", "Windows", "Start Menu", "Programs", "Startup", "DevSpace.lnk")
    real_before = os.path.exists(real)
    work = os.path.join(WORK, "startup")
    fake = os.path.join(work, "fake-startup")
    ws = os.path.join(work, "ws")
    os.makedirs(ws, exist_ok=True)
    os.makedirs(fake, exist_ok=True)
    lnk = os.path.join(fake, "DevSpace.lnk")
    if os.path.exists(lnk):
        os.remove(lnk)
    port = PORT + 9
    cfg = os.path.join(work, "devspace.toml")
    with open(cfg, "w", encoding="utf-8") as f:
        f.write(f"[server]\nport = {port}\nlang = 'pl'\nstate_dir = 'state'\n[workspaces]\nroots = ['{ws}']\n[tunnel]\nprovider = 'off'\n[gui]\nstart_server = false\n")
    env = dict(os.environ, DEVSPACE_TEST_STARTUP_DIR=fake)
    base = f"http://127.0.0.1:{port}"

    def health():
        try:
            return json.loads(urllib.request.urlopen(base + "/healthz", timeout=2).read())
        except Exception:
            return None

    def lnk_text():
        try:
            raw = open(lnk, "rb").read()
            # UTF-16 strings in a .lnk can start at an odd offset: decode both ways.
            return (raw.decode("latin-1") + raw.decode("utf-16-le", "replace") + raw[1:].decode("utf-16-le", "replace")).lower()
        except OSError:
            return ""

    def open_settings(exe):
        p = subprocess.Popen([exe, "--config", cfg, "--theme=dark", "--no-supervise"], env=env)
        h = wait_for(lambda: window_of(p.pid), 15) and window_of(p.pid)
        user32.SendMessageW(ctypes.c_void_p(h), WM_COMMAND, TAB_SETTINGS, 0)
        time.sleep(0.5)
        return p, h, descendants(h)

    def visible(c, i):
        return c.get(i) and user32.IsWindowVisible(ctypes.c_void_p(c[i])) != 0

    procs = []
    try:
        p, h, c = open_settings(EXE)
        procs.append(p)
        click(c[S_WITH_WINDOWS])
        click(c[S_SAVE])
        ok = wait_for(lambda: os.path.exists(lnk), 5)
        exe_l = os.path.basename(os.path.dirname(EXE)).lower()
        check("T1 Start with Windows: shortcut in the (test) Startup folder, to this exe, with --startup",
              ok and "devspace-gui.exe" in lnk_text() and "--startup" in lnk_text() and exe_l in lnk_text()
              and "start_with_windows = true" in open(cfg, encoding="utf-8").read())
        user32.PostMessageW(ctypes.c_void_p(h), WM_CLOSE, 0, 0)
        p.wait(20)

        moved_dir = os.path.join(work, "przeniesiony")
        os.makedirs(moved_dir, exist_ok=True)
        moved = os.path.join(moved_dir, "devspace-gui.exe")
        import shutil
        shutil.copy2(EXE, moved)
        p, h, c = open_settings(moved)
        procs.append(p)
        check("T2 exe moved: the stale shortcut is shown with Fix", wait_for(lambda: visible(c, S_SHORTCUT_FIX), 5))
        click(c[S_SHORTCUT_FIX])
        check("T3 Fix points the shortcut to the new place", wait_for(lambda: "przeniesiony" in lnk_text(), 5) and not visible(c, S_SHORTCUT_FIX))
        click(c[S_WITH_WINDOWS])
        click(c[S_SAVE])
        check("T4 turned off: the shortcut is removed", wait_for(lambda: not os.path.exists(lnk), 5))
        # Tray on, with start-with-Windows run behaviour.
        click(c[S_TRAY])
        click(c[S_SAVE])
        time.sleep(0.5)
        user32.PostMessageW(ctypes.c_void_p(h), WM_CLOSE, 0, 0)
        time.sleep(1)
        check("T5 tray on: X hides the window, the program keeps running, the note is shown once",
              p.poll() is None and user32.IsWindowVisible(ctypes.c_void_p(h)) == 0 and os.path.exists(os.path.join(work, "state", "tray-note-shown")))
        user32.PostMessageW(ctypes.c_void_p(h), WM_COMMAND, TRAY_SHOW, 0)
        check("T6 tray Show brings the window back", wait_for(lambda: user32.IsWindowVisible(ctypes.c_void_p(h)) != 0, 5))
        user32.PostMessageW(ctypes.c_void_p(h), WM_COMMAND, TRAY_EXIT, 0)
        check("T7 tray Exit really closes", wait_for(lambda: p.poll() is not None, 15))

        # --startup: startup_run (default on) starts the server; tray on: hidden.
        p = subprocess.Popen([EXE, "--startup", "--config", cfg, "--theme=dark", "--no-supervise"], env=env)
        procs.append(p)
        up_ok = wait_for(lambda: (health() or {}).get("pid") == p.pid, 15)
        h = window_of(p.pid)
        check("T8 --startup with the tray: server and tunnel start, window stays hidden", up_ok and h and user32.IsWindowVisible(ctypes.c_void_p(h)) == 0)
        user32.PostMessageW(ctypes.c_void_p(h), WM_COMMAND, TRAY_EXIT, 0)
        check("T9 Exit from the tray stops the server", wait_for(lambda: p.poll() is not None, 20) and health() is None)
    finally:
        for p in procs:
            if p.poll() is None:
                p.kill()
        check("T10 the real Startup folder was not touched", os.path.exists(real) == real_before)


def other_test():
    """C4 in both directions: the window meets a console DevSpace on its port
    (calm state, view only, take over), the console meets the window, and a
    port held by another program."""
    console = os.path.join(os.path.dirname(EXE), "devspace.exe")
    work = os.path.join(WORK, "other")
    ws = os.path.join(work, "ws")
    os.makedirs(ws, exist_ok=True)
    port = PORT + 7
    cfg = os.path.join(work, "devspace.toml")
    with open(cfg, "w", encoding="utf-8") as f:
        f.write(f"[server]\nport = {port}\nlang = 'pl'\nstate_dir = 'state'\n[workspaces]\nroots = ['{ws}']\n[tunnel]\nprovider = 'off'\n")
    base = f"http://127.0.0.1:{port}"

    def health():
        try:
            return json.loads(urllib.request.urlopen(base + "/healthz", timeout=2).read())
        except Exception:
            return None

    def start_console(*extra):
        return subprocess.Popen([console, "--config", cfg, *extra], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, creationflags=0x08000000)  # CREATE_NO_WINDOW

    def btn(c, i):
        h = c.get(i)
        return (get_text(h), user32.IsWindowVisible(ctypes.c_void_p(h)) != 0, user32.IsWindowEnabled(ctypes.c_void_p(h)) != 0) if h else ("", False, False)

    procs = []
    gui = None
    try:
        con = start_console()
        procs.append(con)
        check("C4 console up, /healthz names it (pid, console)", wait_for(lambda: (health() or {}).get("pid") == con.pid, 15), str(health()))
        check("C4 /control/status without the token: 404", urlopen_code(base + "/control/status") == 404)
        gui = subprocess.Popen([EXE, "--config", cfg, "--theme=dark", "--no-supervise"])
        procs.append(gui)
        hwnd = None
        if wait_for(lambda: window_of(gui.pid), 15):
            hwnd = window_of(gui.pid)
        c = descendants(hwnd) if hwnd else {}
        calm = wait_for(lambda: btn(c, ID_START)[0] == "Przejmij" and btn(c, ID_STOP)[1], 15)
        check("C4 window: calm other-instance state with Take over / View only", calm and btn(c, ID_STOP)[0] == "Tylko podgląd" and not btn(c, ID_RESTART)[1],
              f"{btn(c, ID_START)} {btn(c, ID_STOP)}")
        glog = os.path.join(work, "state", "logs")
        names = lambda: [n for n in os.listdir(glog) if n.startswith("devspace") and n.endswith(".log")] if os.path.isdir(glog) else []
        text = lambda: "".join(open(os.path.join(glog, n), encoding="utf-8", errors="replace").read() for n in names())
        check("C4 window log names the console and its PID; the console's log is not overwritten",
              wait_for(lambda: f"konsola, PID {con.pid}" in text(), 5) and f"devspace-{gui.pid}.log" in names(), str(names()))
        user32.PostMessageW(ctypes.c_void_p(hwnd), WM_COMMAND, ID_STOP, 0)
        check("C4 view only: buttons follow (Take over stays)", wait_for(lambda: not btn(c, ID_STOP)[1] and btn(c, ID_START)[0] == "Przejmij", 5))
        call_at(base, "open_default_workspace", {})
        time.sleep(2.5)
        shot(hwnd, os.path.join(WORK, "other-viewing.png"))
        user32.PostMessageW(ctypes.c_void_p(hwnd), WM_COMMAND, ID_START, 0)
        took = wait_for(lambda: con.poll() is not None, 20)
        check("C4 take over: the console stops cleanly (exit 0)", took and con.returncode == 0, f"exit={con.poll()}")
        check("C4 take over: the window serves the same port", wait_for(lambda: (health() or {}).get("pid") == gui.pid and (health() or {}).get("kind") == "window", 15)
              and wait_for(lambda: btn(c, ID_STOP)[0] == "Zatrzymaj" and btn(c, ID_RESTART)[1] and not btn(c, ID_START)[1], 5), str(health()))

        con2 = start_console()
        procs.append(con2)
        out = con2.communicate(timeout=20)[0].decode("utf-8", "replace")
        check("C4 console meets the window: says so calmly, exit 1, window keeps serving",
              con2.returncode == 1 and f"okno, PID {gui.pid}" in out and "--take-over" in out and (health() or {}).get("pid") == gui.pid, out[-300:])
        con3 = start_console("--take-over")
        procs.append(con3)
        check("C4 console --take-over: the window steps back to the calm state",
              wait_for(lambda: (health() or {}).get("pid") == con3.pid, 25) and wait_for(lambda: btn(c, ID_START)[0] == "Przejmij", 10), f"{health()} {btn(c, ID_START)}")
        con3.kill()
        con3.wait(10)
        check("C4 the other one ends: the window offers Start here", wait_for(lambda: btn(c, ID_START)[0] == "Uruchom tutaj" and btn(c, ID_START)[2], 15), str(btn(c, ID_START)))
        user32.PostMessageW(ctypes.c_void_p(hwnd), WM_COMMAND, ID_START, 0)
        check("C4 Start here serves again", wait_for(lambda: (health() or {}).get("pid") == gui.pid, 15))
        user32.PostMessageW(ctypes.c_void_p(hwnd), WM_CLOSE, 0, 0)
        gui.wait(20)

        # [gui] start_server = false: the window opens stopped, but still sees
        # another DevSpace on its port.
        with open(cfg, "a", encoding="utf-8") as f:
            f.write("[gui]\nstart_server = false\n")
        gui = subprocess.Popen([EXE, "--config", cfg, "--theme=dark", "--no-supervise"])
        procs.append(gui)
        hwnd = wait_for(lambda: window_of(gui.pid), 15) and window_of(gui.pid)
        c = descendants(hwnd) if hwnd else {}
        time.sleep(3)
        check("A1 start_server = false: opens stopped with Start, serves nothing", health() is None and btn(c, ID_START)[:2] == ("Uruchom", True), str(btn(c, ID_START)))
        con4 = start_console()
        procs.append(con4)
        wait_for(lambda: (health() or {}).get("pid") == con4.pid, 15)
        user32.PostMessageW(ctypes.c_void_p(hwnd), WM_CLOSE, 0, 0)
        gui.wait(20)
        gui = subprocess.Popen([EXE, "--config", cfg, "--theme=dark", "--no-supervise"])
        procs.append(gui)
        hwnd = wait_for(lambda: window_of(gui.pid), 15) and window_of(gui.pid)
        c = descendants(hwnd) if hwnd else {}
        check("A2 start_server = false with a console running: calm Take over / View only", wait_for(lambda: btn(c, ID_START)[0] == "Przejmij", 10) and (health() or {}).get("pid") == con4.pid)
        user32.PostMessageW(ctypes.c_void_p(hwnd), WM_CLOSE, 0, 0)
        gui.wait(20)
        con4.kill()

        # A port held by a program that is not DevSpace.
        import socket
        sock = socket.socket()
        sock.bind(("127.0.0.1", 0))
        sock.listen(1)
        busy = sock.getsockname()[1]
        cfg2 = os.path.join(work, "busy.toml")
        with open(cfg2, "w", encoding="utf-8") as f:
            f.write(f"[server]\nport = {busy}\nlang = 'pl'\nstate_dir = 'state2'\n[workspaces]\nroots = ['{ws}']\n[tunnel]\nprovider = 'off'\n")
        gui = subprocess.Popen([EXE, "--config", cfg2, "--theme=dark", "--no-supervise"])
        procs.append(gui)
        hwnd = wait_for(lambda: window_of(gui.pid), 15) and window_of(gui.pid)
        c = descendants(hwnd) if hwnd else {}
        log2 = os.path.join(work, "state2", "logs", "devspace.log")
        named = wait_for(lambda: os.path.exists(log2) and f"(PID {os.getpid()})" in open(log2, encoding="utf-8").read() and "python" in open(log2, encoding="utf-8").read().lower(), 10)
        check("C4 port of another program: named with PID, Change port offered", named and btn(c, ID_STOP)[0] == "Zmień port" and btn(c, ID_STOP)[1], str(btn(c, ID_STOP)))
        user32.PostMessageW(ctypes.c_void_p(hwnd), WM_CLOSE, 0, 0)
        gui.wait(20)
        sock.close()
    finally:
        for p in procs:
            if p.poll() is None:
                p.kill()


def urlopen_code(url):
    try:
        return urllib.request.urlopen(url, timeout=3).status
    except urllib.error.HTTPError as e:
        return e.code
    except Exception:
        return -1


def call_at(base, name, args):
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": name, "arguments": args}}).encode()
    req = urllib.request.Request(base + "/mcp", data=body, headers={"Content-Type": "application/json", "Accept": ACCEPT})
    try:
        urllib.request.urlopen(req, timeout=30).read()
    except Exception:
        pass


def shot(hwnd, path):
    """PrintWindow into a PNG-less BMP next to the work folder (for a look)."""
    try:
        gdi32 = ctypes.windll.gdi32
        r = (ctypes.c_long * 4)()
        user32.GetClientRect(ctypes.c_void_p(hwnd), r)
        wd, ht = r[2], r[3]
        hdc = user32.GetDC(ctypes.c_void_p(hwnd))
        mdc = gdi32.CreateCompatibleDC(ctypes.c_void_p(hdc))
        bmp = gdi32.CreateCompatibleBitmap(ctypes.c_void_p(hdc), wd, ht)
        gdi32.SelectObject(ctypes.c_void_p(mdc), ctypes.c_void_p(bmp))
        user32.PrintWindow(ctypes.c_void_p(hwnd), ctypes.c_void_p(mdc), 3)
        class BIH(ctypes.Structure):
            _fields_ = [("biSize", ctypes.c_uint32), ("biWidth", ctypes.c_int32), ("biHeight", ctypes.c_int32), ("biPlanes", ctypes.c_uint16),
                        ("biBitCount", ctypes.c_uint16), ("biCompression", ctypes.c_uint32), ("biSizeImage", ctypes.c_uint32),
                        ("x", ctypes.c_int32), ("y", ctypes.c_int32), ("u", ctypes.c_uint32), ("i", ctypes.c_uint32)]
        bih = BIH(ctypes.sizeof(BIH), wd, -ht, 1, 32, 0, 0, 0, 0, 0, 0)
        buf = ctypes.create_string_buffer(wd * ht * 4)
        gdi32.GetDIBits(ctypes.c_void_p(mdc), ctypes.c_void_p(bmp), 0, ht, buf, ctypes.byref(bih), 0)
        gdi32.DeleteObject(ctypes.c_void_p(bmp))
        gdi32.DeleteDC(ctypes.c_void_p(mdc))
        user32.ReleaseDC(ctypes.c_void_p(hwnd), ctypes.c_void_p(hdc))
        import struct
        import zlib
        bgra = buf.raw
        rgb = bytearray(wd * ht * 3)
        rgb[0::3] = bgra[2::4]
        rgb[1::3] = bgra[1::4]
        rgb[2::3] = bgra[0::4]
        raw = b"".join(b"\x00" + bytes(rgb[y * wd * 3:(y + 1) * wd * 3]) for y in range(ht))
        def chunk(t, d):
            return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
        with open(path, "wb") as f:
            f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", wd, ht, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))
    except Exception as e:
        print("shot failed:", e)


def x2_test():
    """X2: a double-clicked window runs under a supervisor; a crash restarts
    it with a notice; a crash loop stops; the next start shows the report.
    Needs a Debug build (the /debug/panic route)."""
    work = os.path.join(WORK, "x2")
    ws = os.path.join(work, "ws")
    os.makedirs(ws, exist_ok=True)
    port = PORT + 6
    cfg = os.path.join(work, "devspace.toml")
    with open(cfg, "w", encoding="utf-8") as f:
        f.write(f"[server]\nport = {port}\nlang = 'pl'\nstate_dir = 'state'\n[workspaces]\nroots = ['{ws}']\n[tunnel]\nprovider = 'off'\n")
    logs = os.path.join(work, "state", "logs")
    if os.path.isdir(logs):
        for n in os.listdir(logs):
            if n.startswith("crash"):
                os.remove(os.path.join(logs, n))
    base = f"http://127.0.0.1:{port}"

    def up_():
        try:
            urllib.request.urlopen(base + "/healthz", timeout=2).read()
            return True
        except Exception:
            return False

    def panic():
        try:
            urllib.request.urlopen(base + "/debug/panic", timeout=5).read()
        except Exception:
            pass

    def crashes():
        return sorted(n for n in os.listdir(logs) if n.startswith("crash-2") and n.endswith(".txt")) if os.path.isdir(logs) else []

    before = set(gui_windows())
    env = dict(os.environ, DEVSPACE_TEST_PANIC="1", DEVSPACE_TEST_SUPERVISE_MIN_MS="3000")
    sup = subprocess.Popen([EXE, "--config", cfg, "--theme=dark"], env=env)
    mine = set()
    try:
        ok = wait_for(up_, 15)
        first = set(gui_windows()) - before
        mine |= first
        check("X2 double-click start: the window runs as a child of the supervisor", ok and first and sup.pid not in first)
        time.sleep(3.5)
        panic()
        time.sleep(1)
        restarted = wait_for(lambda: (set(gui_windows()) - before - first) and up_(), 20)
        second = set(gui_windows()) - before - first
        mine |= second
        check("X2 crash: report written, window started again and serving", restarted and len(crashes()) == 1, str(crashes()))
        seen = os.path.join(logs, "crash-seen.txt")
        check("X2 the restarted window shows the report once (crash-seen)", wait_for(lambda: os.path.exists(seen) and open(seen).read().strip() == crashes()[0], 5))
        time.sleep(1.2)  # a different second for the next report's name
        panic()
        stopped = wait_for(lambda: sup.poll() is not None, 15)
        check("X2 crash loop (sooner than the minimum): the supervisor stops, nothing left serving",
              stopped and sup.returncode == 3 and not up_() and not (set(gui_windows()) - before), f"exit={sup.poll()}")
        shot = os.path.join(work, "after-crash.bmp")
        p = subprocess.Popen([EXE, "--config", cfg, "--theme=dark", "--no-start", f"--shot={shot}", "--shot-after=2500"])
        p.wait(30)
        check("X2 next start: the newest report is shown", len(crashes()) == 2 and open(seen).read().strip() == crashes()[-1] and os.path.exists(shot))
    finally:
        if sup.poll() is None:
            sup.kill()
        for pid in mine:
            subprocess.run(["taskkill", "/F", "/PID", str(pid)], capture_output=True)


if __name__ == "__main__":
    sys.exit(main())
