"""Go-versus-Zig parity: send the request sequence ChatGPT sends to both
servers and compare status, content type, session header and JSON bodies.

usage: python parity.py GO_BASE ZIG_BASE OUTSIDE_FILE [ROOT]
       e.g. http://127.0.0.1:17676 http://127.0.0.1:17677 C:\\tmp\\outside.txt

Both servers must serve the same workspace root (containing hello.txt with
two lines and a folder `sub`) with outside access off. Requests that change
files use "{W}" in their arguments: it becomes w-go or w-zig, so each server
works in its own folder; both names are normalised to "w-X" before comparing.
With ROOT given (Windows), a junction ROOT\\link -> parent of ROOT is
created for the run to check that links cannot escape the root.
"""
import os
import subprocess
import http.client
import json
import sys
import urllib.parse

ACCEPT = "application/json, text/event-stream"

# Known, intended differences (request name -> reason).
INTENDED = {
    "unknown method": "Zig answers JSON-RPC -32601; the Go SDK answers HTTP 400 text",
    "malformed json": "error text differs; status must match",
}

# Intended differences handled by adjusting one side before comparing.
JOBS_SENTENCE = " Run long-running processes such as dev servers or watchers with bash background: true and manage them with bash_jobs."
BASH_SENTENCE = "For long-running processes (dev servers, watchers, long builds) set background: true and manage them with bash_jobs; background jobs stop when DevSpace exits unless survive is true. "
ADJUSTED = {}
# Cases whose error ends in an OS message: Go prints the system language
# (garbled on a Polish Windows); Zig prints English. Compared up to the
# last ": ".
OS_MESSAGE = {"ls missing"}


def note_adjusted(name, reason):
    ADJUSTED.setdefault(name, reason)


def adjust(name, ja, jb):
    """Turns the Zig answer back into the Go answer where the difference is intended."""
    res = jb.get("result") if isinstance(jb, dict) else None
    if isinstance(res, dict) and isinstance(res.get("instructions"), str) and JOBS_SENTENCE in res["instructions"]:
        res["instructions"] = res["instructions"].replace(JOBS_SENTENCE, "")
        note_adjusted(name, "instructions mention bash background jobs (D2)")
    if name == "open_default_workspace" or name.startswith("open_workspace"):
        # Go lists AGENTS.md twice on Windows (AGENTS.md and AGENTS.MD).
        ra = ja.get("result", {}).get("structuredContent", {})
        files = ra.get("agentsFiles") or []
        seen, out = set(), []
        for f in files:
            k = f["path"].lower()
            if k not in seen:
                seen.add(k)
                out.append(f)
        if len(out) != len(files):
            ra["agentsFiles"] = out
            note_adjusted(name, "Go lists AGENTS.md twice on Windows; Zig once")
    if name in OS_MESSAGE:
        for j in (ja, jb):
            r = j.get("result", {})
            for c in r.get("content", []):
                c["text"] = c["text"].rsplit(": ", 1)[0] + ": <os message>"
        note_adjusted(name, "OS error text: Go system language (garbled), Zig English")
    return ja, jb


def request(base, method, path, body=None, headers=None):
    u = urllib.parse.urlparse(base)
    conn = http.client.HTTPConnection(u.hostname, u.port, timeout=10)
    h = {"Content-Type": "application/json", "Accept": ACCEPT}
    if headers is not None:
        h = headers
    data = body if isinstance(body, (bytes, type(None))) else json.dumps(body).encode()
    conn.request(method, path, body=data, headers=h)
    r = conn.getresponse()
    raw = r.read()
    out = {
        "status": r.status,
        "ctype": (r.getheader("Content-Type") or "").split(";")[0],
        "session": r.getheader("Mcp-Session-Id") is not None,
        "raw": raw,
    }
    conn.close()
    return out


def normalize(obj):
    """Replace values that legitimately differ between runs/implementations."""
    if isinstance(obj, dict):
        o = {}
        for k, v in obj.items():
            if k == "workspaceId" and isinstance(v, str) and v.startswith("ws_"):
                o[k] = "<ws>"
            elif k == "serverInfo":
                o[k] = {"name": v.get("name"), "version": "<v>"}
            elif k == "text" and isinstance(v, str) and "ws_" in v:
                o[k] = v.split("ws_")[0] + "<ws>" + v.split("ws_")[1][36:]
            else:
                o[k] = normalize(v)
        return o
    if isinstance(obj, list):
        return [normalize(x) for x in obj]
    return obj


def rpc(i, method, params=None):
    m = {"jsonrpc": "2.0", "id": i, "method": method}
    if params is not None:
        m["params"] = params
    return m


def call(i, name, args):
    return rpc(i, "tools/call", {"name": name, "arguments": args})


def tool_cases(start):
    """Every tool, read-only searches first (the w-* folders do not exist yet)."""
    D = "default"
    cases = [
        ("ls root", "ls", {"workspaceId": D, "path": "."}),
        ("ls sub", "ls", {"workspaceId": D, "path": "sub"}),
        ("ls missing", "ls", {"workspaceId": D, "path": "nope"}),
        ("glob *.md", "glob", {"workspaceId": D, "pattern": "*.md"}),
        ("glob none", "glob", {"workspaceId": D, "pattern": "*.zzz"}),
        ("glob in sub", "glob", {"workspaceId": D, "pattern": "*", "path": "sub"}),
        ("grep agents", "grep", {"workspaceId": D, "pattern": "agents"}),
        ("grep regex", "grep", {"workspaceId": D, "pattern": "^#\\s+\\w+"}),
        ("grep include", "grep", {"workspaceId": D, "pattern": "a", "include": "*.md"}),
        ("grep none", "grep", {"workspaceId": D, "pattern": "zzzqqq"}),
        ("grep invalid", "grep", {"workspaceId": D, "pattern": "(a"}),
        ("grep file path", "grep", {"workspaceId": D, "pattern": "l", "path": "hello.txt"}),
        ("write", "write", {"workspaceId": D, "path": "{W}/a.txt", "content": "line1\r\nline2\r\nx x\r\n"}),
        ("write nested", "write", {"workspaceId": D, "path": "{W}/d/e/f.txt", "content": "deep"}),
        ("read crlf", "read", {"workspaceId": D, "path": "{W}/a.txt"}),
        ("edit ok", "edit", {"workspaceId": D, "path": "{W}/a.txt", "edits": [{"oldText": "line1", "newText": "LINE1"}]}),
        ("edit two", "edit", {"workspaceId": D, "path": "{W}/a.txt", "edits": [{"oldText": "LINE1", "newText": "L1"}, {"oldText": "line2", "newText": "L2"}]}),
        ("edit not found", "edit", {"workspaceId": D, "path": "{W}/a.txt", "edits": [{"oldText": "nope", "newText": "x"}]}),
        ("edit ambiguous", "edit", {"workspaceId": D, "path": "{W}/a.txt", "edits": [{"oldText": "x", "newText": "y"}]}),
        ("edit no change", "edit", {"workspaceId": D, "path": "{W}/a.txt", "edits": [{"oldText": "L1", "newText": "L1"}]}),
        ("edit missing file", "edit", {"workspaceId": D, "path": "{W}/zz.txt", "edits": [{"oldText": "a", "newText": "b"}]}),
        ("edit bad item", "edit", {"workspaceId": D, "path": "{W}/a.txt", "edits": [{"oldText": "a"}]}),
        ("edit edits string", "edit", {"workspaceId": D, "path": "{W}/a.txt", "edits": "no"}),
        ("read after edit", "read", {"workspaceId": D, "path": "{W}/a.txt"}),
        ("mkdir", "mkdir", {"workspaceId": D, "path": "{W}/m/n"}),
        ("mkdir again", "mkdir", {"workspaceId": D, "path": "{W}/m/n"}),
        ("ls empty", "ls", {"workspaceId": D, "path": "{W}/m/n"}),
        ("move", "move", {"workspaceId": D, "sourcePath": "{W}/a.txt", "targetPath": "{W}/b.txt"}),
        ("move missing", "move", {"workspaceId": D, "sourcePath": "{W}/a.txt", "targetPath": "{W}/c.txt"}),
        ("move exists", "move", {"workspaceId": D, "sourcePath": "{W}/b.txt", "targetPath": "{W}/d/e/f.txt"}),
        ("move overwrite", "move", {"workspaceId": D, "sourcePath": "{W}/b.txt", "targetPath": "{W}/d/e/f.txt", "overwrite": True}),
        ("move into itself", "move", {"workspaceId": D, "sourcePath": "{W}/d", "targetPath": "{W}/d/inner"}),
        ("move root", "move", {"workspaceId": D, "sourcePath": ".", "targetPath": "{W}/r"}),
        ("move new parent", "move", {"workspaceId": D, "sourcePath": "{W}/m", "targetPath": "{W}/p/q/m"}),
        ("read moved", "read", {"workspaceId": D, "path": "{W}/d/e/f.txt"}),
        ("write outside", "write", {"workspaceId": D, "path": "../x.txt", "content": "x"}),
        ("bash echo", "bash", {"workspaceId": D, "command": "Write-Output hello"}),
        ("bash exit with output", "bash", {"workspaceId": D, "command": "Write-Output out; exit 3"}),
        ("bash exit no output", "bash", {"workspaceId": D, "command": "exit 3"}),
        ("bash no output", "bash", {"workspaceId": D, "command": "$null"}),
        ("bash cwd", "bash", {"workspaceId": D, "command": "(Get-Location).Path", "workingDirectory": "sub"}),
        ("bash bad cwd", "bash", {"workspaceId": D, "command": "1", "workingDirectory": "../.."}),
        ("bash timeout", "bash", {"workspaceId": D, "command": "Start-Sleep 5; Write-Output late", "timeout": 1}),
        ("bash stderr", "bash", {"workspaceId": D, "command": "cmd /c \"echo err 1>&2\""}),
        ("open_workspace root", "open_workspace", {"path": "<ROOT>"}),
        ("open_workspace sub", "open_workspace", {"path": "<ROOT>\\sub"}),
        ("open_workspace outside", "open_workspace", {"path": "C:\\Windows"}),
        ("validation wrong type", "read", {"workspaceId": D, "path": 5}),
        ("validation extra", "read", {"workspaceId": D, "path": "hello.txt", "extra": 1}),
        ("validation float", "read", {"workspaceId": D, "path": "hello.txt", "offset": 1.5}),
    ]
    return [(n, "POST", "/mcp", call(start + i, t, a), None) for i, (n, t, a) in enumerate(cases)]


def sequence(outside):
    init = rpc(0, "initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                                 "clientInfo": {"name": "openai-mcp", "version": "1.0.0"}})
    return [
        ("initialize", "POST", "/mcp", init, None),
        ("notifications/initialized", "POST", "/mcp", {"jsonrpc": "2.0", "method": "notifications/initialized"}, None),
        ("GET /mcp (SSE accept)", "GET", "/mcp", None, {"Accept": "text/event-stream"}),
        ("GET /mcp (no accept)", "GET", "/mcp", None, {}),
        ("OPTIONS /mcp", "OPTIONS", "/mcp", None, {}),
        ("well-known protected resource", "GET", "/.well-known/oauth-protected-resource", None, {}),
        ("well-known protected resource /mcp", "GET", "/.well-known/oauth-protected-resource/mcp", None, {}),
        ("well-known authorization server", "GET", "/.well-known/oauth-authorization-server", None, {}),
        ("well-known openid", "GET", "/.well-known/openid-configuration", None, {}),
        ("tools/list", "POST", "/mcp", rpc(1, "tools/list"), None),
        ("open_default_workspace", "POST", "/mcp", call(2, "open_default_workspace", {}), None),
        ("read file", "POST", "/mcp", call(3, "read", {"workspaceId": "default", "path": "hello.txt"}), None),
        ("read offset/limit", "POST", "/mcp", call(4, "read", {"workspaceId": "latest", "path": "hello.txt", "offset": 2, "limit": 1}), None),
        ("read limit truncates", "POST", "/mcp", call(5, "read", {"workspaceId": "default", "path": "hello.txt", "limit": 1}), None),
        ("read ../ escape", "POST", "/mcp", call(6, "read", {"workspaceId": "default", "path": "../outside.txt"}), None),
        ("read absolute outside", "POST", "/mcp", call(7, "read", {"workspaceId": "default", "path": outside}), None),
        ("read through junction", "POST", "/mcp", call(19, "read", {"workspaceId": "default", "path": "link/" + os.path.basename(outside)}), None),
        ("read directory", "POST", "/mcp", call(8, "read", {"workspaceId": "default", "path": "sub"}), None),
        ("read missing", "POST", "/mcp", call(9, "read", {"workspaceId": "default", "path": "nope.txt"}), None),
        ("read bad workspace", "POST", "/mcp", call(10, "read", {"workspaceId": "bogus", "path": "x"}), None),
        ("read missing workspaceId", "POST", "/mcp", call(11, "read", {"path": "x"}), None),
        ("unknown tool", "POST", "/mcp", call(12, "nosuch", {}), None),
        ("ping", "POST", "/mcp", rpc(13, "ping"), None),
        ("resources/list", "POST", "/mcp", rpc(14, "resources/list"), None),
        ("prompts/list", "POST", "/mcp", rpc(15, "prompts/list"), None),
        ("initialize unknown version", "POST", "/mcp", rpc(16, "initialize", {"protocolVersion": "1999-01-01"}), None),
        ("DELETE /mcp", "DELETE", "/mcp", None, {}),
        ("Accept without SSE", "POST", "/mcp", rpc(17, "ping"), {"Content-Type": "application/json", "Accept": "application/json"}),
        ("unknown method", "POST", "/mcp", rpc(18, "nosuch"), None),
        ("malformed json", "POST", "/mcp", b"not json", None),
    ] + tool_cases(100)


def main():
    go, zig, outside = sys.argv[1], sys.argv[2], sys.argv[3]
    root = sys.argv[4] if len(sys.argv) > 4 else None
    link = os.path.join(root, "link") if root else None
    if link and not os.path.exists(link):
        subprocess.run(["cmd", "/c", "mklink", "/J", link, os.path.dirname(root)], check=True, capture_output=True)
    try:
        failures = run(go, zig, outside, root)
    finally:
        if link and os.path.isdir(link):
            os.rmdir(link)  # removes the junction only, never its target
    print(f"\n{failures} failure(s)")
    sys.exit(1 if failures else 0)


def diff(a, b, path="$"):
    """Short list of the places where two JSON values differ."""
    if type(a) != type(b):
        return [f"{path}: go={json.dumps(a, ensure_ascii=False)[:200]} zig={json.dumps(b, ensure_ascii=False)[:200]}"]
    if isinstance(a, dict):
        out = []
        for k in sorted(set(a) | set(b)):
            if k not in a or k not in b:
                out.append(f"{path}.{k}: only in {'go' if k in a else 'zig'}")
            else:
                out += diff(a[k], b[k], f"{path}.{k}")
        return out
    if isinstance(a, list):
        if len(a) != len(b):
            return [f"{path}: length go={len(a)} zig={len(b)}"] + [x for i in range(min(len(a), len(b))) for x in diff(a[i], b[i], f"{path}[{i}]")]
        return [x for i in range(len(a)) for x in diff(a[i], b[i], f"{path}[{i}]")]
    if a != b:
        return [f"{path}: go={json.dumps(a, ensure_ascii=False)[:300]} zig={json.dumps(b, ensure_ascii=False)[:300]}"]
    return []


def per_side(body, side, root):
    if not isinstance(body, dict):
        return body
    text = json.dumps(body).replace("{W}", side)
    if root:
        text = text.replace("<ROOT>", json.dumps(root)[1:-1])
    return json.loads(text)


def unside(raw):
    return raw.replace(b"w-go", b"w-X").replace(b"w-zig", b"w-X")


def run(go, zig, outside, root):
    import shutil
    for side in ("w-go", "w-zig"):
        if root and os.path.isdir(os.path.join(root, side)):
            shutil.rmtree(os.path.join(root, side))
    failures = 0
    for name, method, path, body, headers in sequence(outside):
        if (name == "read through junction" or (isinstance(body, dict) and "<ROOT>" in json.dumps(body))) and not root:
            continue
        a = request(go, method, path, per_side(body, "w-go", root), headers)
        b = request(zig, method, path, per_side(body, "w-zig", root), headers)
        a["raw"], b["raw"] = unside(a["raw"]), unside(b["raw"])
        problems = []
        if name == "unknown method":
            ok = b["status"] == 200 and json.loads(b["raw"]).get("error", {}).get("code") == -32601
            print(f"{'INTENDED' if ok else 'FAIL':8} {name}: {INTENDED[name]}")
            failures += 0 if ok else 1
            continue
        for k in ("status", "ctype", "session"):
            if a[k] != b[k]:
                problems.append(f"{k}: go={a[k]!r} zig={b[k]!r}")
        if a["ctype"] == "application/json" and b["ctype"] == "application/json" and a["raw"] and b["raw"]:
            ja, jb = adjust(name, normalize(json.loads(a["raw"])), normalize(json.loads(b["raw"])))
            if name == "tools/list":
                go_tools = {t["name"]: t for t in ja["result"]["tools"]}
                for t in jb["result"]["tools"]:
                    if t["name"] == "bash_jobs":
                        note_adjusted(name, "bash_jobs is new (D2)")
                        continue
                    if t["name"] == "bash":
                        t = json.loads(json.dumps(t))
                        t["description"] = t["description"].replace(BASH_SENTENCE, "")
                        for k in ("background", "survive"):
                            t["inputSchema"]["properties"].pop(k, None)
                        note_adjusted(name, "bash has background/survive (D2)")
                    if go_tools.get(t["name"]) != t:
                        problems.append(f"tool {t['name']} differs")
                missing = sorted(set(go_tools) - {t["name"] for t in jb["result"]["tools"]})
                note = f" (not yet in Zig: {', '.join(missing)})" if missing else ""
            elif ja != jb:
                problems.extend(diff(ja, jb))

        elif name not in INTENDED and a["raw"].strip() != b["raw"].strip():
            problems.append(f"text body: go={a['raw'][:120]!r} zig={b['raw'][:120]!r}")
        if problems:
            failures += 1
            print(f"FAIL     {name}")
            for p in problems:
                print("         " + p)
        else:
            extra = f"  [intended: {ADJUSTED[name]}]" if name in ADJUSTED else ""
            print(f"OK       {name}{note if name == 'tools/list' else ''}{extra}")
    return failures


if __name__ == "__main__":
    main()
