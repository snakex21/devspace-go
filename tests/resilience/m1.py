"""M1 fault-injection tests (docs/RESILIENCE.md). Windows, Linux, macOS.

usage: python m1.py DEVSPACE_EXE WORK_DIR [--only NAME[,NAME]] [--port-base N]

Each test starts its own devspace(.exe) copy in WORK_DIR/<test> on a test
port (default 17690+) and kills only the processes it started. Nothing
here starts a real tunnel: tunnel tests use the fake programs built by
`zig build fakes`, copied into the test's own tools folder.
"""
import ctypes
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import threading
import time
import urllib.request

ACCEPT = "application/json, text/event-stream"
RESULTS = []
WIN = os.name == "nt"
MAC = sys.platform == "darwin"
EXE = ".exe" if WIN else ""
CREATE_NO_WINDOW = 0x08000000 if WIN else 0


def sh(win, posix):
    """The bash tool's command: PowerShell on Windows, bash/sh elsewhere."""
    return win if WIN else posix


def skip(name, why):
    print(f"SKIP  {name}  {why}", flush=True)


def posix_procs():
    """(pid, ppid, state, name) of every process, from ps."""
    out = subprocess.run(["ps", "-A", "-o", "pid=,ppid=,stat=,comm="], capture_output=True, text=True, timeout=60).stdout
    rows = []
    for line in out.splitlines():
        parts = line.split(None, 3)
        if len(parts) == 4:
            rows.append((int(parts[0]), int(parts[1]), parts[2], os.path.basename(parts[3].strip())))
    return rows


def ps(cmd):
    r = subprocess.run(["powershell", "-NoProfile", "-NonInteractive", "-Command", cmd],
                       capture_output=True, text=True, timeout=60)
    return r.stdout.strip()


def children(pid):
    """All descendants of pid (PIDs)."""
    if not WIN:
        parent = {}
        for p, pp, st, name in posix_procs():
            # DevSpace's guardian (a fork of itself) is not a process it started.
            if pp == pid and name.startswith("devspace"):
                continue
            if not st.startswith("Z"):
                parent[p] = pp
        found, frontier = set(), {pid}
        while frontier:
            nxt = {c for c, p in parent.items() if p in frontier and c not in found and c != pid}
            found |= nxt
            frontier = nxt
        return found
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
    if not WIN:
        return {p for p, _, st, _ in posix_procs() if p in pids and not st.startswith("Z")}
    out = ps("Get-Process -Id %s -ErrorAction SilentlyContinue | ForEach-Object { $_.Id }" % ",".join(map(str, pids)))
    return {int(x) for x in out.split()}


def rss_mb(pid):
    if not WIN:
        v = subprocess.run(["ps", "-o", "rss=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()
        return int(v) / 1e3 if v else -1
    v = ps(f"(Get-Process -Id {pid}).WorkingSet64")
    return int(v) / 1e6 if v else -1


class Server:
    def __init__(self, exe, work, name, port, toml_extra="", env=None, keep_dir=False):
        self.dir = os.path.join(work, name)
        if not keep_dir and os.path.isdir(self.dir):
            shutil.rmtree(self.dir, ignore_errors=True)
        os.makedirs(os.path.join(self.dir, "root"), exist_ok=True)
        self.exe = os.path.join(self.dir, "devspace" + EXE)
        shutil.copy(exe, self.exe)
        pdb = os.path.splitext(exe)[0] + ".pdb"
        if os.path.exists(pdb):
            shutil.copy(pdb, os.path.splitext(self.exe)[0] + ".pdb")
        self.port = port
        self.base = f"http://127.0.0.1:{port}"
        self.root = os.path.join(self.dir, "root")
        if not keep_dir or not os.path.exists(os.path.join(self.dir, "devspace.toml")):
            with open(os.path.join(self.dir, "devspace.toml"), "w", encoding="utf-8") as f:
                # Never a real tunnel: provider off unless a tunnel test set
                # up the fake programs (see tunnel_server).
                tunnel = "" if "[tunnel" in toml_extra else "[tunnel]\nprovider = 'off'\n"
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
            "name": "bash", "arguments": {"workspaceId": "default", "command": sh("Start-Sleep 60", "sleep 60"), "timeout": 120}}}).encode()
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
        text, err = s.call("bash", {"workspaceId": "default", "command": sh("$s='x'*1MB; 1..50 | % { [Console]::Out.Write($s) }", "head -c 52428800 /dev/zero | tr '\\0' x"), "timeout": 120})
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
            t, e = s.call("bash", {"workspaceId": "default", "command": sh("Start-Sleep 5; 'ok'", "sleep 5; echo ok")})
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
        text, err = s.call("bash", {"workspaceId": "default", "command": sh("Start-Sleep 30", "sleep 30"), "timeout": 1})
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
                                    "command": sh("$l='z'*1000; while($true){ [Console]::Out.WriteLine($l) }", "yes $(head -c 1000 /dev/zero | tr '\\0' z)")})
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
        text, _ = s.call("bash", {"workspaceId": "default", "background": True, "command": sh("Start-Sleep 2; 'done'; exit 4", "sleep 2; echo done; exit 4")})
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


PING = b'{"jsonrpc":"2.0","id":1,"method":"ping"}'


def ka_ping(c, timeout=5):
    """One keep-alive POST ping on an open socket: the status code, or 0
    when the connection was closed before an answer."""
    c.settimeout(timeout)
    try:
        c.sendall(b"POST /mcp HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Type: application/json\r\nAccept: " +
                  ACCEPT.encode() + b"\r\nContent-Length: " + str(len(PING)).encode() + b"\r\n\r\n" + PING)
        data = b""
        while b"\r\n\r\n" not in data:
            chunk = c.recv(4096)
            if not chunk:
                return 0
            data += chunk
        head, body = data.split(b"\r\n\r\n", 1)
        m = re.search(rb"(?i)content-length:\s*(\d+)", head)
        need = int(m.group(1)) if m else 0
        while len(body) < need:
            chunk = c.recv(4096)
            if not chunk:
                break
            body += chunk
        return int(head.split(b" ")[1])
    except OSError:
        return 0


def closed_soon(c, secs):
    c.settimeout(secs)
    try:
        return c.recv(1) == b""
    except socket.timeout:
        return False
    except OSError:
        return True


def t_busy(exe, work, port):
    """All 64 connection slots held by idle keep-alive clients (an AI app
    through a tunnel): a new request still gets an answer at once, the
    connection idle longest gives up its slot, a request in flight never."""
    s = Server(exe, work, "busy", port).start()
    socks = []
    try:
        # The call in flight runs until the test says so (a flag file): on
        # Linux and macOS each keep-alive ping takes ~200 ms, so filling the
        # slots takes longer than any fixed sleep would safely cover.
        flag = os.path.join(s.root, "busy-done.flag")
        wait = sh(f"while (-not (Test-Path '{flag}')) {{ Start-Sleep -Milliseconds 200 }}; 'slow-ok'",
                  f"while [ ! -f '{flag}' ]; do sleep 0.2; done; echo slow-ok")
        slow = []
        th = threading.Thread(target=lambda: slow.append(s.call("bash", {"workspaceId": "default", "command": wait, "timeout": 120})))
        th.start()
        time.sleep(0.5)
        codes = []
        for _ in range(63):  # + the slow call = 64 slots
            c = socket.create_connection(("127.0.0.1", port), timeout=5)
            codes.append(ka_ping(c))
            socks.append(c)
        check("busy: 63 keep-alive clients + 1 call in flight fill all 64 slots", codes.count(200) == 63 and th.is_alive(), f"{codes.count(200)}/63")
        time.sleep(1.3)  # idle long enough to give up a slot
        c = socket.create_connection(("127.0.0.1", port), timeout=5)
        t0 = time.time()
        code = ka_ping(c)
        ms = (time.time() - t0) * 1000
        check("busy: a new request with every slot idle-held gets 200 within 1 s", code == 200 and ms < 1000, f"HTTP {code}, {ms:.0f} ms")
        oldest = closed_soon(socks[0], 1.0)
        check("busy: the client idle longest is closed (within 1 s)", oldest)
        more = []
        for _ in range(40):
            n = socket.create_connection(("127.0.0.1", port), timeout=5)
            t0 = time.time()
            more.append((ka_ping(n), (time.time() - t0) * 1000))
            socks.append(n)  # stays open: every one of them needs an eviction
        worst = max(m for _, m in more)
        check("busy: 40 more new requests: all 200, each within 1 s", all(cd == 200 for cd, _ in more) and worst < 1000,
              f"{sum(cd == 200 for cd, _ in more)}/40, worst {worst:.0f} ms")
        running = th.is_alive()
        open(flag, "w").close()
        th.join(30)
        text = slow[0][0] if slow else ""
        check("busy: the request in flight is never evicted (still running after all the evictions, then answered)",
              running and "slow-ok" in text, text[:60])
        c.close()
    finally:
        for c in socks:
            c.close()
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
        if WIN:
            p = os.path.join(s.root, "locked.txt")
            open(p, "w").write("x")
            h = lock_exclusive(p)
            r1 = s.call("read", {"workspaceId": "default", "path": "locked.txt"})
            r2 = s.call("write", {"workspaceId": "default", "path": "locked.txt", "content": "y"})
            r3 = s.call("move", {"workspaceId": "default", "sourcePath": "locked.txt", "targetPath": "l2.txt"})
            ctypes.windll.kernel32.CloseHandle(ctypes.c_void_p(h))
            ok = all(e and "used by another process" in t for t, e in (r1, r2, r3))
            check("F2 locked file: clean errors", ok, " | ".join(t.rsplit(": ", 1)[-1][:60] for t, _ in (r1, r2, r3)))
        else:
            skip("F2 locked file", "Linux and macOS have no mandatory file locks")

        p = os.path.join(s.root, "denied.txt")
        open(p, "w").write("secret")
        if WIN:
            user = os.environ.get("USERNAME")
            subprocess.run(["icacls", p, "/deny", f"{user}:(R,W)"], capture_output=True)
        else:
            os.chmod(p, 0)
        r1 = s.call("read", {"workspaceId": "default", "path": "denied.txt"})
        r2 = s.call("write", {"workspaceId": "default", "path": "denied.txt", "content": "y"})
        if WIN:
            subprocess.run(["icacls", p, "/remove:d", user], capture_output=True)
        else:
            os.chmod(p, 0o644)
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
        if MAC and not made:
            # APFS refuses names that are not UTF-8; only the output part applies.
            made = True
            open(os.path.join(s.root, "bad\ufffdname.txt"), "w").write("q")
        t1, e1 = s.call("ls", {"workspaceId": "default", "path": "."})
        t2, e2 = s.call("glob", {"workspaceId": "default", "pattern": "bad*"})
        open(os.path.join(s.root, "bytes.bin.txt"), "wb").write(b"ok \xff\xfe\x80 end\n")
        t3, e3 = s.call("bash", {"workspaceId": "default", "command": sh("cmd /c type bytes.bin.txt", "cat bytes.bin.txt")})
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
    text, _ = s.call("bash", {"workspaceId": "default", "background": True, "command": sh("Start-Sleep 120", "sleep 120")})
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
                              "command": sh("'started'; Start-Sleep 120", "echo started; sleep 120")})
    jid = text.split("Started background job ")[1][:6]
    normal, _ = s.call("bash", {"workspaceId": "default", "background": True, "command": sh("Start-Sleep 120", "sleep 120")})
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
            if WIN:
                subprocess.run(["taskkill", "/PID", str(p), "/T", "/F"], capture_output=True)
            else:
                try:
                    os.kill(p, 9)
                except OSError:
                    pass


SECRET = "resiliencesecret0123456789"


def tunnel_server(exe, work, name, port, toml="", env=None, programs=("ngrok", "cloudflared", "ssh"), start=True):
    r"""A server whose tools\ folder holds fake tunnel programs only, so the
    chain can never reach a real one (ssh.exe is on PATH in Windows)."""
    bindir = os.path.dirname(exe)
    fakes = {"ngrok": "fake-ngrok" + EXE, "cloudflared": "fake-cloudflared" + EXE, "ssh": "fake-cloudflared" + EXE}
    for f in set(fakes.values()):
        if not os.path.exists(os.path.join(bindir, f)):
            raise RuntimeError(f"{f} missing: zig build fakes")
    if "[tunnel]" not in toml:
        toml = "[tunnel]\nprovider = 'auto'\n" + toml
    s = Server(exe, work, name, port, toml_extra=toml,
               env=dict({"DEVSPACE_TEST_PROBE": "ok", "DEVSPACE_TEST_READY_MS": "3000"}, **(env or {})))
    tools = os.path.join(s.dir, "tools")
    os.makedirs(tools, exist_ok=True)
    for p in programs:
        shutil.copy(os.path.join(bindir, fakes[p]), os.path.join(tools, p + EXE))
    if "ssh" not in programs:
        # Keep the real ssh out of reach: PATH without OpenSSH (POSIX: a
        # folder with nothing in it; DevSpace runs /bin/sh by its full path).
        if WIN:
            s.env["PATH"] = os.environ.get("SystemRoot", r"C:\Windows")
        else:
            empty = os.path.join(s.dir, "empty-path")
            os.makedirs(empty, exist_ok=True)
            s.env["PATH"] = empty
    path = os.path.join(s.dir, "devspace.toml")
    with open(path, encoding="utf-8") as f:
        text = f.read().replace("secret_path = ''", f"secret_path = '{SECRET}'")
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    return s.start() if start else s


def tunnel_programs(pid):
    """Tunnel programs (fake ngrok/cloudflared/ssh) under pid, without the
    console hosts Windows adds for console programs."""
    kids = children(pid)
    if not WIN:
        return [p for p, _, st, name in posix_procs() if p in kids and name in ("ngrok", "cloudflared", "ssh")]
    out = ps("Get-CimInstance Win32_Process | ForEach-Object { \"$($_.ProcessId) $($_.Name)\" }")
    return [int(l.split()[0]) for l in out.splitlines()
            if int(l.split()[0]) in kids and l.split()[1].lower() in ("ngrok.exe", "cloudflared.exe", "ssh.exe")]


def wait_for(s, text, secs):
    end = time.time() + secs
    while time.time() < end:
        if text in s.output():
            return True
        time.sleep(0.2)
    return False


def last_lines(s, n=3):
    return " | ".join(l.strip()[-90:] for l in s.output().strip().splitlines()[-n:])


def t_tunnel(exe, work, port):
    NG = "[tunnel.ngrok]\ndomain = 'unit-test.invalid'\n"

    # ngrok works: the box shows the address with the secret path.
    s = tunnel_server(exe, work, "tun-ok", port, NG)
    try:
        online = wait_for(s, "https://unit-test.invalid/mcp/" + SECRET, 15)
        check("ngrok: address from the local API, with the secret path, in the box", online and "TUNNEL ACTIVE" in s.output(), last_lines(s))
        log = open(os.path.join(s.dir, "state", "logs", "devspace.log"), encoding="utf-8", errors="replace").read()
        check("ngrok: authtoken masked in the log", "2fakeSECRETtoken" not in log and "authtoken=" in log)
        check("provider output stays out of the console (L5)", "lvl=info" not in s.output())

        def post(path, headers):
            req = urllib.request.Request(s.base + path, data=b'{"jsonrpc":"2.0","id":1,"method":"ping"}',
                                         headers=dict({"Content-Type": "application/json", "Accept": ACCEPT}, **headers))
            try:
                return urllib.request.urlopen(req, timeout=5).status
            except urllib.error.HTTPError as e:
                return e.code
        remote = {"X-Forwarded-For": "203.0.113.5", "Host": "unit-test.invalid"}
        codes = (post("/mcp", remote), post("/mcp/" + SECRET, remote), post("/mcp/wrong" + SECRET, remote), post("/mcp", {}))
        check("D1 secret path: remote /mcp 404, secret 200, wrong secret 404, local /mcp 200", codes == (404, 200, 404, 200), str(codes))
        kids = children(s.proc.pid)
    finally:
        s.kill()
    time.sleep(1)
    check("tunnel program dies with DevSpace (R0.3)", kids and not alive(kids))

    # ngrok missing: say so, switch to cloudflared (the user's case).
    s = tunnel_server(exe, work, "tun-fallback", port, NG, programs=("cloudflared", "ssh"))
    try:
        ok = wait_for(s, "https://fake-quick-tunnel-test.trycloudflare.com/mcp/" + SECRET, 15)
        out = s.output()
        check("chain: ngrok missing -> explained -> cloudflared quick tunnel online",
              ok and "ngrok not found" in out and "Switching to cloudflared." in out and "attempt 1 of 2" in out, last_lines(s, 4))
    finally:
        s.kill()

    # Quick tunnels refused (as on 2026-12-15): two attempts, reason, pinggy.
    s = tunnel_server(exe, work, "tun-refused", port, "", env={"FAKE_TUNNEL_MODE": "refused"})
    try:
        ok = wait_for(s, "pinggy.link/mcp/" + SECRET, 20)
        out = s.output()
        check("N2 quick tunnel refused: 'Cloudflare did not assign an address' twice, then pinggy",
              ok and out.count("Cloudflare did not assign an address") == 2 and "Switching to pinggy." in out, last_lines(s, 4))
    finally:
        s.kill()

    # Everything fails: plain line with the next try, server stays local.
    s = tunnel_server(exe, work, "tun-allfail", port, NG, env={"FAKE_NGROK_MODE": "auth", "FAKE_TUNNEL_MODE": "offline", "FAKE_SSH_MODE": "refused"})
    try:
        ok = wait_for(s, "No tunnel works right now", 20)
        out = s.output()
        check("N1/N7 all fail: ngrok auth, offline, pinggy closed explained; 'Next try in'",
              ok and "add-authtoken" in out and "no internet connection" in out and "pinggy server closed" in out, last_lines(s, 2))
        check("server keeps working locally while no tunnel works", s.ping_ms() < 1000)
    finally:
        s.kill()

    # The new name is not in DNS: it waits in the background (cloudflared#1835),
    # the chain goes on, no box for an address that does not work.
    s = tunnel_server(exe, work, "tun-dns", port, "", env={"DEVSPACE_TEST_PROBE": "dns", "DEVSPACE_TEST_READY_MS": "2000"}, programs=("cloudflared",))
    try:
        ok = wait_for(s, "Cloudflare is delaying addresses", 20) and wait_for(s, "No tunnel works right now", 20)
        waiting = tunnel_programs(s.proc.pid)
        check("N3 address not in DNS: waits in the background, chain goes on, no box",
              ok and "TUNNEL ACTIVE" not in s.output() and len(waiting) == 2, last_lines(s, 2))
    finally:
        s.kill()
    time.sleep(1)
    check("R0.3 tunnels waiting in the background die with DevSpace", waiting and not alive(waiting))

    # The check fails for another reason: warn, keep the tunnel, show the box.
    s = tunnel_server(exe, work, "tun-check", port, "", env={"DEVSPACE_TEST_PROBE": "fail", "DEVSPACE_TEST_READY_MS": "1500"}, programs=("cloudflared",))
    try:
        ok = wait_for(s, "TUNNEL ACTIVE", 15)
        check("check failed (not DNS): warning, the tunnel stays, box shown", ok and "does not answer yet" in s.output(), last_lines(s, 2))
    finally:
        s.kill()

    # Permanent address (named tunnel): token only in the environment, masked.
    token = "eyJhIjoiZmFrZS1hY2NvdW50IiwidCI6ImZha2UtdHVubmVsIiwicyI6ImZha2Utc2VjcmV0In0"
    s = tunnel_server(exe, work, "tun-named", port, "", programs=("cloudflared",), start=False)
    with open(os.path.join(s.dir, "cloudflare-tunnel.json"), "w") as f:
        json.dump({"hostname": "https://Named.DevSpace.invalid/", "token": token}, f)
    s.start()
    try:
        ok = wait_for(s, "https://named.devspace.invalid/mcp/" + SECRET, 15)
        log = open(os.path.join(s.dir, "state", "logs", "devspace.log"), encoding="utf-8", errors="replace").read()
        check("named tunnel first in the chain, permanent line, token never shown or logged",
              ok and "permanent" in s.output() and token not in s.output() and token not in log and "[token hidden]" in log, last_lines(s, 2))
        if WIN:
            cmdlines = subprocess.run(["powershell", "-NoProfile", "-Command",
                                       f"(Get-CimInstance Win32_Process -Filter \"ParentProcessId={s.proc.pid}\").CommandLine"],
                                      capture_output=True, text=True).stdout
        else:
            rows = subprocess.run(["ps", "-A", "-o", "ppid=,args="], capture_output=True, text=True).stdout.splitlines()
            cmdlines = "\n".join(l.split(None, 1)[1] for l in rows if l.split(None, 1)[0] == str(s.proc.pid) and len(l.split(None, 1)) > 1)
        check("named tunnel token not on the command line", token not in cmdlines and "tunnel --no-autoupdate run" in cmdlines)
    finally:
        s.kill()

    # The permanent address does not answer: explained, the chain goes on.
    s = tunnel_server(exe, work, "tun-named-bad", port, "", env={"DEVSPACE_TEST_PROBE": "fail", "DEVSPACE_TEST_READY_MS": "1500"}, programs=("cloudflared",), start=False)
    with open(os.path.join(s.dir, "cloudflare-tunnel.json"), "w") as f:
        json.dump({"hostname": "named.devspace.invalid", "token": token}, f)
    s.start()
    try:
        ok = wait_for(s, "Switching to cloudflared.", 15)
        check("named address not answering: 'must point to 127.0.0.1:<tunnel port>', then quick tunnel",
              ok and f"must point to 127.0.0.1:{port + 1}" in s.output(), last_lines(s, 3))
    finally:
        s.kill()

    # The program exits later: restarted with backoff, the box again.
    s = tunnel_server(exe, work, "tun-die", port, "", env={"FAKE_TUNNEL_MODE": "die", "FAKE_TUNNEL_DIE_MS": "2500"}, programs=("cloudflared",))
    try:
        ok = wait_for(s, "The tunnel stopped. Restarting in", 15)
        again = ok and wait_for_count(s, "TUNNEL ACTIVE", 2, 20)
        check("N6 tunnel exits: 'stopped, restarting in Ns', then online again", again, last_lines(s, 3))
    finally:
        s.kill()

    # Cloudflare incident (cloudflared#1835): the name reaches DNS minutes
    # late. The quick tunnels wait in the background; pinggy fails; the late
    # Cloudflare address wins once it works, the other waiting one stops.
    late = {"DEVSPACE_TEST_PROBE": "late", "DEVSPACE_TEST_READY_MS": "1500", "DEVSPACE_TEST_LATE_MS": "7000",
            "DEVSPACE_TEST_PENDING_POLL_MS": "500"}
    s = tunnel_server(exe, work, "tun-late", port, "", env=dict(late, FAKE_SSH_MODE="refused"), programs=("cloudflared", "ssh"))
    try:
        said = wait_for(s, "Cloudflare is delaying addresses", 15)
        won = wait_for(s, "The Cloudflare address works now.", 25) and wait_for(s, "TUNNEL ACTIVE", 5)
        out = s.output()
        time.sleep(1)
        cf = tunnel_programs(s.proc.pid)
        check("N8 late DNS: one 'Cloudflare is delaying addresses' line, other providers tried, late address wins",
              said and won and out.count("Cloudflare is delaying addresses") == 1 and "pinggy server closed" in out, last_lines(s, 3))
        check("N8 late DNS: the other waiting tunnel is stopped (one tunnel program left)", len(cf) == 1, f"{len(cf)} children")
    finally:
        s.kill()

    # Another provider works first: it wins, the waiting quick tunnels stop.
    s = tunnel_server(exe, work, "tun-late2", port, "", env=dict(late, DEVSPACE_TEST_LATE_MS="600000"), programs=("cloudflared", "ssh"))
    try:
        won = wait_for(s, "pinggy.link/mcp/" + SECRET, 20)
        time.sleep(1)
        kids = tunnel_programs(s.proc.pid)
        check("N8 late DNS: pinggy answers first and wins; the waiting quick tunnels are stopped",
              won and len(kids) == 1 and "Cloudflare address works now" not in s.output(), f"{len(kids)} children; " + last_lines(s, 2))
    finally:
        s.kill()

    # Nothing else works and the name never comes: give up after the wait.
    s = tunnel_server(exe, work, "tun-late3", port, "",
                      env=dict(late, DEVSPACE_TEST_LATE_MS="600000", DEVSPACE_TEST_PENDING_MAX_MS="4000", FAKE_SSH_MODE="refused"),
                      programs=("cloudflared", "ssh"))
    try:
        time.sleep(14)
        log = open(os.path.join(s.dir, "state", "logs", "devspace.log"), encoding="utf-8", errors="replace").read()
        check("N8 late DNS: a name that never comes is dropped after the wait, server keeps working",
              "still not in DNS after the wait" in log and s.ping_ms() < 1000, last_lines(s, 2))
    finally:
        s.kill()

    # No tunnel program at all: local only, said once.
    s = tunnel_server(exe, work, "tun-none", port, "", programs=())
    try:
        ok = wait_for(s, "No tunnel program found", 10)
        check("no tunnel program: 'works locally only', server answers", ok and s.ping_ms() < 1000, last_lines(s, 2))
    finally:
        s.kill()

    # provider = 'ngrok': account problems explained, retried later.
    for mode, expect in (("limit", "another ngrok agent"), ("auth", "add-authtoken"), ("domain", "static domain")):
        s = tunnel_server(exe, work, "tun-" + mode, port, "[tunnel]\nprovider = 'ngrok'\n" + NG, env={"FAKE_NGROK_MODE": mode})
        try:
            got = wait_for(s, expect, 10) and wait_for(s, "Next try in", 10)
            check(f"N7 ngrok {mode}: plain explanation, next try", got, last_lines(s, 2))
        finally:
            s.kill()


def wait_for_count(s, text, n, secs):
    end = time.time() + secs
    while time.time() < end:
        if s.output().count(text) >= n:
            return True
        time.sleep(0.2)
    return False


def t_activity(exe, work, port):
    """One short line per tool call: no contents, no secret, 'off' hides it."""
    for mode in ("short", "off"):
        s = Server(exe, work, "act-" + mode, port, toml_extra=f"[logging]\nactivity = '{mode}'\n")
        path = os.path.join(s.dir, "devspace.toml")
        text = open(path, encoding="utf-8").read().replace("secret_path = ''", "secret_path = 'activitysecretvalue0123'")
        open(path, "w", encoding="utf-8").write(text)
        with open(os.path.join(s.root, "secret-notes.txt"), "w") as f:
            f.write("CONTENT-MARKER-42\n")
        s.start()
        try:
            s.call("read", {"workspaceId": "default", "path": "secret-notes.txt"})
            s.call("bash", {"workspaceId": "default", "command": sh("Write-Output", "echo") + " CONTENT-MARKER-43\nexit 2"})
            time.sleep(0.5)
            out = s.output()
            log = open(os.path.join(s.dir, "state", "logs", "devspace.log"), encoding="utf-8", errors="replace").read()
            acts = [l for l in out.splitlines() if "secret-notes.txt" in l or l.split("  ")[1:2] == ["bash"]]
            if mode == "short":
                check("activity: 'read <full path> ok <ms>' and 'bash <command on one line> exit 2'",
                      any("read  " in l and "secret-notes.txt  ok  " in l for l in out.splitlines())
                      and any(f"bash  {sh('Write-Output', 'echo')} CONTENT-MARKER-43 exit 2  exit 2  " in l for l in out.splitlines()), " | ".join(acts)[-200:])
                check("activity: no file contents, no secret path in console or log",
                      "CONTENT-MARKER-42" not in out and "CONTENT-MARKER-42" not in log and "activitysecretvalue0123" not in log)
            else:
                check("activity = 'off': no lines in the console, still in devspace.log",
                      "secret-notes.txt" not in out and "[activity] read" in log)
        finally:
            s.kill()


def t_m2(exe, work, port):
    """Tunnel order (tunnel.order), N2/N3 drop and reconnect, N5 health
    checks, the stall watchdog."""
    NG = "[tunnel.ngrok]\ndomain = 'unit-test.invalid'\n"
    quick_url = "https://fake-quick-tunnel-test.trycloudflare.com/mcp/" + SECRET

    # The user's order: quick tunnel before ngrok, both set up.
    s = tunnel_server(exe, work, "ord-quick-first", port, "[tunnel]\norder = ['cloudflare-quick', 'ngrok']\n" + NG)
    try:
        ok = wait_for(s, quick_url, 15)
        out = s.output()
        check("order: the first in tunnel.order is tried first (quick before ngrok)",
              ok and "Starting ngrok" not in out and out.index("Starting cloudflared") < out.index(quick_url), last_lines(s, 3))
    finally:
        s.kill()

    # Unticked providers are skipped: only pinggy; a permanent address that
    # is not set up is reported and skipped.
    s = tunnel_server(exe, work, "ord-pinggy", port, "[tunnel]\norder = ['cloudflare', 'pinggy']\n" + NG)
    try:
        ok = wait_for(s, "pinggy.link/mcp/" + SECRET, 15)
        out = s.output()
        check("order: unticked providers never start; an unset permanent address is skipped with a reason",
              ok and "Starting cloudflared" not in out and "Starting ngrok" not in out and "is not set up; skipping it" in out, last_lines(s, 3))
    finally:
        s.kill()

    # Empty order: no tunnel, a clear line, the server works locally.
    s = tunnel_server(exe, work, "ord-empty", port, "[tunnel]\norder = []\n" + NG)
    try:
        ok = wait_for(s, "No tunnel is ticked", 10)
        time.sleep(1)
        check("order = []: no tunnel program, a clear line, local server works",
              ok and not tunnel_programs(s.proc.pid) and s.ping_ms() < 1000, last_lines(s, 2))
    finally:
        s.kill()

    # N2/N3: the edge connection drops and comes back by itself; the process
    # is not restarted and the address stays.
    s = tunnel_server(exe, work, "n2-drop", port, "[tunnel]\nprovider = 'quick'\n",
                      env={"FAKE_TUNNEL_MODE": "drop", "FAKE_TUNNEL_DIE_MS": "2500"}, programs=("cloudflared",))
    try:
        ok = wait_for(s, quick_url, 15)
        before = tunnel_programs(s.proc.pid)
        back = wait_for(s, "Reconnected, the address is unchanged.", 15)
        out = s.output()
        check("N2/N3: drop lines -> 'reconnecting' -> 'reconnected', same process, no restart",
              ok and back and "Connection lost, reconnecting" in out and tunnel_programs(s.proc.pid) == before
              and out.count("TUNNEL ACTIVE") == 1, last_lines(s, 3))
    finally:
        s.kill()

    # N2/N4 (ngrok): after a network change ngrok rebuilds its session by
    # itself; DevSpace waits for it instead of restarting the process.
    s = tunnel_server(exe, work, "n2-ngrok-flap", port, NG,
                      env={"FAKE_NGROK_MODE": "flap", "FAKE_NGROK_DIE_MS": "2500"}, programs=("ngrok",))
    try:
        ok = wait_for(s, "https://unit-test.invalid/mcp/" + SECRET, 15)
        before = tunnel_programs(s.proc.pid)
        back = wait_for(s, "Reconnected, the address is unchanged.", 15)
        out = s.output()
        check("N2/N4 ngrok: session drop -> 'reconnecting' -> 'reconnected', same process, no restart",
              ok and back and "Connection lost, reconnecting" in out and tunnel_programs(s.proc.pid) == before
              and out.count("TUNNEL ACTIVE") == 1 and "Restarting in" not in out, last_lines(s, 3))
    finally:
        s.kill()

    # N5: the tunnel program runs but stops passing traffic: 3 failed checks,
    # restart, online again once traffic passes.
    fail = os.path.join(work, "n5-fail-flag")
    if os.path.exists(fail):
        os.remove(fail)
    s = tunnel_server(exe, work, "n5-hang", port, NG,
                      env={"DEVSPACE_TEST_HEALTH_MS": "1500", "DEVSPACE_TEST_HEALTH_RETRY_MS": "500", "DEVSPACE_TEST_PROBE_FAIL_FILE": fail},
                      programs=("ngrok",))
    try:
        ok = wait_for(s, "https://unit-test.invalid/mcp/" + SECRET, 15)
        first = tunnel_programs(s.proc.pid)
        open(fail, "w").close()
        restarted = wait_for(s, "stopped answering (3 failed checks in a row)", 15)
        os.remove(fail)
        again = wait_for_count(s, "TUNNEL ACTIVE", 2, 30)
        check("N5: 3 failed checks -> 'stopped answering' -> new tunnel process -> online again",
              ok and restarted and again and tunnel_programs(s.proc.pid) != first, last_lines(s, 3))
    finally:
        s.kill()
        if os.path.exists(fail):
            os.remove(fail)

    # Stall watchdog: a stage past its budget is logged, and its end.
    s = Server(exe, work, "stall", port, env={"DEVSPACE_TEST_STALL_MS": "1000"}).start()
    try:
        s.call("bash", {"workspaceId": "default", "command": sh("Start-Sleep -Seconds 3", "sleep 3")})
        time.sleep(0.5)
        log = open(os.path.join(s.dir, "state", "logs", "devspace.log"), encoding="utf-8", errors="replace").read()
        check("R0.1 watchdog: 'stall: tool bash' while it runs, 'stall over' when it ends",
              "stall: tool bash has been running" in log and "stall over: tool bash finished after" in log)
    finally:
        s.kill()


def raw_post(port, path, headers):
    """POST with exact header lines (urllib cannot send two Host headers)."""
    body = b'{"jsonrpc":"2.0","id":1,"method":"ping"}'
    msg = (f"POST {path} HTTP/1.1\r\n{headers}Content-Type: application/json\r\nAccept: {ACCEPT}\r\n"
           f"Content-Length: {len(body)}\r\nConnection: close\r\n\r\n").encode() + body
    with socket.create_connection(("127.0.0.1", port), timeout=10) as c:
        c.sendall(msg)
        data = c.recv(256)
    return int(data[9:12]) if len(data) >= 12 else 0


def t_sec(exe, work, port):
    """Blocker 1 of the 3.0.0 review: tunnel traffic is always remote."""
    EXPECT = {"spoof-local-host": 404, "duplicate-host": 400, "duplicate-host-reversed": 400, "localhost": 404, "secret": 200,
              "client-xff-secret": 200, "client-xff-plain": 404}

    def hits(s, path, secs=20):
        end = time.time() + secs
        while time.time() < end:
            if os.path.exists(path) and open(path).read().count("\n") >= len(EXPECT):
                return dict(l.split() for l in open(path).read().splitlines())
            time.sleep(0.3)
        return {}

    cases = [
        ("ngrok", "[tunnel]\nprovider = 'ngrok'\n[tunnel.ngrok]\ndomain = 'unit-test.invalid'\n", ("ngrok",), None),
        ("cloudflare quick", "[tunnel]\nprovider = 'quick'\n", ("cloudflared",), None),
        ("pinggy", "[tunnel]\nprovider = 'pinggy'\n", ("ssh",), None),
        ("named, dashboard -> tunnel port", "[tunnel]\nprovider = 'cloudflare'\n", ("cloudflared",), "tunnel"),
        ("named, dashboard -> old local port", "[tunnel]\nprovider = 'cloudflare'\n", ("cloudflared",), "local"),
    ]
    for i, (name, toml, programs, named) in enumerate(cases):
        hit = os.path.join(work, f"hits-{i}.txt")
        if os.path.exists(hit):
            os.remove(hit)
        env = {"FAKE_TUNNEL_HIT_FILE": hit, "FAKE_TUNNEL_SECRET": SECRET}
        if named == "local":
            env["FAKE_TUNNEL_HIT_ADDR"] = f"127.0.0.1:{port}"
        elif named == "tunnel":
            env["FAKE_TUNNEL_HIT_ADDR"] = f"127.0.0.1:{port + 1}"
        s = tunnel_server(exe, work, f"sec-{i}", port, toml, env=env, programs=programs, start=False)
        if named:
            with open(os.path.join(s.dir, "cloudflare-tunnel.json"), "w") as f:
                json.dump({"hostname": "https://named.devspace.invalid/", "token": "fake-named-token-0123456789"}, f)
        s.start()
        try:
            got = hits(s, hit)
            got = {k: int(v) for k, v in got.items()}
            check(f"SEC {name}: tunnel traffic is remote (spoofed Host 404, duplicate Host 400, secret 200)", got == EXPECT, str(got))
            if i == 0:
                # The local port: a duplicate Host is refused, a tunnel Host is remote.
                codes = (raw_post(port, "/mcp", "Host: abc.ngrok-free.app\r\nHost: 127.0.0.1\r\n"),
                         raw_post(port, "/mcp", "Host: abc.ngrok-free.app\r\n"),
                         raw_post(port, "/mcp", "Host: 127.0.0.1\r\nX-Forwarded-For: 1.2.3.4\r\n"),
                         raw_post(port, "/mcp", "Host: 127.0.0.1\r\nX-Forwarded-For: 1.2.3.4\r\nX-Forwarded-For: 5.6.7.8\r\n"),
                         raw_post(port, "/mcp", f"Host: 127.0.0.1:{port}\r\n"),
                         raw_post(port + 1, "/mcp", f"Host: 127.0.0.1:{port + 1}\r\n"),
                         raw_post(port + 1, f"/mcp/{SECRET}", "Host: abc.ngrok-free.app\r\nX-Forwarded-For: 1.2.3.4\r\nX-Forwarded-For: 5.6.7.8\r\n"
                                  "Forwarded: for=1.2.3.4\r\nForwarded: for=5.6.7.8\r\nX-Forwarded-Host: a.invalid\r\nX-Forwarded-Host: b.invalid\r\n"),
                         raw_post(port, "/mcp", "Host: 127.0.0.1\r\nX-Forwarded-For: 1.2.3.4\r\nX-Forwarded-For: 5.6.7.8\r\n"),
                         raw_post(port, "/mcp", "Host: 127.0.0.1\r\nX-DevSpace-Token: a\r\nX-DevSpace-Token: b\r\n"))
                check("SEC local port: duplicate Host 400, tunnel Host 404, forwarded 404, two XFF remote 404, local 200; tunnel port: plain 404, "
                      "repeated XFF/Forwarded/X-Forwarded-Host with the secret 200; local two XFF 404; duplicate token 400",
                      codes == (400, 404, 404, 404, 200, 404, 200, 404, 400), str(codes))
        finally:
            s.kill()


def raw_exchange(port, data, wait=3.0):
    """Sends raw bytes; returns (all bytes received, closed by the server)."""
    got = b""
    with socket.create_connection(("127.0.0.1", port), timeout=wait) as c:
        c.sendall(data)
        end = time.time() + wait
        while time.time() < end:
            try:
                chunk = c.recv(65536)
            except socket.timeout:
                return got, False
            if not chunk:
                return got, True
            got += chunk
    return got, False


def t_http(exe, work, port):
    """Review 2: header names, connection close, pipelining."""
    s = Server(exe, work, "http", port).start()
    try:
        host = f"Host: 127.0.0.1:{port}\r\n"
        codes = (raw_post(port, "/mcp", f"Host : 127.0.0.1:{port}\r\n"),
                 raw_post(port, "/mcp", f"{host}X-Forwarded-For : 1.2.3.4\r\n"),
                 raw_post(port, "/mcp", f"{host}X-Bad\tName: 1\r\n"))
        check("H1 whitespace (or a tab) in a header name: 400", codes == (400, 400, 400), str(codes))
        body = b'{"jsonrpc":"2.0","id":1,"method":"ping"}'
        post = (f"POST /mcp HTTP/1.1\r\n{host}Content-Type: application/json\r\nAccept: {ACCEPT}\r\n"
                f"Content-Length: {len(body)}\r\nConnection: close\r\n\r\n").encode() + body
        got, closed = raw_exchange(port, post)
        check("H2 POST with 'Connection: close': answered, then the server closes the socket", got.startswith(b"HTTP/1.1 200") and closed, f"closed={closed} {got[:40]!r}")
        got, closed = raw_exchange(port, f"GET /healthz HTTP/1.0\r\n{host}\r\n".encode())
        check("H3 HTTP/1.0: answered, then closed", b" 200 " in got[:20] and closed, f"closed={closed} {got[:40]!r}")
        two = (f"GET /healthz HTTP/1.1\r\n{host}\r\nGET /healthz HTTP/1.1\r\n{host}Connection: close\r\n\r\n").encode()
        got, closed = raw_exchange(port, two)
        check("H4 two pipelined requests: both answered in order, then closed", got.count(b"HTTP/1.1 200") == 2 and closed, f"closed={closed} n={got.count(b'HTTP/1.1 200')}")
        keep = (f"POST /mcp HTTP/1.1\r\n{host}Content-Type: application/json\r\nAccept: {ACCEPT}\r\n"
                f"Content-Length: {len(body)}\r\n\r\n").encode() + body
        got, closed = raw_exchange(port, keep + keep, wait=2)
        check("H5 two pipelined POSTs with bodies: both answered, connection kept open", got.count(b"HTTP/1.1 200") == 2 and not closed, f"closed={closed} n={got.count(b'HTTP/1.1 200')}")
        # Should-fix 3.1: every queued request is answered, in order, also
        # when one in the middle gets an error reply.
        get = f"GET /healthz HTTP/1.1\r\n{host}\r\n".encode()
        note = b'{"jsonrpc":"2.0","method":"notifications/initialized"}'
        postn = (f"POST /mcp HTTP/1.1\r\n{host}Content-Type: application/json\r\nAccept: {ACCEPT}\r\n"
                 f"Content-Length: {len(note)}\r\n\r\n").encode() + note
        nf_get = f"GET /nope HTTP/1.1\r\n{host}\r\n".encode()
        nf_post = f"POST /nope HTTP/1.1\r\n{host}Content-Length: {len(body)}\r\n\r\n".encode() + body
        bad_accept = (f"POST /mcp HTTP/1.1\r\n{host}Content-Type: application/json\r\nAccept: application/json\r\n"
                      f"Content-Length: {len(body)}\r\n\r\n").encode() + body
        for name, data, want in (("five mixed GET/POST/notification", keep + get + postn + keep + get, ["200", "200", "202", "200", "200"]),
                                 ("a 404 GET in the middle", get + nf_get + keep + get, ["200", "404", "200", "200"]),
                                 ("a 404 POST with a body in the middle", keep + nf_post + keep, ["200", "404", "200"]),
                                 ("a 400 (Accept) in the middle", keep + bad_accept + get, ["200", "400", "200"])):
            got, closed = raw_exchange(port, data, wait=2)
            codes = [c.decode() for c in re.findall(rb"HTTP/1\.1 (\d{3})", got)]
            check(f"H6 pipelined, {name}: all answered in order, connection kept open", codes == want and not closed, f"closed={closed} {codes}")
        got, closed = raw_exchange(port, (f"POST /mcp HTTP/1.1\r\n{host}Host: 127.0.0.1\r\nContent-Length: 0\r\n\r\n").encode() + get, wait=2)
        codes = [c.decode() for c in re.findall(rb"HTTP/1\.1 (\d{3})", got)]
        check("H7 a framing error (duplicate Host) closes after its 400; nothing after it is guessed", codes == ["400"] and closed, f"closed={closed} {codes}")
    finally:
        s.kill()


def t_modes(exe, work, port):
    """Review 2 blocker: ls, glob and grep see the workspace in every access
    mode, with the workspace inside a listed folder and outside all of them;
    DevSpace's own secret files stay hidden everywhere."""
    i = 0
    for mode in ("full", "roots", "off"):
        for place in ("outside", "inside"):
            name = f"mode-{mode}-{place}"
            d = os.path.join(work, name)
            other = os.path.join(work, name + "-other")
            os.makedirs(other, exist_ok=True)
            listed = d if place == "inside" else other
            extra = f"[access]\nmode = '{mode}'\nread_write = ['{listed}']\n"
            s = Server(exe, work, name, port + i * 0, toml_extra=extra)
            r = s.root
            os.makedirs(os.path.join(r, "sub", "deep"), exist_ok=True)
            os.makedirs(os.path.join(r, ".webcoder-old"), exist_ok=True)
            os.makedirs(os.path.join(r, ".devspace-state"), exist_ok=True)
            for rel, text in (("a.txt", "needle a"), ("sub/b.txt", "needle b"), ("sub/deep/c.txt", "needle c"),
                              ("devspace.toml.bak-1", "needle secret"), (".webcoder-old/w.txt", "needle w"),
                              (".devspace-state/s.txt", "needle s"), ("devspace.toml", "needle t")):
                with open(os.path.join(r, rel), "w") as f:
                    f.write(text)
            s.start()
            try:
                ls, e1 = s.call("ls", {"workspaceId": "default", "path": "."})
                g1, e2 = s.call("glob", {"workspaceId": "default", "pattern": "*.txt"})
                g2, e3 = s.call("glob", {"workspaceId": "default", "pattern": "**/*.txt"})
                gr, e4 = s.call("grep", {"workspaceId": "default", "pattern": "needle"})
                secret = ("bak-1", "webcoder", "devspace-state", "devspace.toml", "s.txt", "w.txt")
                ok = (not (e1 or e2 or e3 or e4)
                      and "a.txt" in ls and "sub" in ls
                      and all(x in g1 for x in ("a.txt", "b.txt", "c.txt"))
                      and all(x in g2 for x in ("a.txt", "b.txt", "c.txt"))
                      and all(x in gr for x in ("needle a", "needle b", "needle c"))
                      and not any(x in t for t in (ls, g1, g2, gr) for x in secret))
                check(f"MODE {mode}, workspace {place} the listed folders: ls/glob/**/grep see the workspace, secrets hidden", ok,
                      " | ".join(t.replace("\n", " ")[:90] for t in (ls, g1, g2, gr)))
                rd, err = s.call("read", {"workspaceId": "default", "path": "devspace.toml.bak-1"})
                check(f"MODE {mode} {place}: a config backup cannot be read", err and "needle" not in rd, rd[:80])
            finally:
                s.kill()
            i += 1


def t_tunnel_port(exe, work, port):
    """Review 2: the tunnel port is the local port + 1, shown, never moved."""
    s = tunnel_server(exe, work, "tport", port, "[tunnel]\nprovider = 'quick'\n", programs=("cloudflared",))
    try:
        time.sleep(1)
        check("TP1 the console shows the tunnel port (local port + 1)", f"127.0.0.1:{port + 1}" in s.output(), s.output()[-300:])
    finally:
        s.kill()
    blocker = socket.socket()
    blocker.bind(("127.0.0.1", port + 1))
    blocker.listen(1)
    try:
        s = tunnel_server(exe, work, "tport2", port, "[tunnel]\nprovider = 'quick'\n", programs=("cloudflared",), start=False)
        s.start(wait=False)
        try:
            s.proc.wait(15)
        except subprocess.TimeoutExpired:
            pass
        out = s.output()
        check("TP2 tunnel port taken: no start, a clear message naming 127.0.0.1:<port+1>, no random port",
              s.proc.poll() is not None and s.proc.returncode != 0 and f"127.0.0.1:{port + 1}" in out, out[-300:])
        if s.proc.poll() is None:
            s.kill()
        s = Server(exe, work, "tport3", port)
        s.start()
        check("TP3 no tunnel configured: the local port starts even with port+1 taken", True)
        s.kill()
        # provider = off, but an order list still starts a tunnel: strict too.
        s = tunnel_server(exe, work, "tport4", port, "[tunnel]\nprovider = 'off'\norder = ['cloudflare-quick']\n",
                          programs=("cloudflared",), start=False)
        s.start(wait=False)
        try:
            s.proc.wait(15)
        except subprocess.TimeoutExpired:
            pass
        out = s.output()
        check("TP4 provider off + order list, tunnel port taken: no start, names 127.0.0.1:<port+1>",
              s.proc.poll() is not None and s.proc.returncode != 0 and f"127.0.0.1:{port + 1}" in out, out[-300:])
        if s.proc.poll() is None:
            s.kill()
    finally:
        blocker.close()


TESTS = {"q1": t_q1_disconnect, "q2": t_q2_huge, "q3": t_q3_parallel, "q4": t_q4_timeout, "q5": t_q5_jobs,
         "q6": t_q6_slowloris, "busy": t_busy, "q7": t_q7_fuzz, "f": t_f_files, "c": t_c_config, "x": t_x_crash, "surv": t_survivor,
         "tunnel": t_tunnel, "sec": t_sec, "http": t_http, "modes": t_modes, "tport": t_tunnel_port, "activity": t_activity, "m2": t_m2}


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
