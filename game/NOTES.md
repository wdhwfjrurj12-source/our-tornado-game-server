# Our Tornado Game - version 2 (Season 1) - notes
Written 2026-12-13 about 21:05 EST. Status: core game, go-live countdown and status page are built and tested on Muse's machine. Videos and the season-ending live event are NOT done yet.

## What works (tested on Muse's Linux machine, test port 8771)
- PASS  New pack loads with `--main-pack tornado-v2.pck` (Linux Godot 4.3)
- PASS  Join screen, typing a name, picking a vehicle and JOIN by real mouse/keyboard input
- PASS  Driving with W (hand input), autopilot driving
- PASS  SPACE anchor on and off (skirts and spikes drop, "ANCHORED" text)
- PASS  Probe with F: launch, pulled in, hit, readings panel
- PASS  Inside view of the funnel after a hit (7 seconds, then back to the car)
- PASS  Two players at once: each sees the other, the other's vehicle type, both players' probe hits and counts
- PASS  All three vehicles (Dominator, TIV 1, TIV 2) join and play
- PASS  "SEASON 1 STARTS IN m:ss" countdown; two waiting players let in at the exact second (log: live 01:58:11 UTC, both JOIN 01:58:11)
- PASS  Servers-down screen with countdown, and both players rejoin by themselves afterwards
- PASS  Status page at / and JSON at /status (curl); issue add/resolve, downtime, maintenance window, history saved to a file
- PASS  Admin controls refuse a request without the token
- NOT TESTED  The Windows exe loading the pack (cannot run Windows here)
- NOT TESTED  Left mouse click to fire, V key, G key by hand (code is there; F and the automatic inside view were tested)
- NOT TESTED  Status page in a real browser / on a phone (no browser available to this task; page text checked with curl only, no screenshot)
- NOT TESTED  A scheduled maintenance window actually starting and ending by the clock (the manual down on/off was tested)
- NOT TESTED  Tossing by the tornado in v2, speed on a real graphics card
- NOT DONE   Live event "The Big One", season map change, in-world countdown beam
- NOT DONE   Walkthrough video, behind-the-scenes video, Season 1 trailer, gameplay video

## What's different from the old game
- Three storm-chaser vehicles to pick from instead of the box car: Dominator, TIV 1, TIV 2. Hand-built in code by Muse as look-alikes. NOT downloaded real models.
- Probes: F or left click shoots a probe toward the tornado; if the tornado pulls it in you get wind speed, pressure, EF rating.
- Inside view: camera inside the funnel after your probe goes in, or press V.
- New graphics: shader funnel, flying debris, dust, storm clouds, rain, lightning, shadows, houses with lit windows, trees, power poles, road markings, headlights.
- Player list shows a plain "probes delivered" count per player. No ranking, no points, nothing to buy, nothing locked.
- Season 1 countdown screen and exact-second start.
- Server status page.
- If the server drops you mid-game, the game now goes to the down screen and gets back in by itself.
- Autopilot now chases the tornado and fires probes.
- No sound (same as the old game).

## Controls
W A S D / arrows drive, F or left click probe, V inside view, SPACE anchor, G graphics low/high.
Options after `--`: `--server=wss://ADDRESS` (or GAME_SERVER), `--name=`, `--vehicle=dominator|tiv1|tiv2`, `--autojoin`, `--autopilot`, `--lowgfx`.

## Files
- `tornado-v2.pck` - the new game pack (rebuild: `GODOT --headless --script make_pack.gd` from this folder after any script change)
- `project/` - main.gd, arrow.gd, main.tscn, project.godot, CREDITS.txt
- `../server/tornado_server_v2.py` - v2 server; `../server/admin.py` - Muse's controls
- `PLAY-TORNADO-V2.bat.template` - launcher for his PC; replace ADDRESS

## How he plays it (Windows)
Put `tornado-v2.pck` and the .bat next to `OurTornadoGame.exe`; the .bat runs
`OurTornadoGame.exe --main-pack tornado-v2.pck -- --server=wss://ADDRESS`.
Untested risk: the exe has the old game packed inside it. Godot is expected to use `--main-pack` first, but this was not tried on Windows. The old v1 server does not understand v2 and the old game does not understand the v2 server's extras; use v2 pack with v2 server.

## Running the server
`python3 tornado_server_v2.py --host 127.0.0.1 --port PORT --live-at "2026-12-14T00:00:00-05:00"`
- Before the live time: players who connect see SEASON 1 STARTS IN and wait; at that second all are let in. Without `--live-at` the server is open at once. The live time is remembered in `status_data.json`.
- Status page: `http://127.0.0.1:PORT/` (same public address as the game once tunnelled/hosted, https). JSON: `/status`.
- History, issues, maintenance are kept in `server/status_data.json` (or `--state-file PATH`).
- Controls (same machine only, uses `server/admin_token.txt`, made on first start):
  - `python3 admin.py --port PORT live-at 2026-12-14T00:00:00-05:00`
  - `python3 admin.py --port PORT down on --note "text" --back-at ISO_TIME` / `down off`
  - `python3 admin.py --port PORT maintenance START_ISO END_ISO --note "text"` / `maintenance clear`
  - `python3 admin.py --port PORT issue add "title" --service Probes --severity degraded|outage` / `issue resolve ID`
  - `python3 admin.py --port PORT status`
- Admin requests come in on the same port as the game, so they need the token header; without it the answer is 403.
- Setting a new live time or going down sends everyone currently playing to the countdown/down screen.
- Status rows: Game Server, Joining, Vehicles, Probes, Live Events (shows "Not live yet" because the event is not built).

## Muse's own design guesses
Probe speed/range/cooldown (1.2 s, 3 in the air), pull and capture distances, the wind/pressure numbers (from an EF table plus random), the 7 second inside view, how the vehicles look, autopilot behaviour, all status page wording. Tornado path/strength and spawn spots are guesses carried over from the rebuilt v1 server.

## Vehicle models
One web search (results only, pages not opened): TIV 2 / Dominator files found were 3D-print files with personal-use or non-commercial licences, and one Sketchfab Dominator marked CC Attribution but described as taken from another game and needing a sign-in to download. None was clearly free without sign-in, so the vehicles are hand-built.
- https://sketchfab.com/3d-models/tornado-intercept-dominator-3-73441b9a50cf48e08986dd70320941cc
- https://www.printables.com/model/1888039-tiv-2
- https://makerworld.com/en/models/2932317-tiv-2-deployable-tornado-intercept-vehicle-2

## Known weak spots (seen in screenshots)
- From the car the funnel is thin and pale; dust and debris show better than the funnel itself.
- The vehicle is small on screen and the TIVs look dark.
- Rain streaks near the camera are large.
- Muse's machine has no graphics card: 2-3 frames a second at 1280x720, 6-17 at low settings. This says nothing about his PC.

## Update 2026-12-13 about 21:40 EST (second pass)
- Graphics fixes, pack rebuilt 21:31 EST (66,048 bytes): funnel is now big, near-black and wider with a wider dust and debris cloud, drawn without fog; sky a bit lighter so it stands out; camera closer and lower; TIV 1 / TIV 2 / Dominator brighter; rain streaks thinner, shorter and further from the camera.
- Re-tested after the change (test port 8771): join by hand (name typed, TIV 2 clicked, JOIN), W/A/D by hand, SPACE anchor on/off, probe + hit + readings + inside view (autopilot), two players, countdown + same-second go-live, servers down + self reconnect: all PASS. Tossing by the tornado was seen working ("WHOA! THE TORNADO TOSSED YOU").
- Status page: history reloads after a server restart PASS; issue label shows ("Degraded / Probes") PASS (page text via curl, still no real browser).
- Videos made (960x540, H.264, no sound): Season 1 trailer 67.5 s, test walkthrough 3 min 59 s, behind the scenes 1 min 56 s, in ~/workspace/your_files/muse-computer/. Recorded in low graphics mode at 640x360; gameplay is choppy (about 5-9 frames a second on this machine).
- Server file tornado_server_v2.py NOT changed in this pass.
- Still NOT DONE: season-ending live event / map change. Still NOT TESTED: Windows, a real graphics card, left click / V / G by hand, scheduled maintenance by the clock.
- By-hand F press in the walkthrough fired from too far (202+ m) and the probe fell short; all hits shown are from autopilot.
