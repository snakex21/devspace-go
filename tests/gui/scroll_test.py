r"""Scrolling repaint test: scrolls the log and the settings page in every way
a user can (wheel, high-resolution wheel, scrollbar arrows, page clicks,
thumb drag, keyboard) while new log lines arrive, and checks that what is on
the screen equals a full repaint (no stale strips, no rows from the old
offset). Tunnel off, own port; never touches the user's DevSpace.

    python tests\gui\scroll_test.py <devspace-gui.exe> <devspace.toml> <port> <out folder> [dpi ...]

The toml must use <port> and provider = 'off'. dpi values: 0 = the system's
own scaling, or 96 / 144 / 192 (forced). Pictures of every case go to <out>.
"""
import ctypes
import ctypes.wintypes as wt
import json
import os
import subprocess
import sys
import threading
import time
import urllib.request

from PIL import Image, ImageChops

EXE, CFG, PORT, OUT = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
DPIS = [int(x) for x in sys.argv[5:]] or [0]
BASE = f"http://127.0.0.1:{PORT}"
os.makedirs(OUT, exist_ok=True)

ctypes.windll.shcore.SetProcessDpiAwareness(2)
user32 = ctypes.windll.user32
user32.SendMessageW.argtypes = [wt.HWND, wt.UINT, wt.WPARAM, wt.LPARAM]
user32.PostMessageW.argtypes = [wt.HWND, wt.UINT, wt.WPARAM, wt.LPARAM]
WM_CLOSE, WM_COMMAND, WM_VSCROLL, WM_MOUSEWHEEL, WM_KEYDOWN = 0x10, 0x111, 0x115, 0x20A, 0x100
RESULTS = []
feed_on = threading.Event()
stop_feed = threading.Event()


def check(name, cond, detail=""):
    RESULTS.append(bool(cond))
    print(f"{'PASS' if cond else 'FAIL'}  {name}  {detail}", flush=True)


def call(name, args):
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/call",
                       "params": {"name": name, "arguments": dict(args, workspaceId="default")}}).encode()
    req = urllib.request.Request(BASE + "/mcp", data=body, headers={
        "Content-Type": "application/json", "Accept": "application/json, text/event-stream"})
    urllib.request.urlopen(req, timeout=10).read()


def feeder():
    while not stop_feed.is_set():
        if feed_on.wait(0.2):
            try:
                call("ls", {"path": "."})
            except Exception:
                time.sleep(0.2)
            time.sleep(0.03)


def windows_of(pid, cls):
    found = []
    proto = ctypes.WINFUNCTYPE(ctypes.c_bool, wt.HWND, wt.LPARAM)

    def child(h, _):
        buf = ctypes.create_unicode_buffer(64)
        user32.GetClassNameW(h, buf, 64)
        if buf.value == cls:
            found.append(h)
        return True

    def top(h, _):
        p = wt.DWORD()
        user32.GetWindowThreadProcessId(h, ctypes.byref(p))
        if p.value == pid:
            buf = ctypes.create_unicode_buffer(64)
            user32.GetClassNameW(h, buf, 64)
            if buf.value == cls:
                found.append(h)
            user32.EnumChildWindows(h, proto(child), 0)
        return True

    user32.EnumWindows(proto(top), 0)
    return found


gdi32 = ctypes.windll.gdi32
gdi32.SelectObject.argtypes = [wt.HDC, wt.HGDIOBJ]
gdi32.SelectObject.restype = wt.HGDIOBJ
gdi32.CreateCompatibleBitmap.restype = wt.HBITMAP
gdi32.CreateCompatibleDC.restype = wt.HDC
user32.GetDC.restype = wt.HDC
user32.GetAncestor.restype = wt.HWND
user32.GetAncestor.argtypes = [wt.HWND, wt.UINT]
user32.PrintWindow.argtypes = [wt.HWND, wt.HDC, wt.UINT]
user32.RedrawWindow.argtypes = [wt.HWND, ctypes.c_void_p, ctypes.c_void_p, wt.UINT]
gdi32.GetDIBits.argtypes = [wt.HDC, wt.HBITMAP, wt.UINT, wt.UINT, ctypes.c_void_p, ctypes.c_void_p, wt.UINT]
gdi32.DeleteObject.argtypes = [wt.HGDIOBJ]
gdi32.DeleteDC.argtypes = [wt.HDC]
gdi32.CreateCompatibleDC.argtypes = [wt.HDC]
gdi32.CreateCompatibleBitmap.argtypes = [wt.HDC, ctypes.c_int, ctypes.c_int]
user32.ReleaseDC.argtypes = [wt.HWND, wt.HDC]
user32.GetDC.argtypes = [wt.HWND]


def grab(h):
    """What DWM shows for window h (its client area), even if other windows
    cover it: PrintWindow(PW_RENDERFULLCONTENT) reads the composed surface
    and does not ask the window to repaint."""
    top = user32.GetAncestor(h, 2)
    wr = wt.RECT()
    user32.GetWindowRect(top, ctypes.byref(wr))
    w_, h_ = wr.right - wr.left, wr.bottom - wr.top
    sdc = user32.GetDC(None)
    mdc = gdi32.CreateCompatibleDC(sdc)
    bmp = gdi32.CreateCompatibleBitmap(sdc, w_, h_)
    old = gdi32.SelectObject(mdc, bmp)
    user32.PrintWindow(top, mdc, 2)
    gdi32.SelectObject(mdc, old)

    class BIH(ctypes.Structure):
        _fields_ = [("biSize", wt.DWORD), ("biWidth", ctypes.c_long), ("biHeight", ctypes.c_long),
                    ("biPlanes", wt.WORD), ("biBitCount", wt.WORD), ("biCompression", wt.DWORD),
                    ("biSizeImage", wt.DWORD), ("a", ctypes.c_long), ("b", ctypes.c_long),
                    ("c", wt.DWORD), ("d", wt.DWORD)]
    bi = BIH(ctypes.sizeof(BIH), w_, -h_, 1, 32, 0, 0, 0, 0, 0, 0)
    buf = ctypes.create_string_buffer(w_ * h_ * 4)
    gdi32.GetDIBits(mdc, bmp, 0, h_, buf, ctypes.byref(bi), 0)
    gdi32.DeleteObject(bmp)
    gdi32.DeleteDC(mdc)
    user32.ReleaseDC(None, sdc)
    img = Image.frombuffer("RGBA", (w_, h_), buf, "raw", "BGRA", 0, 1).convert("RGB")
    r = wt.RECT()
    user32.GetClientRect(h, ctypes.byref(r))
    p = wt.POINT(0, 0)
    user32.ClientToScreen(h, ctypes.byref(p))
    x, y = p.x - wr.left, p.y - wr.top
    return img.crop((x, y, x + r.right, y + r.bottom))


def settle_and_compare(name, h, keep):
    """Screen as it is now vs. after a forced full repaint."""
    feed_on.clear()
    time.sleep(0.35)
    a = grab(h)
    user32.RedrawWindow(h, None, None, 0x0001 | 0x0004 | 0x0080 | 0x0100)
    time.sleep(0.25)
    b = grab(h)
    diff = ImageChops.difference(a, b).getbbox()
    if diff or keep:
        a.save(os.path.join(OUT, name + ".png"))
    if diff:
        b.save(os.path.join(OUT, name + "-full.png"))
    check(name, diff is None, f"differs in {diff}" if diff else "")
    feed_on.set()


def actions(h, wheel_target):
    def wheel(delta, n):
        for _ in range(n):
            r = wt.RECT()
            user32.GetWindowRect(wheel_target, ctypes.byref(r))
            x, y = (r.left + r.right) // 2, (r.top + r.bottom) // 2
            user32.SendMessageW(wheel_target, WM_MOUSEWHEEL, (delta & 0xFFFF) << 16, (y << 16) | (x & 0xFFFF))
            time.sleep(0.02)

    def vs(code, n=1, pos=0):
        for _ in range(n):
            user32.SendMessageW(h, WM_VSCROLL, (pos << 16) | code, 0)
            time.sleep(0.02)

    def key(vk, n=1):
        user32.SetFocus(h)
        for _ in range(n):
            user32.SendMessageW(h, WM_KEYDOWN, vk, 0)
            time.sleep(0.02)

    return [
        ("wheel-up", lambda: wheel(120, 4)),
        ("wheel-hires-up", lambda: wheel(30, 9)),
        ("wheel-down", lambda: wheel(-120, 2)),
        ("arrow-up", lambda: vs(0, 5)),
        ("arrow-down", lambda: vs(1, 3)),
        ("page-up", lambda: vs(2, 2)),
        ("page-down", lambda: vs(3, 1)),
        ("thumb-drag", lambda: [vs(5, 1, p) for p in (3, 9, 17, 6)] and vs(4, 1, 6)),
        ("top", lambda: vs(6)),
        ("key-end", lambda: key(0x23)),
        ("key-pgup", lambda: key(0x21, 2)),
        ("key-home", lambda: key(0x24)),
        ("key-pgdn", lambda: key(0x22)),
        ("bottom", lambda: vs(7)),
    ]


def run_case(dpi, theme):
    tag = f"{'sys' if dpi == 0 else dpi}-{theme}"
    args = [EXE, "--config", CFG, f"--theme={theme}", "--size=620x720", "--no-supervise"]
    if dpi:
        args.append(f"--dpi={dpi}")
    proc = subprocess.Popen(args)
    try:
        t0 = time.time()
        while time.time() - t0 < 15 and not windows_of(proc.pid, "DevSpaceLogView"):
            time.sleep(0.2)
        main = windows_of(proc.pid, "DevSpaceWindow")[0]
        for _ in range(80):
            try:
                urllib.request.urlopen(BASE + "/healthz", timeout=1).read()
                break
            except Exception:
                time.sleep(0.25)
        feed_on.set()
        time.sleep(4)  # a few hundred lines
        log = windows_of(proc.pid, "DevSpaceLogView")[0]
        for name, act in actions(log, log):
            act()
            settle_and_compare(f"log-{tag}-{name}", log, name == "page-up")
        user32.SendMessageW(main, WM_COMMAND, 113, 0)  # Ustawienia
        time.sleep(0.5)
        page = windows_of(proc.pid, "DevSpaceSettingsContent")[0]
        for name, act in actions(page, page):
            act()
            settle_and_compare(f"settings-{tag}-{name}", page, name == "page-down")
        user32.SendMessageW(main, WM_COMMAND, 112, 0)  # back to the overview
        time.sleep(0.4)
        settle_and_compare(f"log-{tag}-back", log, False)
    finally:
        feed_on.clear()
        user32.PostMessageW(windows_of(proc.pid, "DevSpaceWindow")[0] if windows_of(proc.pid, "DevSpaceWindow") else None, WM_CLOSE, 0, 0)
        try:
            proc.wait(15)
        except subprocess.TimeoutExpired:
            proc.kill()


threading.Thread(target=feeder, daemon=True).start()
for d in DPIS:
    for th in ("dark", "light"):
        run_case(d, th)
stop_feed.set()
print(f"{sum(RESULTS)}/{len(RESULTS)} passed")
sys.exit(0 if all(RESULTS) else 1)
