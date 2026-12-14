# Our Tornado Game: recovered protocol and rebuilt server (2026-12-13)

Source: the client's own compiled script inside OurTornadoGame.exe (Godot 4.3 pack, `res://main.gdc`),
decoded to readable text in `recovered/main.gd` (740 lines) and `recovered/arrow.gd` with `recovered/decode_gdc.py`.
Spacing of the recovered text is approximate; names, strings and numbers are exact.
The original exe and zip were not changed.

## How the client picks its server (RECOVERED)
- Default baked in: `wss://b4a8a1972e0560.app.lhr.life` (dead, HTTP 502 on 2026-12-13).
- Command-line user arg `--server=<url>` (after Godot's `--` separator) replaces it.
- Environment variable `GAME_SERVER=<url>` replaces it too, and wins over `--server=`.
- Other user args: `--name=<name>`, `--autojoin`, `--autopilot`, `--driveto=x,z`, `--testdrive`,
  `--lifetime=<seconds>`, `--screenshot=<png path>`.
- There is no in-game box for typing a server address.

## Messages (RECOVERED; JSON text frames over one websocket)
Client -> server
- `{"type":"join","name":<string, max 16>}` once after the socket opens.
- `{"type":"state","x","z","heading","speed","anchored"}` about 15 times a second after joining.

Server -> client
- `{"type":"welcome","id":int,"color":int 0xRRGGBB,"x":float,"z":float,"heading":float}`
- `{"type":"snapshot","tornado":{"x","z","strength"},"players":[{"id","name","color","x","z","heading","anchored"}...]}`
  The client removes any car that is missing from the latest snapshot. The list includes the receiving
  player (shown as "(you)").
- `{"type":"down","back_at":unix seconds or 0,"note":string}` shows the "servers down" screen.

HTTP: `GET /status` on the same host (wss->https, ws->http) -> `{"down":bool,"back_at":number,"note":string}`.
Only used while the "down" screen is showing or after a failed connection.

Client-side only (the server does not decide these): driving physics, collisions, being tossed
(when not anchored and closer than 16 + 4*strength metres to the tornado), anchoring (SPACE),
tornado size (0.7 + 0.25*strength), EF label = strength rounded and clamped 1..5. World is 380 x 380.

## Rebuilt server: `server/tornado_server.py` (Python standard library only)
`python3 tornado_server.py --host 127.0.0.1 --port 8770`; websocket on any path, `/status` on the same port.

## GUESSES (the old server's behaviour cannot be known from the client)
1. Tornado movement: wanders between random points at 5 + strength m/s, starting at the client's default (60, -60).
2. Tornado strength: drifts between 1 and 5 at up to 0.15 per second.
3. Spawn points: 8 fixed spots on the middle road, heading PI (client default is (0,10), heading PI).
4. Car colours: a fixed list of 8, by join order. Ids count up from 1.
5. Snapshot rate 15 per second. Extra "speed" field per player (client ignores it).
6. 16-player limit; over the limit the server sends "down" with a "world is full" note.
7. Idle sockets dropped after 60 s without any frame. Duplicate names allowed.
8. `/status` also returns a "players" count (client ignores it).
9. No score, saved data or chat: the client has none of these.

## Tested on Muse's machine (Linux Godot 4.3 running the same pack, server on 127.0.0.1:8770)
- Join as "Muse": client log `[GAME] joined as Muse id 1 spawn (0, 0, 10)`; server log `JOIN 1 'Muse'`.
- Moving: client position lines changed every 2 s and the server log showed the same car moving.
- Two players: both client logs show `[GAME] REMOTE SEEN`; player list showed both; second car in the screenshot.
- Tornado visible and tossing: `[GAME] TOSSED by the tornado!` 7 times in client3.log; screenshot shows the funnel and banner.
- `/status` answered with curl.

Client command used:
`DISPLAY=:98 ~/workspace/tools/godot/Godot_v4.3-stable_linux.x86_64 --main-pack game.pck --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 -- --server=ws://127.0.0.1:8770 --name=Muse --autojoin --autopilot`

## NOT tested
- The Windows exe itself with `--server=` / `GAME_SERVER` (same script; not run on Windows).
- Any public address or tunnel, `wss://` (TLS), more than 2 players, long uptime.
- The "down" screen, the client's own `/status` fetch, the full-world path.
- Driving by hand with keys (only the client's built-in autopilot and drive-to were used). Anchoring was not exercised.
- Do not stop processes with `pkill -f`; it kills the calling shell here.
