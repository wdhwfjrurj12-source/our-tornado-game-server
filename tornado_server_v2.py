#!/usr/bin/env python3
"""Version 2 server for "Our Tornado Game": adds probes (with a plain per-player count of probes delivered) and vehicles (see ../v2/NOTES.md).
The old version 1 client still works against it (it ignores the extra fields).
Rebuilt server for "Our Tornado Game" (Godot 4.3 client).
Protocol recovered from the client's own script; see ../PROTOCOL.md.
One port serves both the websocket (any path) and GET /status.
Usage: python3 tornado_server_v2.py [--host 127.0.0.1] [--port 8770]
Python standard library only."""
import asyncio, json, hashlib, base64, struct, math, random, time, argparse, sys, os, secrets, html, datetime

GUID = b"258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
WORLD = 380.0                      # from the client
COLORS = [0xD93326, 0x2E7BE0, 0xF2B01E, 0x35B24A, 0x9B4DE0, 0xF07A1A, 0x1FB8B0, 0xE0529A]
SPAWNS = [(0, 10), (3, 22), (-3, 34), (3, 46), (-3, 58), (3, 70), (-3, -14), (3, -26)]
SNAP_HZ = 15.0
MAX_PLAYERS = 16
# ---- version 2: probes (all of this is Muse's own design) ----
PROBE_SPEED = 48.0        # metres per second
PROBE_MAX_RANGE = 130.0   # metres
PROBE_COOLDOWN = 1.2      # seconds between launches per player
PROBE_MAX_ACTIVE = 3      # per player
PROBE_GROUND_TTL = 10.0   # a probe that lands stays as a ground sensor this long
PULL_TIME = 1.3           # seconds a captured probe spirals before it counts
EF_WIND = {1: (86, 110), 2: (111, 135), 3: (136, 165), 4: (166, 200), 5: (201, 290)}

def pull_radius(s): return 20.0 + 4.0 * s
def capture_radius(s): return 7.0 + 2.0 * s

class Probe:
    def __init__(self, pid, owner, x, z, dx, dz, rng, dist):
        self.id, self.owner = pid, owner
        self.x, self.z, self.y = x, z, 1.6
        self.dx, self.dz = dx, dz
        self.range, self.launch_dist = rng, dist
        self.travel = 0.0
        self.state = "fly"; self.t = 0.0
        self.ang = 0.0; self.rad = 0.0; self.y0 = 0.0
    def public(self):
        return {"id": self.id, "owner": self.owner, "x": round(self.x, 2), "y": round(self.y, 2),
                "z": round(self.z, 2), "st": self.state}

def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)

class Player:
    def __init__(self, pid, name, color, x, z, heading, writer):
        self.id, self.name, self.color = pid, name, color
        self.x, self.z, self.heading = x, z, heading
        self.speed, self.anchored = 0.0, False
        self.hits, self.last_probe = 0, 0.0
        self.vehicle = "dominator"
        self.writer = writer
    def public(self):
        return {"id": self.id, "name": self.name, "color": self.color,
                "x": round(self.x, 2), "z": round(self.z, 2),
                "heading": round(self.heading, 3), "speed": round(self.speed, 2),
                "anchored": self.anchored, "hits": self.hits, "vehicle": self.vehicle}

class World:
    def __init__(self):
        self.players = {}
        self.next_id = 1
        self.tx, self.tz = 60.0, -60.0          # client's starting tornado spot
        self.strength = 1.0
        self.goal = self._new_goal()
        self.str_goal = 2.0
        self.down = False; self.back_at = 0; self.note = ""
        self.prelive = False; self.live_at = 0.0      # season go-live time (unix seconds); prelive = doors still closed
        self.probes = {}; self.next_probe = 1; self.events = []
    def _new_goal(self):
        lim = WORLD / 2 - 40
        return (random.uniform(-lim, lim), random.uniform(-lim, lim))
    def step(self, dt):
        gx, gz = self.goal
        dx, dz = gx - self.tx, gz - self.tz
        d = math.hypot(dx, dz)
        if d < 4.0:
            self.goal = self._new_goal()
            self.str_goal = random.uniform(1.0, 5.0)
        else:
            v = 5.0 + self.strength          # metres per second
            self.tx += dx / d * v * dt
            self.tz += dz / d * v * dt
        self.strength += max(-0.15 * dt, min(0.15 * dt, self.str_goal - self.strength))
        self.step_probes(dt)
    def launch(self, pl):
        now = time.monotonic()
        if now - pl.last_probe < PROBE_COOLDOWN: return False
        if sum(1 for q in self.probes.values() if q.owner == pl.id and q.state == "fly") >= PROBE_MAX_ACTIVE: return False
        pl.last_probe = now
        dx, dz = self.tx - pl.x, self.tz - pl.z
        d = math.hypot(dx, dz)
        if d < 1.0: dx, dz, d2 = math.sin(pl.heading), math.cos(pl.heading), 1.0
        else: dx, dz = dx / d, dz / d
        rng = max(25.0, min(d + 12.0, PROBE_MAX_RANGE))
        q = Probe(self.next_probe, pl.id, pl.x + dx * 2.5, pl.z + dz * 2.5, dx, dz, rng, d)
        self.next_probe += 1
        self.probes[q.id] = q
        return True
    def step_probes(self, dt):
        s = self.strength
        for q in list(self.probes.values()):
            q.t += dt
            d = math.hypot(self.tx - q.x, self.tz - q.z)
            if q.state == "fly":
                if d < pull_radius(s) and d > 0.01:      # the tornado bends the probe toward itself
                    k = min(1.0, 2.2 * dt)
                    nx, nz = (self.tx - q.x) / d, (self.tz - q.z) / d
                    q.dx, q.dz = q.dx + (nx - q.dx) * k, q.dz + (nz - q.dz) * k
                    n = math.hypot(q.dx, q.dz) or 1.0
                    q.dx, q.dz = q.dx / n, q.dz / n
                step = PROBE_SPEED * dt
                q.x += q.dx * step; q.z += q.dz * step; q.travel += step
                u = min(1.0, q.travel / q.range)
                q.y = 1.6 + 4.0 * (6.0 + q.range * 0.08) * u * (1.0 - u) - 1.3 * u
                if d < capture_radius(s): self._capture(q, d)
                elif u >= 1.0:
                    q.state, q.t, q.y = "ground", 0.0, 0.3
            elif q.state == "ground":
                if d < capture_radius(s): self._capture(q, d)
                elif q.t > PROBE_GROUND_TTL: self.probes.pop(q.id, None)
            elif q.state == "pull":
                u = min(1.0, q.t / PULL_TIME)
                q.ang += (5.0 + 6.0 * u) * dt
                r = q.rad + (2.0 - q.rad) * u
                q.x = self.tx + math.sin(q.ang) * r
                q.z = self.tz + math.cos(q.ang) * r
                q.y = q.y0 + (16.0 - q.y0) * u
                if u >= 1.0:
                    self.probes.pop(q.id, None)
                    self._hit(q)
    def _capture(self, q, d):
        q.state, q.t = "pull", 0.0
        q.ang = math.atan2(q.x - self.tx, q.z - self.tz); q.rad = d; q.y0 = q.y
    def _hit(self, q):
        pl = self.players.get(q.owner)
        if pl is None: return
        ef = max(1, min(5, int(round(self.strength))))
        lo, hi = EF_WIND[ef]
        wind = random.randint(lo, hi)
        pressure = -int(round(18 + wind * 0.32 + random.uniform(-4, 4)))     # millibars below normal
        pl.hits += 1          # just a plain count of probes delivered; no points, no ranking
        self.events.append({"type": "hit", "id": pl.id, "name": pl.name,
                            "hits": pl.hits, "wind": wind, "pressure": pressure, "ef": ef,
                            "dist": int(q.launch_dist)})
        log("HIT", pl.id, repr(pl.name), "probes delivered", pl.hits, "wind", wind, "EF", ef)
    def snapshot(self):
        return {"type": "snapshot",
                "tornado": {"x": round(self.tx, 2), "z": round(self.tz, 2), "strength": round(self.strength, 2)},
                "players": [p.public() for p in self.players.values()],
                "probes": [q.public() for q in self.probes.values()]}

W = World()

def frame(payload: bytes, opcode=1):
    n = len(payload); h = bytes([0x80 | opcode])
    if n < 126: h += bytes([n])
    elif n < 65536: h += bytes([126]) + struct.pack(">H", n)
    else: h += bytes([127]) + struct.pack(">Q", n)
    return h + payload

async def read_frame(r):
    b = await r.readexactly(2)
    fin, op = b[0] & 0x80, b[0] & 0x0F
    masked, n = b[1] & 0x80, b[1] & 0x7F
    if n == 126: n = struct.unpack(">H", await r.readexactly(2))[0]
    elif n == 127: n = struct.unpack(">Q", await r.readexactly(8))[0]
    if n > 65536: raise ValueError("frame too big")
    mask = await r.readexactly(4) if masked else None
    data = await r.readexactly(n)
    if mask: data = bytes(c ^ mask[i & 3] for i, c in enumerate(data))
    return fin, op, data

VERSION = "2.0"
SEASON = 1
HERE = os.path.dirname(os.path.abspath(__file__))
STATE_FILE = os.path.join(HERE, "status_data.json")
TOKEN_FILE = os.path.join(HERE, "admin_token.txt")
ADMIN_TOKEN = ""
SERVICES = ["Game Server", "Joining", "Vehicles", "Probes", "Live Events"]
# persistent: maintenance window, issues, history (survives restarts)
S = {"maintenance": None, "issues": [], "history": [], "next_issue": 1, "live_at": 0}
WAITING = []        # sockets that asked to join before go-live: let in together at the exact second
START_TIME = time.time()

def load_state():
    try:
        with open(STATE_FILE) as f:
            d = json.load(f)
        for k in S:
            if k in d: S[k] = d[k]
    except Exception: pass

def save_state():
    try:
        tmp = STATE_FILE + ".tmp"
        with open(tmp, "w") as f: json.dump(S, f, indent=1)
        os.replace(tmp, STATE_FILE)
    except Exception as e: log("could not save state:", e)

def history(kind, title, start=None, end=None):
    S["history"].insert(0, {"kind": kind, "title": title, "start": start or time.time(), "end": end})
    del S["history"][60:]
    save_state()

def parse_time(v):
    """unix seconds, or ISO like 2026-12-14T00:00:00-05:00"""
    if v is None or v == "": return 0.0
    try: return float(v)
    except (TypeError, ValueError): pass
    return datetime.datetime.fromisoformat(str(v)).timestamp()

def set_live_at(ts):
    S["live_at"] = ts; save_state()
    W.live_at = ts
    W.prelive = ts > time.time()
    if W.prelive:
        log("SEASON %d goes live at" % SEASON, time.strftime("%Y-%m-%d %H:%M:%S %Z", time.localtime(ts)), "(doors closed until then)")
        for p in list(W.players.values()):
            send(p, down_msg())
        W.players.clear(); W.probes.clear()

def down_msg():
    if W.prelive:
        return {"type": "down", "back_at": W.live_at, "note": "SEASON %d STARTS SOON" % SEASON,
                "prelive": True, "season": SEASON}
    return {"type": "down", "back_at": W.back_at, "note": W.note}

def send(p_or_writer, obj):
    w = p_or_writer.writer if isinstance(p_or_writer, Player) else p_or_writer
    try: w.write(frame(json.dumps(obj, separators=(",", ":")).encode()))
    except Exception: pass

def num(v, lo, hi, default=0.0):
    try:
        f = float(v)
        if math.isnan(f) or math.isinf(f): return default
        return max(lo, min(hi, f))
    except Exception: return default

def admit(ctx, name, vehicle, peer=None):
    pid = W.next_id; W.next_id += 1
    sx, sz = SPAWNS[(pid - 1) % len(SPAWNS)]
    player = Player(pid, name, COLORS[(pid - 1) % len(COLORS)], float(sx), float(sz), math.pi, ctx["writer"])
    player.vehicle = vehicle
    W.players[pid] = player
    ctx["player"] = player
    send(player, {"type": "welcome", "id": pid, "color": player.color,
                  "x": player.x, "z": player.z, "heading": player.heading,
                  "season": SEASON, "version": VERSION})
    log("JOIN", pid, repr(name), vehicle, "players:", len(W.players))

# ---------------------------------------------------------------- status (JSON + web page)
def open_issues(): return [i for i in S["issues"] if not i.get("resolved")]

def service_states():
    out = {}
    m = "Maintenance" if (W.down or W.prelive) else "Operational"
    for name in SERVICES:
        st = m
        if name == "Live Events": st = "Not live yet"
        if name == "Joining" and st == "Operational" and len(W.players) >= MAX_PLAYERS: st = "Full"
        for i in open_issues():
            if i.get("service") == name: st = "Outage" if i.get("severity") == "outage" else "Degraded"
        out[name] = st
    return out

def overall():
    if any(i.get("severity") == "outage" for i in open_issues()): return "Issues"
    if W.prelive: return "Season %d Launching Soon" % SEASON
    if W.down: return "Scheduled Downtime"
    if open_issues(): return "Issues"
    return "All Systems Operational"

def status_json():
    return {"down": W.down or W.prelive, "back_at": W.live_at if W.prelive else W.back_at,
            "note": ("SEASON %d STARTS SOON" % SEASON) if W.prelive else W.note,
            "players": len(W.players), "prelive": W.prelive, "live_at": W.live_at,
            "season": SEASON, "version": VERSION, "overall": overall(), "services": service_states(),
            "issues": open_issues(), "maintenance": S["maintenance"]}

def fmt(ts):
    if not ts: return "-"
    return '<time data-t="%d">%s</time>' % (ts, time.strftime("%b %d, %I:%M %p %Z", time.localtime(ts)))

def status_page():
    ov = overall(); e = html.escape
    cls = "ok" if ov == "All Systems Operational" else ("bad" if ov == "Issues" else "warn")
    rows = ""
    for name, st in service_states().items():
        c = {"Operational": "ok", "Maintenance": "warn", "Degraded": "warn", "Full": "warn", "Outage": "bad"}.get(st, "muted")
        rows += '<div class="row"><span>%s</span><span class="pill %s">%s</span></div>' % (e(name), c, e(st))
    target = W.live_at if W.prelive else (W.back_at if W.down else 0)
    m = S["maintenance"]
    maint = ""
    if W.prelive:
        maint += '<p><b>Season %d go-live:</b> %s</p><p class="count" data-count="%d">--:--</p>' % (SEASON, fmt(W.live_at), W.live_at)
    elif W.down:
        maint += '<p><b>Servers are down right now.</b> %s</p>' % e(W.note or "")
        if W.back_at: maint += '<p>Back at: %s</p><p class="count" data-count="%d">--:--</p>' % (fmt(W.back_at), W.back_at)
    if m and m.get("end", 0) > time.time() and not (W.down and m.get("start", 0) <= time.time()):
        maint += '<p><b>Next downtime:</b> %s to %s<br>%s</p>' % (fmt(m.get("start")), fmt(m.get("end")), e(m.get("note", "")))
    if not maint: maint = '<p class="muted">Nothing scheduled.</p>'
    iss = "".join('<div class="item"><b>%s</b> <span class="pill %s">%s</span><br><span class="muted">%s &middot; since %s</span></div>'
                  % (e(i["title"]), "bad" if i.get("severity") == "outage" else "warn", "Outage" if i.get("severity") == "outage" else "Degraded",
                     e(i.get("service", "")), fmt(i.get("opened")))
                  for i in open_issues()) or '<p class="muted">No known issues.</p>'
    hist = "".join('<div class="item"><b>%s</b><br><span class="muted">%s &rarr; %s</span></div>'
                   % (e(h["title"]), fmt(h.get("start")), fmt(h.get("end")) if h.get("end") else ("ongoing" if h["kind"] != "note" else ""))
                   for h in S["history"][:20]) or '<p class="muted">No downtime or incidents recorded yet.</p>'
    return """<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="refresh" content="30"><title>Our Tornado Game - Server Status</title><style>
body{margin:0;background:#0e1116;color:#e6e9ee;font-family:system-ui,Segoe UI,Roboto,Arial,sans-serif}
.wrap{max-width:720px;margin:0 auto;padding:18px}
h1{font-size:20px;margin:6px 0 14px}h2{font-size:15px;margin:26px 0 8px;color:#9aa4b2;text-transform:uppercase;letter-spacing:.06em}
.banner{padding:18px;border-radius:10px;font-size:22px;font-weight:700}
.banner.ok{background:#15803d}.banner.warn{background:#b45309}.banner.bad{background:#b91c1c}
.card{background:#171b22;border:1px solid #262c36;border-radius:10px;padding:4px 14px}
.row{display:flex;justify-content:space-between;align-items:center;padding:12px 0;border-bottom:1px solid #262c36}.row:last-child{border:0}
.pill{font-size:13px;font-weight:600;padding:3px 10px;border-radius:99px}
.pill.ok{background:#14532d;color:#86efac}.pill.warn{background:#713f12;color:#fde68a}.pill.bad{background:#7f1d1d;color:#fecaca}.pill.muted{background:#262c36;color:#9aa4b2}
.muted{color:#9aa4b2}.item{padding:10px 0;border-bottom:1px solid #262c36}.item:last-child{border:0}
.count{font-size:40px;font-weight:800;margin:6px 0;font-variant-numeric:tabular-nums}
.facts{display:flex;gap:10px;flex-wrap:wrap;margin-top:12px}.fact{flex:1;min-width:120px;background:#171b22;border:1px solid #262c36;border-radius:10px;padding:10px 14px}
.fact b{display:block;font-size:22px}
</style></head><body><div class="wrap"><h1>Our Tornado Game &middot; Server Status</h1>
<div class="banner %s">%s</div>
<div class="facts"><div class="fact"><span class="muted">Players online now</span><b>%d</b></div>
<div class="fact"><span class="muted">Season</span><b>%d</b></div><div class="fact"><span class="muted">Game version</span><b>%s</b></div></div>
<h2>Services</h2><div class="card">%s</div>
<h2>Scheduled maintenance</h2><div class="card">%s</div>
<h2>Known issues</h2><div class="card">%s</div>
<h2>Recent history</h2><div class="card">%s</div>
<p class="muted" style="margin-top:22px">This page refreshes by itself about every 30 seconds. Checked %s.</p>
</div><script>
function p(n){return(n<10?"0":"")+n}
function tick(){document.querySelectorAll("[data-count]").forEach(function(el){var s=Math.ceil(+el.dataset.count-Date.now()/1000);
if(s<=0){el.textContent="ANY MOMENT";return}var h=Math.floor(s/3600),m=Math.floor(s%%3600/60);el.textContent=(h?h+":":"")+p(m)+":"+p(s%%60)})}
document.querySelectorAll("time[data-t]").forEach(function(el){var d=new Date(+el.dataset.t*1000);
el.textContent=d.toLocaleString([], {month:"short",day:"numeric",hour:"numeric",minute:"2-digit",timeZoneName:"short"})});
tick();setInterval(tick,1000);</script></body></html>""" % (cls, e(ov), len(W.players), SEASON, VERSION, rows, maint, iss, hist, fmt(time.time()))

def admin(path, body):
    """Muse-only controls. Returns a dict. All need the admin token (see admin.py)."""
    if path == "/admin/live-at":
        ts = parse_time(body.get("at"))
        set_live_at(ts)
        return {"ok": True, "live_at": ts, "prelive": W.prelive}
    if path == "/admin/down":
        on = bool(body.get("on", True))
        if on and not W.down:
            W.down = True; W.back_at = parse_time(body.get("back_at")); W.note = str(body.get("note", ""))
            history("downtime", "Downtime: " + (W.note or "servers down for an update"))
            for p in list(W.players.values()): send(p, down_msg())
            W.players.clear(); W.probes.clear()
            log("DOWN on", W.note)
        elif not on and W.down:
            W.down = False; W.back_at = 0; W.note = ""
            for h in S["history"]:
                if h["kind"] == "downtime" and not h.get("end"): h["end"] = time.time()
            save_state(); log("DOWN off")
        return {"ok": True, "down": W.down}
    if path == "/admin/maintenance":
        if body.get("clear"): S["maintenance"] = None
        else: S["maintenance"] = {"start": parse_time(body.get("start")), "end": parse_time(body.get("end")),
                                  "note": str(body.get("note", "")), "started": False}
        save_state(); return {"ok": True, "maintenance": S["maintenance"]}
    if path == "/admin/issue":
        i = {"id": S["next_issue"], "title": str(body.get("title", "Issue"))[:200],
             "service": body.get("service") if body.get("service") in SERVICES else "Game Server",
             "severity": "outage" if body.get("severity") == "outage" else "degraded",
             "opened": time.time(), "resolved": None}
        S["next_issue"] += 1; S["issues"].append(i); save_state()
        return {"ok": True, "issue": i}
    if path == "/admin/issue/resolve":
        for i in S["issues"]:
            if i["id"] == int(body.get("id", -1)) and not i.get("resolved"):
                i["resolved"] = time.time()
                history("incident", "Issue fixed: %s (%s)" % (i["title"], i["service"]), i["opened"], i["resolved"])
                return {"ok": True, "issue": i}
        return {"ok": False, "error": "no open issue with that id"}
    return {"ok": False, "error": "unknown admin path"}

def http_reply(writer, code, ctype, body):
    writer.write(("HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-store\r\n"
                  "Access-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n" % (code, ctype, len(body))).encode() + body)

async def handle(reader, writer):
    peer = writer.get_extra_info("peername")
    ctx = {"player": None, "writer": writer, "name": None, "vehicle": "dominator"}
    try:
        head = await asyncio.wait_for(reader.readuntil(b"\r\n\r\n"), 10)
        lines = head.decode("latin1").split("\r\n")
        parts = lines[0].split(" ")
        method = parts[0]
        path = (parts[1] if len(parts) > 1 else "/").split("?")[0]
        hdr = {}
        for l in lines[1:]:
            if ":" in l:
                k, v = l.split(":", 1); hdr[k.strip().lower()] = v.strip()
        if hdr.get("upgrade", "").lower() != "websocket":
            if path == "/status":
                http_reply(writer, "200 OK", "application/json", json.dumps(status_json()).encode())
            elif path.startswith("/admin/"):
                if method != "POST" or not ADMIN_TOKEN or not secrets.compare_digest(hdr.get("x-admin-token", ""), ADMIN_TOKEN):
                    http_reply(writer, "403 Forbidden", "application/json", b'{"ok":false,"error":"forbidden"}')
                else:
                    n = min(int(hdr.get("content-length", "0") or 0), 65536)
                    raw = await asyncio.wait_for(reader.readexactly(n), 10) if n else b"{}"
                    try: body = json.loads(raw.decode() or "{}")
                    except Exception: body = {}
                    try: res = admin(path, body if isinstance(body, dict) else {})
                    except Exception as ex: res = {"ok": False, "error": str(ex)}
                    log("ADMIN", path, res.get("ok"))
                    http_reply(writer, "200 OK", "application/json", json.dumps(res).encode())
            elif path == "/":
                http_reply(writer, "200 OK", "text/html; charset=utf-8", status_page().encode())
            else:
                http_reply(writer, "404 Not Found", "text/plain", b"Not found.\n")
            await writer.drain(); return
        acc = base64.b64encode(hashlib.sha1(hdr["sec-websocket-key"].encode() + GUID).digest()).decode()
        writer.write(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                      "Sec-WebSocket-Accept: %s\r\n\r\n" % acc).encode())
        await writer.drain()
        if W.down or W.prelive:
            send(writer, down_msg())
        buf = b""
        while True:
            fin, op, data = await asyncio.wait_for(read_frame(reader), 60)
            if op == 8: break
            if op == 9: writer.write(frame(data, 10)); continue
            if op == 10: continue
            if op in (1, 2): buf = data
            elif op == 0: buf += data
            if not fin: continue
            try: msg = json.loads(buf.decode("utf-8"))
            except Exception: continue
            if not isinstance(msg, dict): continue
            t = msg.get("type")          # "wait" = keep-alive from a client on the countdown screen
            player = ctx["player"]
            if t == "join" and player is None:
                name = str(msg.get("name", "Chaser")).strip()[:16] or "Chaser"
                veh = str(msg.get("vehicle", "dominator"))
                veh = veh if veh in ("dominator", "tiv1", "tiv2") else "dominator"
                ctx["name"], ctx["vehicle"] = name, veh
                if W.prelive:
                    send(writer, down_msg())
                    if ctx not in WAITING and len(WAITING) < 64:
                        WAITING.append(ctx); log("WAITING for go-live:", repr(name), "waiting:", len(WAITING))
                    continue
                if W.down or len(W.players) >= MAX_PLAYERS:
                    send(writer, {"type": "down", "back_at": W.back_at,
                                  "note": W.note or "The world is full right now - try again soon!"})
                    continue
                admit(ctx, name, veh, peer)
            elif t == "state" and player is not None:
                lim = WORLD / 2
                player.x = num(msg.get("x"), -lim, lim, player.x)
                player.z = num(msg.get("z"), -lim, lim, player.z)
                player.heading = num(msg.get("heading"), -1e6, 1e6, player.heading)
                player.speed = num(msg.get("speed"), -100, 100, 0.0)
                player.anchored = bool(msg.get("anchored", False))
            elif t == "probe" and player is not None:
                if W.launch(player): log("PROBE", player.id, repr(player.name))
    except (asyncio.IncompleteReadError, asyncio.TimeoutError, ConnectionError, asyncio.LimitOverrunError, KeyError, ValueError):
        pass
    finally:
        if ctx in WAITING: WAITING.remove(ctx)
        player = ctx["player"]
        if player is not None and W.players.get(player.id) is player:
            W.players.pop(player.id, None)
            log("LEAVE", player.id, repr(player.name), "players:", len(W.players))
        try: writer.close()
        except Exception: pass

def clock_tasks():
    """Things that happen at exact wall-clock times."""
    now = time.time()
    if W.prelive and now >= W.live_at:
        W.prelive = False
        log("=== SEASON %d IS LIVE === letting in %d waiting player(s)" % (SEASON, len(WAITING)))
        history("note", "Season %d went live" % SEASON, W.live_at, None)
        for ctx in list(WAITING):
            if len(W.players) < MAX_PLAYERS and not W.down: admit(ctx, ctx["name"], ctx["vehicle"])
        WAITING.clear()
    m = S["maintenance"]
    if m:
        if not m.get("started") and m["start"] <= now < m["end"]:
            m["started"] = True
            admin("/admin/down", {"on": True, "back_at": m["end"], "note": m.get("note") or "Scheduled maintenance"})
        elif now >= m["end"]:
            if m.get("started"): admin("/admin/down", {"on": False})
            S["maintenance"] = None; save_state()

async def ticker():
    last = time.monotonic(); last_log = 0
    while True:
        await asyncio.sleep(1.0 / SNAP_HZ)
        now = time.monotonic(); W.step(min(0.25, now - last)); last = now
        clock_tasks()
        if W.events and W.players:
            for ev in W.events:
                ed = frame(json.dumps(ev, separators=(",", ":")).encode())
                for p in list(W.players.values()):
                    try: p.writer.write(ed)
                    except Exception: pass
        W.events = []
        if W.players:
            data = frame(json.dumps(W.snapshot(), separators=(",", ":")).encode())
            for p in list(W.players.values()):
                try:
                    if p.writer.transport.get_write_buffer_size() < 262144: p.writer.write(data)
                except Exception: pass
        if now - last_log > 10:
            last_log = now
            log("tornado %.0f,%.0f EF%.1f players %s%s" % (W.tx, W.tz, W.strength,
                [(p.name, round(p.x), round(p.z)) for p in W.players.values()],
                (" PRELIVE waiting %d, %ds to go" % (len(WAITING), W.live_at - time.time())) if W.prelive else ""))

async def main():
    global ADMIN_TOKEN
    ap = argparse.ArgumentParser()
    ap.add_argument("--host", default="127.0.0.1"); ap.add_argument("--port", type=int, default=8770)
    ap.add_argument("--live-at", default="", help='season go-live time, e.g. "2026-12-14T00:00:00-05:00"; '
                    'before it, players see a SEASON STARTS IN countdown and are all let in at that exact second')
    ap.add_argument("--state-file", default="", help="where issues/history are kept (default status_data.json beside this file)")
    a = ap.parse_args()
    global STATE_FILE
    if a.state_file: STATE_FILE = os.path.abspath(a.state_file)
    load_state()
    try:
        ADMIN_TOKEN = open(TOKEN_FILE).read().strip()
    except Exception:
        ADMIN_TOKEN = secrets.token_hex(24)
        fd = os.open(TOKEN_FILE, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        os.write(fd, ADMIN_TOKEN.encode()); os.close(fd)
    for h in S["history"]:                       # a downtime left open by a restart ends now
        if h["kind"] == "downtime" and not h.get("end"): h["end"] = time.time()
    if a.live_at: set_live_at(parse_time(a.live_at))
    elif S.get("live_at", 0) > time.time(): set_live_at(S["live_at"])
    srv = await asyncio.start_server(handle, a.host, a.port)
    log("Our Tornado Game server V2 on ws://%s:%d  (status page: http://%s:%d/  JSON: /status)" % (a.host, a.port, a.host, a.port))
    asyncio.create_task(ticker())
    async with srv: await srv.serve_forever()

if __name__ == "__main__":
    try: asyncio.run(main())
    except KeyboardInterrupt: pass
