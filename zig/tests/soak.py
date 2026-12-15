"""Soak test (RESILIENCE.md S1): mixed tool calls for a while; memory,
handles and threads must stay flat after warm-up.

usage: python soak.py DEVSPACE_EXE WORK_DIR [--minutes N] [--port P] [--fake-ngrok EXE] [--no-calls] [--name DIR]

Starts its own devspace.exe copy (tunnel off, or the fake ngrok in "die"
mode so the tunnel restarts every few seconds). Samples every 30 s:
working set, private bytes, handle count, thread count. Passes when the
average of the last quarter is within 10 % (+2 MB / +20 handles / +4 threads)
of the average over the second quarter of the run.
"""
import json
import os
import random
import shutil
import subprocess
import sys
import threading
import time
import urllib.request

ACCEPT = "application/json, text/event-stream"


def sample(pid):
    out = subprocess.run(["powershell", "-NoProfile", "-Command",
                          f"$p = Get-Process -Id {pid}; \"$($p.WorkingSet64) $($p.PrivateMemorySize64) $($p.HandleCount) $($p.Threads.Count)\""],
                         capture_output=True, text=True, timeout=30).stdout.split()
    return tuple(int(x) for x in out)


def main():
    exe, work = sys.argv[1], sys.argv[2]
    minutes, port, fake, calls, name = 15.0, 17760, None, True, "soak"
    args = sys.argv[3:]
    while args:
        if args[0] == "--minutes":
            minutes = float(args[1])
        elif args[0] == "--port":
            port = int(args[1])
        elif args[0] == "--fake-ngrok":
            fake = args[1]
        elif args[0] == "--name":
            name = args[1]
        elif args[0] == "--no-calls":
            calls = False
            args = args[1:]
            continue
        args = args[2:]
    d = os.path.join(work, name)
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(os.path.join(d, "root", "src"))
    for i in range(200):
        with open(os.path.join(d, "root", "src", f"f{i}.txt"), "w") as f:
            f.write("\n".join(f"line {j} value {i * j}" for j in range(200)))
    shutil.copy(exe, d)
    # Only the fake ngrok, never the rest of the chain (ssh.exe is on PATH).
    tunnel = (f"[tunnel]\nprovider = 'ngrok'\n[tunnel.ngrok]\ndomain = 'soak.invalid'\npath = '{fake}'\n" if fake else "[tunnel]\nprovider = 'off'\n")
    with open(os.path.join(d, "devspace.toml"), "w") as f:
        f.write(f"[server]\nport = {port}\nsecret_path = ''\nstate_dir = 'state'\nlang = 'en'\n"
                f"[workspaces]\nroots = ['{os.path.join(d, 'root')}']\n{tunnel}")
    env = dict(os.environ, FAKE_NGROK_MODE="die", FAKE_NGROK_DIE_MS="20000", DEVSPACE_TEST_PROBE="ok")
    proc = subprocess.Popen([os.path.join(d, "devspace.exe")], cwd=d, stdin=subprocess.DEVNULL,
                            stdout=open(os.path.join(d, "out.txt"), "wb"), stderr=subprocess.STDOUT,
                            env=env, creationflags=0x08000000)
    base = f"http://127.0.0.1:{port}/mcp"
    time.sleep(1.5)

    def call(name, a):
        body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": name, "arguments": a}}).encode()
        req = urllib.request.Request(base, data=body, headers={"Content-Type": "application/json", "Accept": ACCEPT})
        with urllib.request.urlopen(req, timeout=60) as r:
            r.read()

    W = {"workspaceId": "default"}
    ops = [
        lambda: call("read", dict(W, path=f"src/f{random.randrange(200)}.txt")),
        lambda: call("grep", dict(W, pattern=r"value \d+7$")),
        lambda: call("glob", dict(W, pattern="*.txt")),
        lambda: call("ls", dict(W, path="src")),
        lambda: call("write", dict(W, path=f"tmp/w{random.randrange(20)}.txt", content="x" * random.randrange(10000))),
        lambda: call("edit", dict(W, path="src/f1.txt", edits=[{"oldText": "line 1 ", "newText": "line 1 "}])),
        lambda: call("bash", dict(W, command="Write-Output soak")),
        lambda: call("open_default_workspace", {}),
    ]
    stop = time.time() + minutes * 60
    count = [0, 0]

    def worker():
        while time.time() < stop:
            try:
                random.choice(ops)()
                count[0] += 1
            except Exception:
                count[1] += 1
            time.sleep(0.05)

    threads = [threading.Thread(target=worker) for _ in range(3 if calls else 0)]
    for t in threads:
        t.start()
    samples = []
    t0 = time.time()
    while time.time() < stop:
        time.sleep(30)
        s = sample(proc.pid)
        samples.append((time.time() - t0, s))
        print(f"{samples[-1][0]:6.0f}s  ws={s[0] / 1e6:6.1f} MB  private={s[1] / 1e6:6.1f} MB  handles={s[2]:5d}  threads={s[3]:3d}  calls={count[0]} errors={count[1]}", flush=True)
    for t in threads:
        t.join()
    proc.kill()
    # Averages over windows, not single samples: one sample can land during
    # a burst of shell calls. Reference: 25-50 % of the run; end: last 25 %.
    n = len(samples)

    def avg(lo, hi):
        part = [x[1] for x in samples[lo:max(hi, lo + 1)]]
        return tuple(sum(v[i] for v in part) / len(part) for i in range(4))
    ref = avg(n // 4, n // 2)
    last = avg(n - max(1, n // 4), n)
    ok = (last[1] <= ref[1] * 1.10 + 2e6 and last[2] <= ref[2] * 1.10 + 20 and last[3] <= ref[3] + 4)
    print(f"\nprivate {ref[1] / 1e6:.1f} -> {last[1] / 1e6:.1f} MB, handles {ref[2]:.0f} -> {last[2]:.0f}, "
          f"threads {ref[3]:.1f} -> {last[3]:.1f}: {'PASS' if ok else 'FAIL'}  ({count[0]} calls, {count[1]} errors)")
    sys.exit(0 if ok and count[1] == 0 else 1)


if __name__ == "__main__":
    main()
