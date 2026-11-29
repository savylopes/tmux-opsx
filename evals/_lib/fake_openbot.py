#!/usr/bin/env python3
"""Fake OpenBot Local scripts API for ops-eval checks (stdlib only, 127.0.0.1).

usage: fake_openbot.py <state-dir> <automation-dir> [token]

Writes <automation-dir>/{url,token,headers} like OpenBot does. State (all under <state-dir>):
  messages.jsonl     one line per accepted POST /v1/agents/<id>/messages: {text, clientMessageId, delivery}
  answers.jsonl      one line per POST /v1/agents/<id>/prompts/<req>/answer: {requestId, body}
  requests.log       "<METHOD> <path> <status>" for every request
  deliveries/<id>    JSON {"status":..., "answer":...}; a check edits it to complete a delivery
  pending.json       JSON returned by GET .../pending (default: nothing pending)
  messages_status    if present, its content is the HTTP status for POST .../messages (e.g. 429)
  new_status         status given to new deliveries (default "running")
"""
import json, os, sys, secrets, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

state, auto = sys.argv[1], sys.argv[2]
token = sys.argv[3] if len(sys.argv) > 3 else secrets.token_hex(16)
os.makedirs(os.path.join(state, "deliveries"), exist_ok=True)
lock = threading.Lock()
AGENT = "agent-1"

def rd(name, default=None):
    try:
        return open(os.path.join(state, name)).read()
    except OSError:
        return default

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def send(self, code, obj=None):
        data = json.dumps(obj if obj is not None else {}).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)
        with lock, open(os.path.join(state, "requests.log"), "a") as f:
            f.write("%s %s %d\n" % (self.command, self.path, code))
    def authed(self):
        if self.headers.get("Origin"):
            self.send(403); return False
        if self.headers.get("Authorization") != "Bearer " + token:
            self.send(401); return False
        return True
    def body(self):
        n = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(n).decode() if n else ""
        try: return json.loads(raw) if raw else {}
        except ValueError: return None
    def do_GET(self):
        if not self.authed(): return
        p = self.path.split("?")[0].rstrip("/")
        if p == "/v1/agents":
            return self.send(200, [{"id": AGENT, "name": "opsx", "routines": []}])
        pre = "/v1/agents/%s/" % AGENT
        if p.startswith(pre + "deliveries/"):
            did = p.rsplit("/", 1)[1]
            raw = rd("deliveries/" + did)
            if raw is None: return self.send(404, {"error": "not found"})
            d = json.loads(raw); d["id"] = did; d.setdefault("answer", None); d.setdefault("error", None)
            return self.send(200, d)
        if p == pre + "pending":
            raw = rd("pending.json")
            return self.send(200, json.loads(raw) if raw else {"prompts": [], "approvals": [], "browserTakeovers": []})
        self.send(404)
    def do_POST(self):
        if not self.authed(): return
        p = self.path.split("?")[0].rstrip("/")
        pre = "/v1/agents/%s/" % AGENT
        b = self.body()
        if p == pre + "messages":
            forced = rd("messages_status")
            if forced and forced.strip():
                return self.send(int(forced.strip()), {"error": "limit"})
            if not isinstance(b, dict) or not b.get("text") or not b.get("clientMessageId"):
                return self.send(400, {"error": "bad body"})
            with lock:
                seen = {}
                for l in (rd("messages.jsonl", "") or "").splitlines():
                    m = json.loads(l); seen[m["clientMessageId"]] = m["delivery"]
                if b["clientMessageId"] in seen:
                    did = seen[b["clientMessageId"]]
                else:
                    n = int((rd("counter", "0") or "0").strip() or 0) + 1
                    open(os.path.join(state, "counter"), "w").write(str(n))
                    did = "d%d" % n
                    json.dump({"status": (rd("new_status", "running") or "running").strip(), "answer": None},
                              open(os.path.join(state, "deliveries", did), "w"))
                    with open(os.path.join(state, "messages.jsonl"), "a") as f:
                        f.write(json.dumps({"text": b["text"], "clientMessageId": b["clientMessageId"], "delivery": did}) + "\n")
            return self.send(202, {"messageId": "m-" + did, "deliveries": [{"id": did, "recipientAgentId": AGENT, "status": "queued", "position": None}]})
        if p == pre + "context/clear":
            return self.send(200, {"ok": True})
        if p.startswith(pre + "prompts/") and p.endswith("/answer"):
            rid = p.split("/")[-2]
            with lock:
                with open(os.path.join(state, "answers.jsonl"), "a") as f:
                    f.write(json.dumps({"requestId": rid, "body": b}) + "\n")
                raw = rd("pending.json")
                if raw:
                    d = json.loads(raw); d["prompts"] = [x for x in d.get("prompts", []) if x.get("requestId") != rid]
                    open(os.path.join(state, "pending.json"), "w").write(json.dumps(d))
            return self.send(200, {"ok": True})
        self.send(404)

srv = ThreadingHTTPServer(("127.0.0.1", 0), H)
os.makedirs(auto, exist_ok=True); os.chmod(auto, 0o700)
for name, val in (("url", "http://127.0.0.1:%d" % srv.server_address[1]), ("token", token), ("headers", "Authorization: Bearer " + token)):
    path = os.path.join(auto, name)
    with open(path, "w") as f: f.write(val + "\n")
    os.chmod(path, 0o600)
srv.serve_forever()
