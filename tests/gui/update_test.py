"""Updates against a local mock release server (no real network).

Usage: python update_test.py <devspace-gui.exe> <work dir> <port>

The app folder is a copy (<work>\\update\\app) of devspace-gui.exe and
devspace.exe; the "new release" is the same exes with a marker appended, so
the swap can be seen in the files. The mock server answers the GitHub API
path for the latest release and serves the assets and SHA256SUMS.
"""
import ctypes, hashlib, http.server, json, os, shutil, subprocess, sys, threading, time
import importlib.util

spec = importlib.util.spec_from_file_location("gt", os.path.join(os.path.dirname(os.path.abspath(__file__)), "gui_test.py"))
gt = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gt)
import psutil

u = ctypes.windll.user32
U_AUTO, U_CHECK, U_INSTALL, U_CHANGES, U_ROLLBACK = 261, 262, 263, 264, 265
MARK = b"\0DEVSPACE-TEST-UPDATE-3.9.0"
REPO = "snakex21/devspace-go"

work = os.path.normpath(os.path.abspath(os.path.join(gt.WORK, "update")))  # forward slashes in arguments work too
shutil.rmtree(work, ignore_errors=True)
app = os.path.join(work, "app")
rel = os.path.join(work, "release")
os.makedirs(os.path.join(app, "ws"))
os.makedirs(rel)
src_dir = os.path.dirname(os.path.normpath(os.path.abspath(gt.EXE)))
for n in ("devspace-gui.exe", "devspace.exe"):
    shutil.copy(os.path.join(src_dir, n), os.path.join(app, n))
    data = open(os.path.join(src_dir, n), "rb").read() + MARK
    open(os.path.join(rel, n), "wb").write(data)

state = {"bad": True, "tag": "v3.9.0", "huge": False}


class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def send(self, body, ctype="application/octet-stream"):
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        base = f"http://127.0.0.1:{self.server.server_port}"
        if self.path == f"/repos/{REPO}/releases/latest":
            j = {"tag_name": state["tag"], "body": "## Test release\n- mock notes",
                 "assets": [{"name": n, "browser_download_url": f"{base}/dl/{n}"} for n in ("devspace-gui.exe", "devspace.exe", "SHA256SUMS")]}
            return self.send(json.dumps(j).encode(), "application/json")
        if self.path == "/dl/SHA256SUMS":
            lines = []
            for n in ("devspace-gui.exe", "devspace.exe"):
                h = hashlib.sha256(open(os.path.join(rel, n), "rb").read()).hexdigest()
                if state["bad"] and n == "devspace.exe":
                    h = "0" * 64
                lines.append(f"{h}  {n}")
            pad = ("#" * 1000 + "\n") * 100 if state["huge"] else ""  # 100 KB: over the 64 KB limit
            return self.send(("\n".join(lines) + "\n" + pad).encode(), "text/plain")
        if self.path.startswith("/dl/"):
            p = os.path.join(rel, self.path[4:])
            if os.path.isfile(p):
                return self.send(open(p, "rb").read())
        self.send_response(404)
        self.end_headers()


srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
env = dict(os.environ, DEVSPACE_TEST_UPDATE_URL=f"http://127.0.0.1:{srv.server_port}")

cfg = os.path.join(app, "devspace.toml")
open(cfg, "w", encoding="utf-8").write(
    f"[server]\nport = {gt.PORT + 13}\nlang = 'pl'\nstate_dir = 'state'\n[workspaces]\nroots = ['{app}\\\\ws']\n"
    "[tunnel]\nprovider = 'off'\n[gui]\nstart_server = false\n")


def app_procs():
    out = []
    for p in psutil.process_iter(["exe"]):
        try:
            e = p.info["exe"] or ""
        except Exception:
            continue
        if e.lower().startswith(work.lower()):
            out.append(p)
    return out


def close_all():
    for p in app_procs():
        h = gt.window_of(p.pid)
        if h:
            u.PostMessageW(ctypes.c_void_p(h), 0x10, 0, 0)
    gt.wait_for(lambda: not app_procs(), 15)
    for p in app_procs():
        p.kill()


def vis(c, i):
    return u.IsWindowVisible(ctypes.c_void_p(c[i])) != 0


def marked(n):
    return open(os.path.join(app, n), "rb").read().endswith(MARK)


p = subprocess.Popen([os.path.join(app, "devspace-gui.exe"), "--config", cfg, "--theme=dark", "--no-supervise", "--view=settings"], env=env)
try:
    h = gt.wait_for(lambda: gt.window_of(p.pid), 15) and gt.window_of(p.pid)
    c = gt.descendants(h)
    # U1: the check when the window opens (once a day) finds v3.9.0.
    gt.check("U1 the check on start finds the new release (Install visible, nothing installed)",
             gt.wait_for(lambda: vis(c, U_INSTALL), 10) and not marked("devspace.exe"))
    stamp = os.path.join(app, "state", "update-check.txt")
    gt.check("U2 the daily check is recorded", os.path.isfile(stamp))
    # U3: a wrong SHA256 changes nothing.
    stage = os.path.join(app, "state", "update", "v3.9.0")
    gt.click(c[U_INSTALL])
    # The stage folder appears for the download and goes away on the mismatch
    # (hashing in a Debug build takes a few seconds).
    gt.wait_for(lambda: os.path.exists(stage), 5, 0.05)
    gt.wait_for(lambda: not os.path.exists(stage), 30)
    gt.check("U3 a SHA256 mismatch: nothing staged, the files and the window stay",
             not os.path.exists(stage) and not marked("devspace.exe") and p.poll() is None)
    # U7: a tag that is not a plain name never becomes a path.
    state["bad"] = False
    state["tag"] = "..\\..\\evil"
    gt.click(c[U_CHECK])
    time.sleep(3)
    gt.check("U7 a release tag with path characters is refused (no Install, no folder made)",
             not vis(c, U_INSTALL) and not os.path.exists(os.path.join(app, "evil")) and not os.path.exists(os.path.join(work, "evil")))
    state["tag"] = "v3.9.0"
    # U8: a SHA256SUMS over the size limit stops the download; nothing changes.
    state["huge"] = True
    gt.click(c[U_CHECK])
    gt.wait_for(lambda: vis(c, U_INSTALL), 10)
    gt.click(c[U_INSTALL])
    gt.wait_for(lambda: os.path.exists(stage), 5, 0.05)
    gt.wait_for(lambda: not os.path.exists(stage), 30)
    gt.check("U8 a file over the size limit stops the download; the exes stay",
             not os.path.exists(stage) and not marked("devspace.exe") and p.poll() is None)
    state["huge"] = False
    # U4: the right sums: download, helper, swap, new window.
    gt.click(c[U_CHECK])
    gt.wait_for(lambda: vis(c, U_INSTALL), 10)
    gt.click(c[U_INSTALL])
    ok = gt.wait_for(lambda: p.poll() is not None, 20)
    swapped = gt.wait_for(lambda: marked("devspace.exe") and marked("devspace-gui.exe"), 20)
    olds = all(os.path.isfile(os.path.join(app, n + ".old")) and not open(os.path.join(app, n + ".old"), "rb").read().endswith(MARK)
               for n in ("devspace-gui.exe", "devspace.exe"))
    restarted = gt.wait_for(lambda: any(gt.window_of(q.pid) for q in app_procs()), 20)
    gt.check("U4 install: the window closes, the exes are swapped, the old ones kept as .old, the window starts again",
             ok and swapped and olds and restarted)
    gt.check("U5 the config is untouched by the update", "start_server = false" in open(cfg, encoding="utf-8").read())
    # U6: rollback from the restarted window.
    procs = [q for q in app_procs() if gt.window_of(q.pid)]
    h2 = gt.window_of(procs[0].pid)
    # Open Settings in the new window (tab_settings, id 113 in the main window).
    gt.wait_for(lambda: 113 in gt.descendants(h2), 10)
    time.sleep(1.0)
    gt.click(gt.descendants(h2)[113])
    c2 = gt.wait_for(lambda: U_ROLLBACK in gt.descendants(h2), 10) and gt.descendants(h2)
    has_rb = bool(c2) and gt.wait_for(lambda: vis(c2, U_ROLLBACK), 10)
    gt.click(c2[U_ROLLBACK])
    back = gt.wait_for(lambda: not marked("devspace.exe") and not marked("devspace-gui.exe"), 30)
    again = gt.wait_for(lambda: any(gt.window_of(q.pid) for q in app_procs() if q.pid != procs[0].pid), 20)
    gt.check("U6 'Restore the previous version' swaps back (the newer one becomes .old) and starts again",
             has_rb and back and again and open(os.path.join(app, "devspace.exe.old"), "rb").read().endswith(MARK))
finally:
    if p.poll() is None:
        p.kill()
    close_all()
    srv.shutdown()
print(sum(1 for r in gt.RESULTS if r[1]), "passed,", sum(1 for r in gt.RESULTS if not r[1]), "failed")
