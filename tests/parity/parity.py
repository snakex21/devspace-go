"""Go-versus-Zig parity: send the request sequence ChatGPT sends to both
servers and compare status, content type, session header and JSON bodies.

usage: python parity.py GO_BASE ZIG_BASE OUTSIDE_FILE [ROOT]
       e.g. http://127.0.0.1:17676 http://127.0.0.1:17677 C:\\tmp\\outside.txt

Both servers must serve the same workspace root (containing hello.txt with
two lines and a folder `sub`) with outside access off. Only the tools the
Zig build implements are compared in tools/list (subset check).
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
    ]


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


def run(go, zig, outside, root):
    failures = 0
    for name, method, path, body, headers in sequence(outside):
        if name == "read through junction" and not root:
            continue
        a = request(go, method, path, body, headers)
        b = request(zig, method, path, body, headers)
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
            ja, jb = normalize(json.loads(a["raw"])), normalize(json.loads(b["raw"]))
            if name == "tools/list":
                go_tools = {t["name"]: t for t in ja["result"]["tools"]}
                for t in jb["result"]["tools"]:
                    if go_tools.get(t["name"]) != t:
                        problems.append(f"tool {t['name']} differs")
                missing = sorted(set(go_tools) - {t["name"] for t in jb["result"]["tools"]})
                note = f" (not yet in Zig: {', '.join(missing)})" if missing else ""
            elif ja != jb:
                problems.append(f"body: go={json.dumps(ja)[:300]} zig={json.dumps(jb)[:300]}")
        elif name not in INTENDED and a["raw"].strip() != b["raw"].strip():
            problems.append(f"text body: go={a['raw'][:120]!r} zig={b['raw'][:120]!r}")
        if problems:
            failures += 1
            print(f"FAIL     {name}")
            for p in problems:
                print("         " + p)
        else:
            print(f"OK       {name}{note if name == 'tools/list' else ''}")
    return failures


if __name__ == "__main__":
    main()
