"""Language list in Settings: type-to-search, wheel steps, about 14 rows,
and captures of the open list (langlist-*.png in the work folder).
Usage: python langlist_test.py <devspace-gui.exe> <work dir> <port> [--dpi=N]"""
import ctypes, subprocess, sys, time, os
sys.argv = ["gui_test.py", sys.argv[1], sys.argv[2], sys.argv[3]] + sys.argv[4:]
import importlib.util
spec = importlib.util.spec_from_file_location("gt", os.path.join(os.path.dirname(os.path.abspath(__file__)), "gui_test.py"))
gt = importlib.util.module_from_spec(spec); spec.loader.exec_module(gt)
u = ctypes.windll.user32
work = os.path.join(gt.WORK, "langlist"); os.makedirs(os.path.join(work, "ws"), exist_ok=True)
cfg = os.path.join(work, "devspace.toml")
open(cfg, "w", encoding="utf-8").write(f"[server]\nport = {gt.PORT+11}\nlang = 'pl'\nstate_dir = 'state'\n[workspaces]\nroots = ['{work}\\\\ws']\n[tunnel]\nprovider = 'off'\n[gui]\nstart_server = false\n")
extra = sys.argv[4:]
p = subprocess.Popen([gt.EXE, "--config", cfg, "--theme=dark", "--no-supervise", "--view=settings"] + extra)
try:
    h = gt.wait_for(lambda: gt.window_of(p.pid), 15) and gt.window_of(p.pid)
    time.sleep(1)
    c = gt.descendants(h)
    combo = c[212]
    class CBI(ctypes.Structure):
        _fields_ = [("cbSize", ctypes.c_uint32), ("rcItem", ctypes.c_long*4), ("rcButton", ctypes.c_long*4), ("stateButton", ctypes.c_uint32), ("hwndCombo", ctypes.c_void_p), ("hwndItem", ctypes.c_void_p), ("hwndList", ctypes.c_void_p)]
    info = CBI(); info.cbSize = ctypes.sizeof(CBI)
    u.SendMessageW(ctypes.c_void_p(combo), 0x164, 0, ctypes.byref(info))
    lst = info.hwndList
    # type-to-search while closed
    for ch in "pol":
        u.SendMessageW(ctypes.c_void_p(combo), 0x0102, ord(ch), 0)
    sel = u.SendMessageW(ctypes.c_void_p(combo), 0x147, 0, 0)
    buf = ctypes.create_unicode_buffer(128); u.SendMessageW(ctypes.c_void_p(combo), 0x148, sel, buf)
    gt.check("L1 type 'pol': Polski selected", buf.value == "Polski", buf.value)
    time.sleep(1.2)
    for ch in "deu":
        u.SendMessageW(ctypes.c_void_p(combo), 0x0102, ord(ch), 0)
    time.sleep(0.3)
    sel = u.SendMessageW(ctypes.c_void_p(combo), 0x147, 0, 0); u.SendMessageW(ctypes.c_void_p(combo), 0x148, sel, buf)
    gt.check("L2 after a pause a new search starts ('deu' -> Deutsch)", buf.value == "Deutsch", buf.value)
    time.sleep(1.2)
    for ch in "pol":
        u.SendMessageW(ctypes.c_void_p(combo), 0x0102, ord(ch), 0)
    u.SendMessageW(ctypes.c_void_p(combo), 0x14F, 1, 0)  # CB_SHOWDROPDOWN
    time.sleep(0.8)
    u.SendMessageW(ctypes.c_void_p(lst), 0x197, 0, 0)
    t0 = u.SendMessageW(ctypes.c_void_p(lst), 0x18E, 0, 0)
    u.SendMessageW(ctypes.c_void_p(lst), 0x020A, ((-120) & 0xFFFF) << 16, 0)
    t1 = u.SendMessageW(ctypes.c_void_p(lst), 0x18E, 0, 0)
    lines = ctypes.c_uint(); u.SystemParametersInfoW(0x68, 0, ctypes.byref(lines), 0)
    for _ in range(4):
        u.SendMessageW(ctypes.c_void_p(lst), 0x020A, ((-30) & 0xFFFF) << 16, 0)
    t2 = u.SendMessageW(ctypes.c_void_p(lst), 0x18E, 0, 0)
    gt.check("L3 one notch scrolls the system's lines; 4 high-res quarter notches add up to one notch", t1 - t0 == lines.value and t2 - t1 == lines.value, f"{t0}->{t1}->{t2} lines={lines.value}")
    u.SendMessageW(ctypes.c_void_p(lst), 0x197, 0, 0)
    r = (ctypes.c_long*4)(); u.GetClientRect(ctypes.c_void_p(lst), r)
    ih = u.SendMessageW(ctypes.c_void_p(combo), 0x154, 0, 0)
    gt.check("L4 about 14 rows visible", 12 <= r[3] // ih <= 16, f"{r[3]}/{ih}")
    gt.shot(lst, os.path.join(gt.WORK, f"langlist-top{''.join(extra)}.png"))
    u.SendMessageW(ctypes.c_void_p(lst), 0x197, 14, 0); time.sleep(0.3)
    gt.shot(lst, os.path.join(gt.WORK, f"langlist-mid{''.join(extra)}.png"))
    u.SendMessageW(ctypes.c_void_p(lst), 0x197, 30, 0); time.sleep(0.3)
    gt.shot(lst, os.path.join(gt.WORK, f"langlist-end{''.join(extra)}.png"))
    u.SendMessageW(ctypes.c_void_p(combo), 0x14F, 0, 0)
    u.PostMessageW(ctypes.c_void_p(h), 0x10, 0, 0); p.wait(15)
finally:
    if p.poll() is None: p.kill()
print(sum(1 for r in gt.RESULTS if r[1]), "passed,", sum(1 for r in gt.RESULTS if not r[1]), "failed")
