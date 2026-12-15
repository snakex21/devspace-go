"""M1 fault-injection tests (docs/RESILIENCE.md). Windows only.

usage: python m1.py DEVSPACE_EXE WORK_DIR [--only NAME[,NAME]] [--port-base N]

Each test starts its own devspace.exe copy in WORK_DIR\\<test> on a test
port (default 17690+) and kills only the processes it started. Nothing
here starts a tunnel.
"""
import ctypes
import json
import os
import shutil
import socket
import subprocess
import sys
import threading
import time
import urllib.request

ACCEPT = "application/json, text/event-stream"
RESULTS = []
CREATE_NO_WINDOW = 0x08000000


def ps(cmd):
    r = subprocess.run(["powershell", "-NoProfile", "-NonInteractive", "-Command", cmd],
                       capture_output=True, text=True, timeout=60)
    return r.stdout.strip()


def children(pid):
    """All descendants of pid (PIDs)."""
    out = ps("Get-CimInstance Win32_Process | ForEach-Object { \"$($_.ProcessId) $($_.ParentProcessId) $($_.Name)\" }")
    parent = {}
    for line in out.splitlines():
        a, b, name = line.split(None, 2)
        # The server's own console host is not a process it started.
        if int(b) == pid and name.lower() == "conhost.exe":
            continue
        parent[int(a)] = int(b)
    found, frontier = set(), {pid}
    while frontier:
        nxt = {c for c, p in parent.items() if p in frontier and c not in found and c != pid}
        found |= nxt
        frontier = nxt
    return found


def alive(pids):
    if not pids:
        return set()
    out = ps("Get-Process -Id %s -ErrorAction SilentlyContinue | ForEach-Object { $_.Id }" % ",".join(map(str, pids)))
    return {int(x) for x in out.split()}


def rss_mb(pid):
    v = ps(f"(Get-Process -Id {pid}).WorkingSet64")
    return int(v) / 1e6 if v else -1


class Server:
    def __init__(self, exe, work, name, port, toml_extra="", env=None, keep_dir=False):
        self.dir = os.path.join(work, name)
        if not keep_dir and os.path.isdir(self.dir):
            shutil.rmtree(self.dir, ignore_errors=True)
        os.makedirs(os.path.join(self.dir, "root"), exist_ok=True)
        self.exe = os.path.join(self.dir, "devspace.exe")
        shutil.copy(exe, self.exe)
        pdb = os.path.splitext(exe)[0] + ".pdb"
        if os.path.exists(pdb):
            shutil.copy(pdb, os.path.splitext(self.exe)[0] + ".pdb")
        self.port = port
        self.base = f"http://127.0.0.1:{port}"
        self.root = os.path.join(self.dir, "root")
        if not keep_dir or not os.path.exists(os.path.join(self.dir, "devspace.toml")):
            with open(os.path.join(self.dir, "devspace.toml"), "w", encoding="utf-8") as f:
                # Never a real tunnel: provider off unless a test points ngrok at the fake.
                tunnel = "" if "[tunnel.ngrok]" in toml_extra else "[tunnel]\nprovider = 'off'\n"
                f.write(f"[server]\nport = {port}\nsecret_path = ''\nstate_dir = 'state'\nlang = 'en'\n"
                        f"[workspaces]\nroots = ['{self.root}']\n{tunnel}{toml_extra}\n")
        self.env = dict(os.environ, **(env or {}))
        self.proc = None
        self.out = os.path.join(self.dir, "out.txt")

    def start(self, wait=True):
        self.proc = subprocess.Popen([self.exe], cwd=self.dir, stdin=subprocess.DEVNULL,
                                     stdout=open(self.out, "wb"), stderr=subprocess.STDOUT,
                                     env=self.env, creationflags=CREATE_NO_WINDOW)
        if wait:
            for _ in range(100):
                try:
                    urllib.request.urlopen(self.base + "/healthz", timeout=1).read()
                    return self
                except Exception:
                    if self.proc.poll() is not None:
                        raise RuntimeError("server exited: " + self.output())
                    time.sleep(0.05)
            raise RuntimeError("server did not start")
        return self

    def output(self):
        try:
            return open(self.out, encoding="utf-8", errors="replace").read()
        except OSError:
            return ""

    def kill(self):
        if self.proc and self.proc.poll() is None:
            self.proc.kill()
            self.proc.wait(10)

    def call(self, name, args, timeout=120):
        body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/call",
                           "params": {"name": name, "arguments": args}}).encode()
        req = urllib.request.Request(self.base + "/mcp", data=body,
                                     headers={"Content-Type": "application/json", "Accept": ACCEPT})
        with urllib.request.urlopen(req, timeout=timeout) as r:
            res = json.loads(r.read())["result"]
        return res["content"][0]["text"], bool(res.get("isError"))

    def ping_ms(self):
        t = time.time()
        body = b'{"jsonrpc":"2.0","id":1,"method":"ping"}'
        req = urllib.request.Request(self.base + "/mcp", data=body,
                                     headers={"Content-Type": "application/json", "Accept": ACCEPT})
        urllib.request.urlopen(req, timeout=10).read()
        return (time.time() - t) * 1000


def check(name, cond, detail=""):
    RESULTS.append((name, bool(cond), detail))
    print(f"{'PASS' if cond else 'FAIL'}  {name}  {detail}", flush=True)


def ws(s):
    return {"workspaceId": "default"}


# ---------------------------------------------------------------- tests

def t_q1_disconnect(exe, work, port):
    s = Server(exe, work, "q1", port).start()
    try:
        body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {
            "name": "bash", "arguments": {"workspaceId": "default", "command": "Start-Sleep 60", "timeout": 120}}}).encode()
        sock = socket.create_connection(("127.0.0.1", port))
        sock.sendall(b"POST /mcp HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Type: application/json\r\nAccept: " +
                     ACCEPT.encode() + b"\r\nContent-Length: " + str(len(body)).encode() + b"\r\n\r\n" + body)
        time.sleep(3)
        kids = children(s.proc.pid)
        sock.close()
        time.sleep(3)
        left = alive(kids)
        check("Q1 client disconnect kills the shell tree", kids and not left, f"children={len(kids)} left={len(left)}")
        check("Q1 next request works", s.ping_ms() < 1000)
    finally:
        s.kill()


def t_q2_huge(exe, work, port):
    s = Server(exe, work, "q2", port).start()
    try:
        text, err = s.call("bash", {"workspaceId": "default", "command": "$s='x'*1MB; 1..50 | % { [Console]::Out.Write($s) }", "timeout": 120})
        # Like Go: the capped output plus its marker is cut again by truncateOutput.
        check("Q2 bash 50 MB output is capped", text.endswith("[output truncated after 262144 bytes]") and len(text) < 300_000, f"len={len(text)}")
        big = os.path.join(s.root, "big.txt")
        with open(big, "wb") as f:
            line = b"y" * 99 + b"\n"
            for _ in range(1_000_000):
                f.write(line)
        text, err = s.call("read", {"workspaceId": "default", "path": "big.txt"})
        check("Q2 read 100 MB without limit is refused", err and "file is too large" in text, text[:80])
        text, err = s.call("read", {"workspaceId": "default", "path": "big.txt", "offset": 999_990, "limit": 5})
        check("Q2 read 100 MB with offset/limit", not err and text.count("\n") >= 4)
        with open(os.path.join(s.root, "many.txt"), "w") as f:
            f.write("match\n" * 5000)
        text, err = s.call("grep", {"workspaceId": "default", "pattern": "match", "path": "many.txt"})
        check("Q2 grep stops at 500 matches", "[truncated after 500 matches]" in text)
        mb = rss_mb(s.proc.pid)
        check("Q2 memory stays bounded", 0 < mb < 120, f"{mb:.0f} MB")
    finally:
        s.kill()


def t_q3_parallel(exe, work, port):
    s = Server(exe, work, "q3", port).start()
    try:
        done = []

        def run():
            t, e = s.call("bash", {"workspaceId": "default", "command": "Start-Sleep 5; 'ok'"})
            done.append(t.strip())
        th = [threading.Thread(target=run) for _ in range(20)]
        for t in th:
            t.start()
        time.sleep(1.5)
        ms = s.ping_ms()
        for t in th:
            t.join(60)
        check("Q3 ping answers while 20 slow commands run", ms < 1000, f"{ms:.0f} ms")
        check("Q3 all 20 slow commands finish", done.count("ok") == 20, f"{done.count('ok')}/20")
    finally:
        s.kill()


def t_q4_timeout(exe, work, port):
    s = Server(exe, work, "q4", port).start()
    try:
        t0 = time.time()
        text, err = s.call("bash", {"workspaceId": "default", "command": "Start-Sleep 30", "timeout": 1})
        el = time.time() - t0
        check("Q4 foreground timeout kills and reports", err and "command timed out after 1s and was terminated" in text and el < 5, f"{el:.1f}s")
        left = alive(children(s.proc.pid))
        check("Q4 nothing left running", not left)
    finally:
        s.kill()


def t_q5_jobs(exe, work, port):
    s = Server(exe, work, "q5", port).start()
    try:
        text, err = s.call("bash", {"workspaceId": "default", "background": True,
                                    "command": "$l='z'*1000; while($true){ [Console]::Out.WriteLine($l) }"})
        jid = text.split("Started background job ")[1][:6]
        check("Q5 background job starts and returns", not err and "Started background job" in text)
        time.sleep(3)
        out, err = s.call("bash_jobs", {"action": "output", "jobId": jid, "offset": 0, "maxBytes": 1000})
        check("Q5 old output reported as dropped", "earlier bytes are no longer kept" in out, out.splitlines()[0][:80])
        nxt = int(out.rsplit("next offset ", 1)[1].rstrip("]"))
        out2, _ = s.call("bash_jobs", {"action": "output", "jobId": jid, "offset": nxt, "maxBytes": 1000})
        nxt2 = int(out2.rsplit("next offset ", 1)[1].rstrip("]"))
        check("Q5 incremental read advances", nxt2 > nxt)
        lst, _ = s.call("bash_jobs", {"action": "list"})
        check("Q5 list shows it running", jid in lst and "running" in lst)
        st, _ = s.call("bash_jobs", {"action": "stop", "jobId": jid})
        time.sleep(1)
        check("Q5 stop kills the tree", "Stopped job" in st and not alive(children(s.proc.pid)))
        mb = rss_mb(s.proc.pid)
        check("Q5 memory bounded under a flooding job", 0 < mb < 80, f"{mb:.0f} MB")
        # wait with timeout and exit code
        text, _ = s.call("bash", {"workspaceId": "default", "background": True, "command": "Start-Sleep 2; 'done'; exit 4"})
        jid = text.split("Started background job ")[1][:6]
        w, _ = s.call("bash_jobs", {"action": "wait", "jobId": jid, "timeout": 10})
        check("Q5 wait returns output and exit code", "done" in w and "exited with code 4" in w, w[-60:])
    finally:
        s.kill()


def t_q6_slowloris(exe, work, port):
    s = Server(exe, work, "q6", port).start()
    try:
        sock = socket.create_connection(("127.0.0.1", port))
        sock.settimeout(1)
        t0 = time.time()
        closed = False
        for ch in b"POST /mcp HTTP/1.1\r\nHost: 127.0.0.1\r\nX-Slow: " + b"a" * 40:
            try:
                sock.send(bytes([ch]))
                if sock.recv(1, socket.MSG_PEEK) == b"":
                    closed = True
                    break
            except socket.timeout:
                pass
            except OSError:
                closed = True
                break
            if time.time() - t0 > 20:
                break
        el = time.time() - t0
        check("Q6 trickling client is cut off (header deadline 10 s)", closed and el < 15, f"{el:.1f}s")
        check("Q6 server still answers", s.ping_ms() < 1000)
    finally:
        s.kill()


def t_q7_fuzz(exe, work, port):
    import random
    s = Server(exe, work, "q7", port).start()
    try:
        rnd = random.Random(7)
        payloads = [b"", b"{", b"[]", b"null", b'{"jsonrpc":"2.0","id":1,"method":', b'{"method":5,"id":1}',
                    b'{"jsonrpc":"2.0","id":1,"method":"tools/call","params":"x"}',
                    b'{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"read","arguments":[1]}}',
                    b'{"jsonrpc":"2.0","id":{"a":1},"method":"ping"}', "\"\udcff\"".encode("utf-8", "surrogatepass")]
        payloads += [bytes(rnd.getrandbits(8) for _ in range(rnd.randint(1, 3000))) for _ in range(150)]
        for p in payloads:
            try:
                req = urllib.request.Request(s.base + "/mcp", data=p, headers={"Content-Type": "application/json", "Accept": ACCEPT})
                urllib.request.urlopen(req, timeout=5).read()
            except urllib.error.HTTPError:
                pass
        for raw in [b"GARBAGE\r\n\r\n", b"POST /mcp HTTP/1.1\r\nContent-Length: 99999999999\r\n\r\n",
                    b"POST /mcp HTTP/1.1\r\nHost: x\r\n" + b"X: " + b"a" * 70000 + b"\r\n\r\n",
                    b"POST /mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\nzz\r\n"]:
            c = socket.create_connection(("127.0.0.1", port))
            c.settimeout(5)
            try:
                c.sendall(raw)
                c.recv(1000)
            except OSError:
                pass
            c.close()
        check("Q7 malformed requests: no crash", s.proc.poll() is None and s.ping_ms() < 1000)
        # The 413 comes before the body is read; send only the headers.
        c = socket.create_connection(("127.0.0.1", port))
        c.settimeout(5)
        c.sendall(b"POST /mcp HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Type: application/json\r\nAccept: " + ACCEPT.encode() +
                  b"\r\nContent-Length: " + str(11 * 1024 * 1024).encode() + b"\r\n\r\n")
        reply = c.recv(200)
        c.close()
        check("Q7 oversized body gets 413", b" 413 " in reply.split(b"\r\n")[0], reply.split(b"\r\n")[0].decode(errors="replace"))
    finally:
        s.kill()


def lock_exclusive(path):
    k = ctypes.windll.kernel32
    k.CreateFileW.restype = ctypes.c_void_p
    h = k.CreateFileW(path, 0x80000000 | 0x40000000, 0, None, 3, 0x80, None)
    return h


def t_f_files(exe, work, port):
    s = Server(exe, work, "f", port).start()
    try:
        p = os.path.join(s.root, "locked.txt")
        open(p, "w").write("x")
        h = lock_exclusive(p)
        r1 = s.call("read", {"workspaceId": "default", "path": "locked.txt"})
        r2 = s.call("write", {"workspaceId": "default", "path": "locked.txt", "content": "y"})
        r3 = s.call("move", {"workspaceId": "default", "sourcePath": "locked.txt", "targetPath": "l2.txt"})
        ctypes.windll.kernel32.CloseHandle(ctypes.c_void_p(h))
        ok = all(e and "used by another process" in t for t, e in (r1, r2, r3))
        check("F2 locked file: clean errors", ok, " | ".join(t.rsplit(": ", 1)[-1][:60] for t, _ in (r1, r2, r3)))

        p = os.path.join(s.root, "denied.txt")
        open(p, "w").write("secret")
        user = os.environ.get("USERNAME")
        subprocess.run(["icacls", p, "/deny", f"{user}:(R,W)"], capture_output=True)
        r1 = s.call("read", {"workspaceId": "default", "path": "denied.txt"})
        r2 = s.call("write", {"workspaceId": "default", "path": "denied.txt", "content": "y"})
        subprocess.run(["icacls", p, "/remove:d", user], capture_output=True)
        check("F3 permission denied: clean errors", all(e and "Access is denied" in t for t, e in (r1, r2)), " | ".join(t[:70] for t, _ in (r1, r2)))

        deep = "/".join(["d" * 40] * 8) + "/file.txt"   # > 300 characters
        t1, e1 = s.call("write", {"workspaceId": "default", "path": deep, "content": "long\r\n"})
        t2, e2 = s.call("read", {"workspaceId": "default", "path": deep})
        t3, e3 = s.call("edit", {"workspaceId": "default", "path": deep, "edits": [{"oldText": "long", "newText": "LONG"}]})
        t4, e4 = s.call("move", {"workspaceId": "default", "sourcePath": deep, "targetPath": deep + ".moved"})
        t5, e5 = s.call("ls", {"workspaceId": "default", "path": os.path.dirname(deep)})
        check("F4 long paths: write/read/edit/move/ls", not any((e1, e2, e3, e4, e5)) and t2 == "long" and "file.txt.moved" in t5,
              " | ".join(x[:50] for x in (t1, t2, t3, t4, t5) if x))

        name = "bad\udc80name.txt"
        try:
            open(os.path.join(s.root, name), "w").write("q")
            made = True
        except Exception:
            made = False
        t1, e1 = s.call("ls", {"workspaceId": "default", "path": "."})
        t2, e2 = s.call("glob", {"workspaceId": "default", "pattern": "bad*"})
        open(os.path.join(s.root, "bytes.bin.txt"), "wb").write(b"ok \xff\xfe\x80 end\n")
        t3, e3 = s.call("bash", {"workspaceId": "default", "command": "cmd /c type bytes.bin.txt"})
        t4, e4 = s.call("read", {"workspaceId": "default", "path": "bytes.bin.txt"})
        check("F5 non-UTF-8 names and output: valid JSON, replacement chars", made and "bad�name.txt" in t1 and "bad�name.txt" in t2 and "�" in t3 and "�" in t4,
              ascii((t2, t3[:30], t4))[:160])

        open(os.path.join(s.root, "crlf.txt"), "wb").write(b"a\r\nb\r\nc\r\n")
        s.call("edit", {"workspaceId": "default", "path": "crlf.txt", "edits": [{"oldText": "b", "newText": "B"}]})
        data = open(os.path.join(s.root, "crlf.txt"), "rb").read()
        t, _ = s.call("read", {"workspaceId": "default", "path": "crlf.txt"})
        check("F6 CRLF kept by edit, stripped by read", data == b"a\r\nB\r\nc\r\n" and t == "a\nB\nc", ascii(data))
    finally:
        s.kill()


def t_c_config(exe, work, port):
    s = Server(exe, work, "c1", port, toml_extra="[access]\nmode = \"everything\"\n")
    s.start(wait=False)
    s.proc.wait(10)
    out = s.output()
    check("C1 broken config: no start, message with line number", s.proc.returncode == 1 and "devspace.toml line" in out and "mode must be" in out,
          out.strip().splitlines()[1].strip() if out.strip() else "")
    s2 = Server(exe, work, "c1b", port, toml_extra="[server\n")
    s2.start(wait=False)
    s2.proc.wait(10)
    out = s2.output()
    check("C1 TOML syntax error: line number", s2.proc.returncode == 1 and "devspace.toml line" in out)

    blocker = socket.socket()
    blocker.bind(("127.0.0.1", port))
    blocker.listen(1)
    s3 = Server(exe, work, "c3", port)
    s3.start(wait=False)
    s3.proc.wait(10)
    blocker.close()
    check("C3 port used by another program", s3.proc.returncode == 1 and "used by another program" in s3.output(), s3.output().strip()[-120:])

    a = Server(exe, work, "c4a", port).start()
    b = Server(exe, work, "c4b", port)
    b.start(wait=False)
    b.proc.wait(10)
    check("C4 second instance says DevSpace is already running", b.proc.returncode == 1 and "already running" in b.output(), b.output().strip()[-120:])
    a.kill()


def t_x_crash(exe, work, port):
    s = Server(exe, work, "x1", port, env={"DEVSPACE_TEST_PANIC": "1"}).start()
    text, _ = s.call("bash", {"workspaceId": "default", "background": True, "command": "Start-Sleep 120"})
    time.sleep(1)
    kids = children(s.proc.pid)
    try:
        urllib.request.urlopen(s.base + "/debug/panic", timeout=5)
    except Exception:
        pass
    s.proc.wait(20)
    logs = os.path.join(s.dir, "state", "logs")
    crash = [f for f in os.listdir(logs) if f.startswith("crash-")] if os.path.isdir(logs) else []
    time.sleep(1)
    check("X1 panic writes a crash log and exits", s.proc.returncode != 0 and crash, ",".join(crash))
    check("X1/R0.3 background jobs die with the process", kids and not alive(kids), f"children={len(kids)}")
    check("X3 console says where the crash log is", "Details were saved to" in s.output())


def t_survivor(exe, work, port):
    s = Server(exe, work, "surv", port).start()
    text, _ = s.call("bash", {"workspaceId": "default", "background": True, "survive": True,
                              "command": "'started'; Start-Sleep 120"})
    jid = text.split("Started background job ")[1][:6]
    normal, _ = s.call("bash", {"workspaceId": "default", "background": True, "command": "Start-Sleep 120"})
    time.sleep(1)
    kids = children(s.proc.pid)
    s.kill()   # abrupt end: kill-on-close jobs die, the survivor stays
    time.sleep(2)
    left = alive(kids)
    check("D2 normal job dies with DevSpace, survivor keeps running", 0 < len(left) < len(kids), f"{len(left)} of {len(kids)} left")
    s2 = Server(exe, work, "surv", port, keep_dir=True).start()
    try:
        lst, _ = s2.call("bash_jobs", {"action": "list"})
        out, _ = s2.call("bash_jobs", {"action": "output", "jobId": jid})
        check("D2 next run lists the survivor and its output", jid in lst and "previous DevSpace run" in lst and "started" in out, lst[:90])
        st, _ = s2.call("bash_jobs", {"action": "stop", "jobId": jid})
        time.sleep(2)
        check("D2 survivor can be stopped after restart", not alive(left), st)
    finally:
        s2.kill()
        for p in alive(left):
            subprocess.run(["taskkill", "/PID", str(p), "/T", "/F"], capture_output=True)


def t_tunnel(exe, work, port):
    fake = os.path.join(os.path.dirname(exe), "fake-ngrok.exe")
    if not os.path.exists(fake):
        check("tunnel tests (fake-ngrok.exe missing: zig build fakes)", False)
        return
    def tunnel_server(name, mode, domain="unit.ngrok-free.app", extra=""):
        toml = f"[tunnel.ngrok]\ndomain = '{domain}'\npath = '{fake}'\n{extra}"
        s = Server(exe, work, name, port, toml_extra=toml, env={"FAKE_NGROK_MODE": mode})
        s.secret = "resiliencesecret0123456789"
        with open(os.path.join(s.dir, "devspace.toml"), encoding="utf-8") as f:
            text = f.read().replace("secret_path = ''", f"secret_path = '{s.secret}'")
        with open(os.path.join(s.dir, "devspace.toml"), "w", encoding="utf-8") as f:
            f.write(text)
        return s.start()

    def wait_for(s, text, secs):
        end = time.time() + secs
        while time.time() < end:
            if text in s.output():
                return True
            time.sleep(0.2)
        return False

    s = tunnel_server("tun-ok", "ok")
    try:
        online = wait_for(s, "https://unit.ngrok-free.app/mcp/" + s.secret, 10)
        check("ngrok: public address from the local API, with the secret path", online)
        log = open(os.path.join(s.dir, "state", "logs", "devspace.log"), encoding="utf-8", errors="replace").read()
        check("ngrok: authtoken masked in the log", "2fakeSECRETtoken" not in log and "authtoken=" in log)
        check("ngrok: provider output stays out of the console by default (L5)", "lvl=info" not in s.output())

        def post(path, headers):
            req = urllib.request.Request(s.base + path, data=b'{"jsonrpc":"2.0","id":1,"method":"ping"}',
                                         headers=dict({"Content-Type": "application/json", "Accept": ACCEPT}, **headers))
            try:
                return urllib.request.urlopen(req, timeout=5).status
            except urllib.error.HTTPError as e:
                return e.code
        remote = {"X-Forwarded-For": "203.0.113.5", "Host": "unit.ngrok-free.app"}
        codes = (post("/mcp", remote), post("/mcp/" + s.secret, remote), post("/mcp/wrong" + s.secret, remote), post("/mcp", {}))
        check("D1 secret path: remote /mcp 404, secret 200, wrong secret 404, local /mcp 200", codes == (404, 200, 404, 200), str(codes))
        kids = children(s.proc.pid)
    finally:
        s.kill()
    time.sleep(1)
    check("ngrok dies with DevSpace (R0.3)", kids and not alive(kids))

    for mode, expect in (("limit", "another ngrok agent"), ("auth", "add-authtoken"), ("domain", "static domain")):
        s = tunnel_server("tun-" + mode, mode, extra="")
        try:
            got = wait_for(s, expect, 10)
            check(f"N7 ngrok {mode}: plain explanation", got, s.output().strip().splitlines()[-1][-110:])
            if mode == "limit":
                check("N7 account problems retried slowly (60 s)", "60s" in s.output())
        finally:
            s.kill()

    s = tunnel_server("tun-die", "die")
    try:
        first = wait_for(s, "unit.ngrok-free.app", 10)
        time.sleep(10)
        restarted = s.output().count("https://unit.ngrok-free.app/mcp/") >= 2
        check("N6 (simple) ngrok exits: restarted with backoff, address shown again", first and restarted, f"{s.output().count('https://unit.ngrok-free.app/mcp/')} times")
    finally:
        s.kill()

    s = Server(exe, work, "tun-missing", port, toml_extra="[tunnel.ngrok]\npath = 'C:\\nope\\ngrok.exe'\n")
    s.start()
    try:
        time.sleep(1.5)
        check("ngrok missing: says so, server keeps working locally", s.ping_ms() < 1000 and "ngrok not found" in s.output())
    finally:
        s.kill()


TESTS = {"q1": t_q1_disconnect, "q2": t_q2_huge, "q3": t_q3_parallel, "q4": t_q4_timeout, "q5": t_q5_jobs,
         "q6": t_q6_slowloris, "q7": t_q7_fuzz, "f": t_f_files, "c": t_c_config, "x": t_x_crash, "surv": t_survivor,
         "tunnel": t_tunnel}


def main():
    exe, work = sys.argv[1], sys.argv[2]
    only = None
    base = 17690
    args = sys.argv[3:]
    while args:
        if args[0] == "--only":
            only = set(args[1].split(","))
            args = args[2:]
        elif args[0] == "--port-base":
            base = int(args[1])
            args = args[2:]
        else:
            sys.exit("unknown argument " + args[0])
    os.makedirs(work, exist_ok=True)
    for i, (name, fn) in enumerate(TESTS.items()):
        if only and name not in only:
            continue
        try:
            fn(exe, work, base + i)
        except Exception as e:
            check(f"{name} (test crashed)", False, repr(e)[:200])
    failed = [r for r in RESULTS if not r[1]]
    print(f"\n{len(RESULTS) - len(failed)} passed, {len(failed)} failed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
