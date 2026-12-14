extends Node3D
# OUR TORNADO GAME - VERSION 2 (rebuilt by Muse, 2026-12-13)
# New: probes you shoot at the tornado, inside-the-funnel camera, storm graphics,
# three storm chasing vehicles. Still talks to the same kind of server (see NOTES.md).
const WORLD: = 380.0
const FUNNEL_H: = 46.0
const ArrowControl: = preload("res://arrow.gd")
const VEHICLES: = ["dominator", "tiv1", "tiv2"]
const VEHICLE_NAMES: = {"dominator": "DOMINATOR", "tiv1": "TIV 1", "tiv2": "TIV 2"}
const PROBE_COOLDOWN: = 1.2
const INSIDE_TIME: = 7.0

const FUNNEL_SHADER: = """
shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_never, blend_mix, fog_disabled;
uniform float t = 0.0;
uniform float spin = 1.0;
uniform float alpha = 0.7;
uniform vec3 dark = vec3(0.015, 0.017, 0.022);
uniform vec3 light = vec3(0.17, 0.18, 0.21);
uniform float dirt = 0.0;
uniform float flash = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p, float per) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float x0 = mod(i.x, per); float x1 = mod(i.x + 1.0, per);
	float a = hash(vec2(x0, i.y)); float b = hash(vec2(x1, i.y));
	float c = hash(vec2(x0, i.y + 1.0)); float d = hash(vec2(x1, i.y + 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
void vertex() {
	float h = UV.y;
	float amp = sin(3.14159 * h) * 2.0;
	VERTEX.x += sin(t * 0.7 + h * 3.0) * amp;
	VERTEX.z += cos(t * 0.55 + h * 2.3) * amp;
}
void fragment() {
	float h = UV.y;
	float u = UV.x + h * 0.9 - t * 0.11 * spin;
	float n = noise(vec2(u * 8.0, h * 7.0 - t * 0.5), 8.0) * 0.6
		+ noise(vec2(u * 16.0 + 3.0, h * 15.0 - t * 0.9), 16.0) * 0.3
		+ noise(vec2(u * 32.0, h * 30.0 - t * 1.3), 32.0) * 0.1;
	float streak = 0.5 + 0.5 * sin((u * 24.0 + h * 10.0) * 6.2831 / 8.0);
	n = mix(n, n * streak * 1.4, 0.35);
	vec3 c = mix(dark, light, smoothstep(0.2, 0.85, n));
	c = mix(c, c * vec3(0.75, 0.6, 0.45), dirt * (1.0 - smoothstep(0.0, 0.4, h)));
	c += vec3(0.8, 0.85, 1.0) * flash * 0.6;
	float rim = abs(dot(normalize(NORMAL), vec3(0.0, 0.0, 1.0)));
	c *= 0.7 + 0.3 * rim;
	ALBEDO = c;
	float a = alpha * (0.8 + 0.2 * smoothstep(0.25, 0.7, n));
	a *= smoothstep(0.0, 0.04, h) * (1.0 - smoothstep(0.93, 1.0, h));
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

const CLOUD_SHADER: = """
shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_never, blend_mix;
uniform float t = 0.0;
uniform float flash = 0.0;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz * 0.012 + vec2(t * 0.02, t * 0.013);
	float n = noise(p) * 0.5 + noise(p * 2.3) * 0.3 + noise(p * 5.1) * 0.2;
	vec3 c = mix(vec3(0.07, 0.08, 0.1), vec3(0.3, 0.33, 0.37), smoothstep(0.25, 0.8, n));
	c += vec3(0.75, 0.8, 1.0) * flash * (0.3 + n);
	ALBEDO = c;
	ALPHA = 0.97;
}
"""

const GROUND_SHADER: = """
shader_type spatial;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float n = noise(wp.xz * 0.045) * 0.6 + noise(wp.xz * 0.21) * 0.3 + noise(wp.xz * 1.7) * 0.1;
	vec3 c = mix(vec3(0.16, 0.3, 0.13), vec3(0.34, 0.47, 0.2), n);
	c = mix(c, vec3(0.42, 0.4, 0.22), smoothstep(0.72, 0.9, noise(wp.xz * 0.02 + 9.0)) * 0.6);
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
"""

var camera: Camera3D
var env: Environment
var sun: DirectionalLight3D
var tornado_node: Node3D
var funnel_mats: Array = []
var inner_wall: MeshInstance3D
var eye_disc: MeshInstance3D
var debris: Array = []
var dust: CPUParticles3D
var rain: CPUParticles3D
var cloud_mat: ShaderMaterial
var wall_cloud: MeshInstance3D
var bolt: Node3D
var flash_t: = 0.0
var flash_next: = 5.0
var flash_level: = 0.0
var low_gfx: = false
var tornado_pos: = Vector3(60, 0, -60)
var tornado_strength: = 1.0
var ws: = WebSocketPeer.new()
var ws_started: = false
var joined: = false
var my_id: = -1
var server_url: = "wss://b4a8a1972e0560.app.lhr.life"
var my_name: = "Chaser"
var my_vehicle: = "dominator"
var my_color: = Color(0.85, 0.2, 0.15)
var car: Node3D = null
var car_pos: = Vector3(0, 0, 10)
var car_y: = 0.0
var heading: = PI
var speed: = 0.0
var anchored: = false
var toss: Dictionary = { }
var toss_spin: = 0.0
var colliders: Array =[]
const CAR_R: = 1.8
var steer_smooth: = 0.0
var cam_heading: = 0.0
var cam_init: = false
var ap_last_pos: = Vector2.ZERO
var ap_move_acc: = 0.0
var ap_check_t: = 0.0
var ap_reverse_t: = 0.0
var ap_side: = 1.0
var remotes: = { }
var probes: = { }
var probe_cool: = 0.0
var my_hits: = 0
var inside_t: = -1.0
var inside_reading: Dictionary = { }
var feed: Array = []
var send_acc: = 0.0
var elapsed: = 0.0
var log_acc: = 0.0
var arg_name: = ""
var arg_autojoin: = false
var arg_testdrive: = false
var arg_autopilot: = false
var arg_driveto: = false
var arg_driveto_pos: = Vector2.ZERO
var arg_lifetime: = 0.0
var arg_screenshot: = ""
var arg_shotat: = 2.6
var arg_insideat: = -1.0
var screenshot_done: = false
var join_panel: Control
var name_edit: LineEdit
var join_status: Label
var veh_buttons: = { }
var down_panel: Control
var down_note_label: Label
var down_count_label: Label
var down_status_label: Label
var down_title_label: Label
var down_prelive: = false
var down_season: = 1
var wait_ping: = 0.0
var down_active: = false
var down_back_at: = 0.0
var down_retry_t: = 0.0
var join_attempt: = false
var http_req: HTTPRequest
var http_in_flight: = false
var hud: CanvasLayer
var player_list_label: Label
var tornado_dist_label: Label
var tornado_arrow: Control
var anchored_label: Label
var tossed_label: Label
var probe_label: Label
var feed_label: Label
var reading_panel: PanelContainer
var reading_label: Label
var reading_t: = 0.0
var inside_panel: PanelContainer
var inside_label: Label
var soft_tex: GradientTexture2D

func _ready()-> void:
	_parse_args()
	_build_environment()
	_build_ground()
	_build_tornado()
	_build_weather()
	_build_ui()
	if arg_autojoin:
		join_game()
	print("[GAME] v2 ready. server=", server_url, " vehicle=", my_vehicle)

func _parse_args()-> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--name="):
			arg_name = a.trim_prefix("--name=")
		elif a.begins_with("--server="):
			server_url = a.trim_prefix("--server=")
		elif a.begins_with("--vehicle="):
			var v: = a.trim_prefix("--vehicle=").to_lower().replace(" ", "").replace("-", "")
			if v in VEHICLES:
				my_vehicle = v
		elif a == "--autojoin":
			arg_autojoin = true
		elif a == "--testdrive":
			arg_testdrive = true
		elif a == "--autopilot":
			arg_autopilot = true
		elif a == "--lowgfx":
			low_gfx = true
		elif a.begins_with("--driveto="):
			var parts: = a.trim_prefix("--driveto=").split(",")
			if parts.size()== 2:
				arg_driveto = true
				arg_driveto_pos = Vector2(parts[0].to_float(), parts[1].to_float())
		elif a.begins_with("--lifetime="):
			arg_lifetime = a.trim_prefix("--lifetime=").to_float()
		elif a.begins_with("--screenshot="):
			arg_screenshot = a.trim_prefix("--screenshot=")
		elif a.begins_with("--shotat="):
			arg_shotat = a.trim_prefix("--shotat=").to_float()
		elif a.begins_with("--insideat="):
			arg_insideat = a.trim_prefix("--insideat=").to_float()
	if OS.has_environment("GAME_SERVER"):
		server_url = OS.get_environment("GAME_SERVER")

# ---------------------------------------------------------------- helpers
func _mat(color: Color, alpha: = 1.0, rough: = 0.85, metal: = 0.0)-> StandardMaterial3D:
	var m: = StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.roughness = rough
	m.metallic = metal
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _glow(color: Color, energy: = 2.0)-> StandardMaterial3D:
	var m: = StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material)-> MeshInstance3D:
	var mi: = MeshInstance3D.new()
	var bm: = BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _cyl(parent: Node, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, segs: = 16)-> MeshInstance3D:
	var mi: = MeshInstance3D.new()
	var cm: = CylinderMesh.new()
	cm.top_radius = r_top ; cm.bottom_radius = r_bot ; cm.height = h
	cm.radial_segments = segs ; cm.rings = 1
	mi.mesh = cm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _sphere(parent: Node, r: float, pos: Vector3, mat: Material, half: = false)-> MeshInstance3D:
	var mi: = MeshInstance3D.new()
	var sm: = SphereMesh.new()
	sm.radius = r ; sm.height = r if half else r * 2.0
	sm.is_hemisphere = half
	sm.radial_segments = 16 ; sm.rings = 8
	mi.mesh = sm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

# A box whose top can be smaller and shifted: used for sloped armour.
# bottom: width bw, length bl at height y0 ; top: width tw, length tl at y1, top centre shifted by tz.
func _slab(parent: Node, bw: float, bl: float, y0: float, tw: float, tl: float, y1: float, tz: float, pos: Vector3, mat: Material)-> MeshInstance3D:
	var v: = [
		Vector3(-bw / 2, y0, -bl / 2), Vector3(bw / 2, y0, -bl / 2), Vector3(bw / 2, y0, bl / 2), Vector3(-bw / 2, y0, bl / 2),
		Vector3(-tw / 2, y1, tz - tl / 2), Vector3(tw / 2, y1, tz - tl / 2), Vector3(tw / 2, y1, tz + tl / 2), Vector3(-tw / 2, y1, tz + tl / 2)]
	var faces: = [[0, 1, 2, 3], [7, 6, 5, 4], [4, 5, 1, 0], [5, 6, 2, 1], [6, 7, 3, 2], [7, 4, 0, 3]]
	var st: = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in faces:
		var a: Vector3 = v[f[0]] ; var b: Vector3 = v[f[1]] ; var c: Vector3 = v[f[2]] ; var d: Vector3 = v[f[3]]
		var n: = (c - a).cross(b - a).normalized()
		for p in [a, b, c, a, c, d]:
			st.set_normal(n)
			st.add_vertex(p)
	var mi: = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _funnel_r(h: float)-> float:
	return 5.0 + 23.0 * pow(h, 1.6)

func _sway(h: float)-> Vector2:
	var amp: = sin(PI * h) * 2.0
	return Vector2(sin(elapsed * 0.7 + h * 3.0), cos(elapsed * 0.55 + h * 2.3)) * amp

func _funnel_mesh(scale_r: float, add_r: float)-> ArrayMesh:
	var st: = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: = 22
	var segs: = 28
	for i in range(rings):
		for j in range(segs):
			var quad: = [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]]
			for q in quad:
				var h: float = float(q[0]) / rings
				var a: float = float(q[1]) / segs * TAU
				var r: = _funnel_r(h) * scale_r + add_r
				st.set_uv(Vector2(float(q[1]) / segs, h))
				st.set_normal(Vector3(sin(a), 0.25, cos(a)).normalized())
				st.add_vertex(Vector3(sin(a) * r, h * FUNNEL_H, cos(a) * r))
	return st.commit()

# ---------------------------------------------------------------- world
func _build_environment()-> void:
	var we: = WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.33, 0.38)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.68, 0.78)
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = Color(0.3, 0.33, 0.38)
	env.fog_density = 0.006
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = 0.75
	sun.light_color = Color(0.86, 0.9, 1.0)
	sun.shadow_enabled = not low_gfx
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	camera = Camera3D.new()
	camera.position = Vector3(16, 9, 26)
	camera.far = 700.0
	camera.fov = 70.0
	add_child(camera)
	camera.look_at(Vector3(0, 1, 0))
	camera.current = true
	soft_tex = GradientTexture2D.new()
	var g: = Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	soft_tex.gradient = g
	soft_tex.fill = GradientTexture2D.FILL_RADIAL
	soft_tex.fill_from = Vector2(0.5, 0.5)
	soft_tex.fill_to = Vector2(1.0, 0.5)
	soft_tex.width = 64 ; soft_tex.height = 64

func _build_ground()-> void:
	var ground: = MeshInstance3D.new()
	var pm: = PlaneMesh.new()
	pm.size = Vector2(WORLD * 2.4, WORLD * 2.4)
	ground.mesh = pm
	var gm: = ShaderMaterial.new()
	var gs: = Shader.new()
	gs.code = GROUND_SHADER
	gm.shader = gs
	ground.material_override = gm
	add_child(ground)
	var road_mat: = _mat(Color(0.13, 0.135, 0.15), 1.0, 0.7)
	var line_mat: = _mat(Color(0.85, 0.78, 0.35))
	_road(10, WORLD, 0, 0, road_mat, line_mat); _road(WORLD, 10, 0, 0, road_mat, line_mat)
	_road(8, WORLD, -80, 0, road_mat, line_mat); _road(8, WORLD, 80, 0, road_mat, line_mat)
	_road(WORLD, 8, 0, -80, road_mat, line_mat); _road(WORLD, 8, 0, 80, road_mat, line_mat)
	var wall_cols: = [Color(0.81, 0.77, 0.66), Color(0.7, 0.74, 0.78), Color(0.78, 0.66, 0.55), Color(0.86, 0.84, 0.8)]
	var roof_cols: = [Color(0.45, 0.2, 0.16), Color(0.24, 0.26, 0.3), Color(0.3, 0.22, 0.16)]
	var trim: = _mat(Color(0.93, 0.93, 0.9))
	var door_mat: = _mat(Color(0.35, 0.22, 0.14))
	var win_lit: = _glow(Color(1.0, 0.82, 0.45), 1.6)
	var win_dark: = _mat(Color(0.15, 0.2, 0.26), 1.0, 0.2)
	var spots: =[[-40, -38],[44, -30],[-52, 42],[36, 52],[-120, -110],[120, 100],
		[-110, 120],[130, -120],[90, -45],[-90, 60],[55, 130],[-60, -130]]
	var idx: = 0
	for s in spots:
		var b: = Node3D.new()
		b.position = Vector3(s[0], 0, s[1])
		add_child(b)
		colliders.append({ "t": "box", "mn": Vector2(s[0]- 5.0, s[1]- 4.0), "mx": Vector2(s[0]+ 5.0, s[1]+ 4.0)})
		_box(b, Vector3(10, 6, 8), Vector3(0, 3, 0), _mat(wall_cols[idx % wall_cols.size()]))
		_box(b, Vector3(10.3, 0.5, 8.3), Vector3(0, 0.25, 0), _mat(Color(0.4, 0.4, 0.42)))
		var roof: = MeshInstance3D.new()
		var prism: = PrismMesh.new()
		prism.size = Vector3(11.4, 3.6, 9.4)
		roof.mesh = prism
		roof.position = Vector3(0, 7.8, 0)
		roof.material_override = _mat(roof_cols[idx % roof_cols.size()])
		b.add_child(roof)
		_box(b, Vector3(1.0, 2.6, 1.0), Vector3(3.0, 8.4, 1.5), _mat(Color(0.5, 0.33, 0.28)))
		_box(b, Vector3(1.5, 2.6, 0.15), Vector3(0, 1.3, 4.03), door_mat)
		_box(b, Vector3(2.1, 0.5, 1.4), Vector3(0, 0.25, 4.7), trim)
		for wx in [-3.2, 3.2]:
			for side in [-1.0, 1.0]:
				var lit: bool = int(absf(wx * 3.0 + side + idx * 7)) % 3 != 0
				_box(b, Vector3(1.7, 1.5, 0.12), Vector3(wx, 3.4, 4.03 * side), win_lit if lit else win_dark)
				_box(b, Vector3(1.95, 0.14, 0.2), Vector3(wx, 2.58, 4.05 * side), trim)
		idx += 1
	var trunk_mat: = _mat(Color(0.3, 0.2, 0.12))
	var leaf_mats: = [_mat(Color(0.1, 0.27, 0.12)), _mat(Color(0.13, 0.33, 0.14)), _mat(Color(0.16, 0.3, 0.1))]
	for i in range(46):
		var x: =(sin(i * 37.7)* 0.5 + sin(i * 12.3)* 0.5)*(WORLD / 2.0 - 14.0)
		var z: =(cos(i * 23.9)* 0.5 + sin(i * 41.1)* 0.5)*(WORLD / 2.0 - 14.0)
		if absf(x)< 14.0 and absf(z)< 14.0:
			continue
		var t: = Node3D.new()
		t.position = Vector3(x, 0, z)
		var sc: = 0.85 + 0.5 * absf(sin(i * 3.3))
		t.scale = Vector3(sc, sc, sc)
		t.rotation.z = sin(i * 9.1) * 0.06
		add_child(t)
		colliders.append({ "t": "dot", "c": Vector2(x, z), "r": 1.1 })
		_cyl(t, 0.25, 0.42, 2.6, Vector3(0, 1.3, 0), trunk_mat, 8)
		var lm: Material = leaf_mats[i % 3]
		_cyl(t, 0.0, 2.3, 3.4, Vector3(0, 3.6, 0), lm, 10)
		_cyl(t, 0.0, 1.8, 3.0, Vector3(0, 5.3, 0), lm, 10)
		_cyl(t, 0.0, 1.2, 2.6, Vector3(0, 6.9, 0), lm, 10)
	# power poles along the main road
	var pole_mat: = _mat(Color(0.25, 0.19, 0.13))
	for i in range(-5, 6):
		if i == 0:
			continue
		var pp: = Node3D.new()
		pp.position = Vector3(7.5, 0, i * 34.0)
		add_child(pp)
		_cyl(pp, 0.14, 0.18, 8.0, Vector3(0, 4.0, 0), pole_mat, 6)
		_box(pp, Vector3(2.4, 0.16, 0.16), Vector3(0, 7.3, 0), pole_mat)

func _road(w: float, d: float, x: float, z: float, mat: Material, line_mat: Material)-> void:
	var r: = MeshInstance3D.new()
	var pm: = PlaneMesh.new()
	pm.size = Vector2(w, d)
	r.mesh = pm
	r.position = Vector3(x, 0.03, z)
	r.material_override = mat
	add_child(r)
	var long_z: = d > w
	var n: = int(maxf(w, d) / 14.0)
	for i in range(n):
		var o: = -maxf(w, d) / 2.0 + 7.0 + i * 14.0
		var dash: = MeshInstance3D.new()
		var dm: = PlaneMesh.new()
		dm.size = Vector2(0.3, 5.0) if long_z else Vector2(5.0, 0.3)
		dash.mesh = dm
		dash.position = Vector3(x, 0.05, z + o) if long_z else Vector3(x + o, 0.05, z)
		dash.material_override = line_mat
		add_child(dash)

func _shader_mat(code: String)-> ShaderMaterial:
	var m: = ShaderMaterial.new()
	var s: = Shader.new()
	s.code = code
	m.shader = s
	return m

func _build_tornado()-> void:
	tornado_node = Node3D.new()
	# two see-through spinning layers
	var layers: = [[1.0, 0.0, 1.0, 1.5], [1.2, 1.6, -0.6, 0.7]]
	for l in layers:
		var mi: = MeshInstance3D.new()
		mi.mesh = _funnel_mesh(l[0], l[1])
		var m: = _shader_mat(FUNNEL_SHADER)
		m.set_shader_parameter("spin", l[2])
		m.set_shader_parameter("alpha", l[3])
		m.set_shader_parameter("dirt", 1.0)
		m.render_priority = 6
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		funnel_mats.append(m)
		tornado_node.add_child(mi)
	# thick dark wall only shown for the inside view, so the world outside is hidden
	inner_wall = MeshInstance3D.new()
	inner_wall.mesh = _funnel_mesh(1.3, 2.5)
	var wm: = _shader_mat(FUNNEL_SHADER)
	wm.set_shader_parameter("spin", 1.6)
	wm.set_shader_parameter("alpha", 1.9)
	wm.render_priority = 5
	wm.set_shader_parameter("dark", Vector3(0.05, 0.055, 0.07))
	wm.set_shader_parameter("light", Vector3(0.36, 0.38, 0.42))
	inner_wall.material_override = wm
	inner_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inner_wall.visible = false
	funnel_mats.append(wm)
	tornado_node.add_child(inner_wall)
	# bright "eye" far up the funnel
	eye_disc = MeshInstance3D.new()
	var qm: = QuadMesh.new()
	qm.size = Vector2(46, 46)
	eye_disc.mesh = qm
	eye_disc.rotation_degrees = Vector3(90, 0, 0)
	eye_disc.position = Vector3(0, FUNNEL_H + 1.0, 0)
	var em: = StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color(0.82, 0.88, 1.0, 0.95)
	em.albedo_texture = soft_tex
	em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	em.cull_mode = BaseMaterial3D.CULL_DISABLED
	eye_disc.material_override = em
	eye_disc.visible = false
	tornado_node.add_child(eye_disc)
	# flying debris
	var dmats: = [_mat(Color(0.3, 0.22, 0.15)), _mat(Color(0.45, 0.42, 0.38)), _mat(Color(0.2, 0.3, 0.16)), _mat(Color(0.5, 0.2, 0.15))]
	for i in range(70):
		var sz: = Vector3(0.3 + absf(sin(i * 2.1)) * 1.3, 0.12 + absf(cos(i * 3.7)) * 0.4, 0.3 + absf(sin(i * 5.3)) * 0.9)
		var d: = _box(tornado_node, sz, Vector3.ZERO, dmats[i % 4])
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		debris.append({ "n": d, "a": i * 2.39, "h": fmod(i * 0.137, 1.0) * 0.75, "w": 2.2 + fmod(i * 0.61, 1.0) * 2.2,
			"k": 0.6 + fmod(i * 0.31, 1.0) * 1.6, "up": 0.03 + fmod(i * 0.47, 1.0) * 0.08 })
	# dust ring at the base
	dust = CPUParticles3D.new()
	dust.amount = 40 if low_gfx else 110
	dust.lifetime = 2.6
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	dust.emission_ring_axis = Vector3(0, 1, 0)
	dust.emission_ring_radius = 20.0
	dust.emission_ring_inner_radius = 5.0
	dust.emission_ring_height = 1.0
	dust.direction = Vector3(0, 1, 0)
	dust.spread = 50.0
	dust.initial_velocity_min = 1.5
	dust.initial_velocity_max = 5.0
	dust.gravity = Vector3(0, 0.6, 0)
	dust.tangential_accel_min = 9.0
	dust.tangential_accel_max = 16.0
	dust.radial_accel_min = -5.0
	dust.radial_accel_max = -2.0
	dust.scale_amount_min = 9.0
	dust.scale_amount_max = 20.0
	var dq: = QuadMesh.new()
	dq.size = Vector2(1, 1)
	var dm: = StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(0.3, 0.26, 0.21, 0.6)
	dm.albedo_texture = soft_tex
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dm.billboard_keep_scale = true
	dm.render_priority = 7
	dq.material = dm
	dust.mesh = dq
	dust.position = Vector3(0, 1.0, 0)
	dust.local_coords = false
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tornado_node.add_child(dust)
	tornado_node.position = tornado_pos
	add_child(tornado_node)

func _build_weather()-> void:
	# low storm cloud deck
	var deck: = MeshInstance3D.new()
	var pm: = PlaneMesh.new()
	pm.size = Vector2(1500, 1500)
	deck.mesh = pm
	deck.position = Vector3(0, FUNNEL_H + 3.0, 0)
	cloud_mat = _shader_mat(CLOUD_SHADER)
	deck.material_override = cloud_mat
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(deck)
	# dark rotating wall cloud above the tornado
	wall_cloud = MeshInstance3D.new()
	var cm: = CylinderMesh.new()
	cm.top_radius = 58.0 ; cm.bottom_radius = 30.0 ; cm.height = 9.0
	cm.radial_segments = 24 ; cm.cap_top = false ; cm.cap_bottom = false
	wall_cloud.mesh = cm
	var wcm: = _shader_mat(FUNNEL_SHADER)
	wcm.set_shader_parameter("spin", 0.5)
	wcm.set_shader_parameter("alpha", 0.95)
	wcm.render_priority = 3
	wcm.set_shader_parameter("dark", Vector3(0.06, 0.065, 0.08))
	wcm.set_shader_parameter("light", Vector3(0.27, 0.29, 0.33))
	wall_cloud.material_override = wcm
	wall_cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	funnel_mats.append(wcm)
	add_child(wall_cloud)
	# rain that follows the camera
	rain = CPUParticles3D.new()
	rain.amount = 220 if low_gfx else 650
	rain.lifetime = 0.8
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(26, 1, 26)
	rain.direction = Vector3(0.22, -1, 0.05)
	rain.spread = 2.0
	rain.initial_velocity_min = 34.0
	rain.initial_velocity_max = 40.0
	rain.gravity = Vector3.ZERO
	var rb: = BoxMesh.new()
	rb.size = Vector3(0.02, 0.7, 0.02)
	var rm: = StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.75, 0.82, 0.92, 0.22)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rb.material = rm
	rain.mesh = rb
	rain.local_coords = false
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rain)
	# lightning bolt (re-shaped for every strike)
	bolt = Node3D.new()
	var bm: = _glow(Color(0.9, 0.93, 1.0), 4.0)
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in range(9):
		var seg: = _box(bolt, Vector3(0.7, 6.4, 0.7), Vector3.ZERO, bm)
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt.visible = false
	add_child(bolt)

func _strike()-> void:
	flash_t = 0.34
	var a: = randf() * TAU
	var dist: = 90.0 + randf() * 110.0
	var base: = camera.position + Vector3(sin(a) * dist, 0, cos(a) * dist)
	base.y = 0
	var x: = 0.0
	var z: = 0.0
	var i: = 0
	for seg in bolt.get_children():
		var nx: = x + randf_range(-3.5, 3.5)
		var nz: = z + randf_range(-3.5, 3.5)
		var p0: = Vector3(x, FUNNEL_H + 2.0 - i * 5.4, z)
		var p1: = Vector3(nx, FUNNEL_H + 2.0 - (i + 1) * 5.4, nz)
		seg.position = (p0 + p1) * 0.5
		seg.look_at_from_position(seg.position, seg.position + (p1 - p0).cross(Vector3(1, 0, 0.3)).normalized(), (p1 - p0).normalized())
		x = nx ; z = nz ; i += 1
	bolt.position = base
	bolt.visible = true

# ---------------------------------------------------------------- vehicles (hand-built look-alikes)
func _wheel(parent: Node, x: float, z: float, r: float, w: float)-> void:
	var tire: = _cyl(parent, r, r, w, Vector3(x, r, z), _mat(Color(0.06, 0.06, 0.07), 1.0, 0.95), 14)
	tire.rotation_degrees = Vector3(0, 0, 90)
	var hub: = _cyl(parent, r * 0.5, r * 0.5, w + 0.04, Vector3(x, r, z), _mat(Color(0.55, 0.57, 0.6), 1.0, 0.4, 0.6), 10)
	hub.rotation_degrees = Vector3(0, 0, 90)

func _lights(parent: Node, half_w: float, y: float, zf: float, zb: float)-> void:
	var hl: = _glow(Color(1.0, 0.96, 0.8), 3.0)
	var tl: = _glow(Color(1.0, 0.1, 0.08), 2.0)
	for sx in [-1.0, 1.0]:
		_box(parent, Vector3(0.34, 0.2, 0.08), Vector3(sx * half_w, y, zf), hl)
		_box(parent, Vector3(0.3, 0.16, 0.08), Vector3(sx * half_w, y, zb), tl)

func _roof_gear(parent: Node, y: float, z: float, accent: Material)-> void:
	var steel: = _mat(Color(0.7, 0.72, 0.75), 1.0, 0.35, 0.7)
	# weather mast with spinning cups
	_cyl(parent, 0.04, 0.04, 1.3, Vector3(-0.45, y + 0.65, z - 0.5), steel, 6)
	var cups: = Node3D.new()
	cups.name = "Cups"
	cups.position = Vector3(-0.45, y + 1.3, z - 0.5)
	parent.add_child(cups)
	_box(cups, Vector3(0.7, 0.03, 0.03), Vector3.ZERO, steel)
	_box(cups, Vector3(0.03, 0.03, 0.7), Vector3.ZERO, steel)
	for c in [Vector3(0.35, 0, 0), Vector3(-0.35, 0, 0), Vector3(0, 0, 0.35), Vector3(0, 0, -0.35)]:
		_sphere(cups, 0.08, c, accent)
	# radar dome
	_sphere(parent, 0.3, Vector3(0.45, y + 0.02, z - 0.6), _mat(Color(0.92, 0.92, 0.9), 1.0, 0.4), true)
	# probe launcher tube pointing up and forward
	var tube: = _cyl(parent, 0.13, 0.13, 1.3, Vector3(0, y + 0.42, z + 0.25), _mat(Color(0.2, 0.2, 0.22), 1.0, 0.4, 0.6), 10)
	tube.rotation_degrees = Vector3(55, 0, 0)
	_box(parent, Vector3(0.5, 0.18, 0.5), Vector3(0, y + 0.09, z + 0.1), steel)
	# amber light bar
	_box(parent, Vector3(1.1, 0.12, 0.18), Vector3(0, y + 0.08, z + 0.9), _glow(Color(1.0, 0.6, 0.1), 2.2))

func _stakes(parent: Node, pts: Array, skirt_boxes: Array, armor: Material)-> void:
	# shown while anchored: skirts dropped to the ground and spikes driven in
	var stakes: = Node3D.new()
	stakes.name = "Stakes"
	var spike_mat: = _mat(Color(0.8, 0.8, 0.82), 1.0, 0.3, 0.8)
	for s in pts:
		var sp: = _cyl(stakes, 0.07, 0.02, 1.5, Vector3(s[0], 0.45, s[1]), spike_mat, 6)
		sp.rotation_degrees = Vector3(0, 0, -24.0 if s[0]> 0.0 else 24.0)
	for b in skirt_boxes:
		_box(stakes, b[0], b[1], armor)
	stakes.visible = false
	parent.add_child(stakes)

func _make_car(color: Color, pname: String, vehicle: = "dominator")-> Node3D:
	var grp: = Node3D.new()
	var accent: = _mat(color, 1.0, 0.5, 0.2)
	var glass: = _mat(Color(0.1, 0.16, 0.22), 1.0, 0.1, 0.5)
	var label_y: = 4.4
	if vehicle == "tiv2":
		# TIV 2 look-alike: long six-wheel armoured truck, pointed nose, turret dome
		var armor: = _mat(Color(0.62, 0.64, 0.68).lerp(color, 0.15), 1.0, 0.6, 0.15)
		var plate: = _mat(Color(0.42, 0.44, 0.48), 1.0, 0.6, 0.15)
		for z in [2.05, -0.9, -2.25]:
			_wheel(grp, -1.2, z, 0.56, 0.42) ; _wheel(grp, 1.2, z, 0.56, 0.42)
		_slab(grp, 2.7, 6.6, 0.45, 2.5, 6.4, 1.45, 0.0, Vector3(0, 0, -0.2), armor)
		_slab(grp, 2.5, 4.4, 1.45, 2.0, 3.6, 2.45, -0.15, Vector3(0, 0, -0.9), armor)
		_slab(grp, 2.5, 1.6, 0.5, 1.5, 0.5, 1.4, 0.5, Vector3(0, 0, 3.55), plate)          # pointed nose
		_slab(grp, 2.3, 1.9, 1.45, 2.0, 0.3, 2.3, -0.75, Vector3(0, 0, 1.75), plate)       # sloped hood to windshield
		var ws: = _box(grp, Vector3(1.7, 0.6, 0.06), Vector3(0, 2.02, 1.32), glass)
		ws.rotation_degrees = Vector3(-33, 0, 0)
		for sx in [-1.0, 1.0]:
			_box(grp, Vector3(0.06, 0.42, 1.2), Vector3(sx * 1.19, 2.0, 0.2), glass)
			_box(grp, Vector3(0.06, 0.34, 0.7), Vector3(sx * 1.19, 2.0, -1.5), glass)
			_box(grp, Vector3(0.08, 0.22, 6.2), Vector3(sx * 1.33, 1.2, -0.2), accent)     # colour stripe
			_box(grp, Vector3(0.1, 0.5, 6.4), Vector3(sx * 1.36, 0.62, -0.2), plate)       # raised skirt
		_cyl(grp, 0.62, 0.7, 0.55, Vector3(0, 2.72, -1.2), plate, 12)                     # turret ring
		var dome: = _sphere(grp, 0.6, Vector3(0, 2.98, -1.2), _mat(Color(0.5, 0.62, 0.72), 0.75, 0.1, 0.4), true)
		dome.name = "Dome"
		_box(grp, Vector3(0.5, 0.3, 0.7), Vector3(0, 3.1, -0.85), _mat(Color(0.12, 0.12, 0.13)))  # camera
		_roof_gear(grp, 2.45, -2.3, accent)
		_lights(grp, 0.95, 1.05, 4.36, -3.52)
		_box(grp, Vector3(2.3, 0.25, 0.25), Vector3(0, 0.6, -3.6), plate)
		_stakes(grp, [[-1.55, 2.6],[1.55, 2.6],[-1.55, -2.9],[1.55, -2.9],[-1.55, -0.2],[1.55, -0.2]],
			[[Vector3(0.1, 0.5, 6.4), Vector3(-1.38, 0.25, -0.2)], [Vector3(0.1, 0.5, 6.4), Vector3(1.38, 0.25, -0.2)],
			[Vector3(2.7, 0.5, 0.1), Vector3(0, 0.25, 3.2)], [Vector3(2.7, 0.5, 0.1), Vector3(0, 0.25, -3.55)]], plate)
		label_y = 4.9
	elif vehicle == "tiv1":
		# TIV 1 look-alike: boxy steel-plated truck with a square turret
		var rust: = _mat(Color(0.6, 0.5, 0.42).lerp(color, 0.12), 1.0, 0.75, 0.15)
		var plate: = _mat(Color(0.5, 0.45, 0.4), 1.0, 0.7, 0.15)
		for z in [1.7, -1.7]:
			_wheel(grp, -1.1, z, 0.52, 0.4) ; _wheel(grp, 1.1, z, 0.52, 0.4)
		_slab(grp, 2.5, 5.4, 0.45, 2.4, 5.2, 1.5, 0.0, Vector3.ZERO, rust)
		_slab(grp, 2.4, 3.6, 1.5, 2.1, 3.0, 2.5, -0.1, Vector3(0, 0, -0.6), rust)
		_slab(grp, 2.3, 1.5, 1.5, 2.1, 0.3, 2.3, -0.55, Vector3(0, 0, 1.9), plate)
		_slab(grp, 2.4, 0.9, 0.5, 2.0, 0.3, 1.5, -0.3, Vector3(0, 0, 3.0), plate)
		var ws: = _box(grp, Vector3(1.6, 0.45, 0.06), Vector3(0, 2.05, 1.22), glass)
		ws.rotation_degrees = Vector3(-30, 0, 0)
		for sx in [-1.0, 1.0]:
			_box(grp, Vector3(0.06, 0.32, 0.9), Vector3(sx * 1.14, 2.05, 0.2), glass)
			_box(grp, Vector3(0.06, 0.28, 0.5), Vector3(sx * 1.14, 2.05, -1.3), glass)
			_box(grp, Vector3(0.08, 0.2, 5.0), Vector3(sx * 1.24, 1.25, 0), accent)
			_box(grp, Vector3(0.1, 0.45, 5.2), Vector3(sx * 1.27, 0.65, 0), plate)
			for rz in [-2.0, -0.8, 0.4, 1.6]:                                               # rivet lines
				_box(grp, Vector3(0.05, 0.9, 0.06), Vector3(sx * 1.24, 1.0, rz), plate)
		_slab(grp, 1.5, 1.5, 2.5, 1.2, 1.2, 3.25, 0.0, Vector3(0, 0, -0.9), plate)        # square turret
		for a in range(4):
			var w: = _box(grp, Vector3(0.7, 0.3, 0.05), Vector3(sin(a * PI / 2) * 0.7, 2.9, -0.9 + cos(a * PI / 2) * 0.7), glass)
			w.rotation.y = a * PI / 2
		_roof_gear(grp, 2.5, -1.9, accent)
		_lights(grp, 0.85, 1.1, 3.47, -2.72)
		_box(grp, Vector3(2.5, 0.3, 0.3), Vector3(0, 0.55, 3.4), plate)
		_stakes(grp, [[-1.45, 1.9],[1.45, 1.9],[-1.45, -1.9],[1.45, -1.9]],
			[[Vector3(0.1, 0.5, 5.2), Vector3(-1.29, 0.25, 0)], [Vector3(0.1, 0.5, 5.2), Vector3(1.29, 0.25, 0)],
			[Vector3(2.5, 0.5, 0.1), Vector3(0, 0.25, 2.75)], [Vector3(2.5, 0.5, 0.1), Vector3(0, 0.25, -2.75)]], plate)
		label_y = 4.8
	else:
		# Dominator look-alike: low dark sloped shell, skirts, roof instruments
		var shell: = _mat(Color(0.24, 0.25, 0.29).lerp(color, 0.15), 1.0, 0.4, 0.2)
		var plate: = _mat(Color(0.15, 0.15, 0.17), 1.0, 0.5, 0.2)
		for z in [1.65, -1.6]:
			_wheel(grp, -1.08, z, 0.48, 0.38) ; _wheel(grp, 1.08, z, 0.48, 0.38)
		_slab(grp, 2.5, 5.3, 0.4, 2.3, 5.0, 1.15, 0.0, Vector3.ZERO, shell)
		_slab(grp, 2.3, 4.2, 1.15, 1.5, 1.9, 2.0, -0.35, Vector3(0, 0, -0.3), shell)      # sloped cabin shell
		_slab(grp, 2.2, 1.5, 0.45, 1.9, 0.4, 1.12, -0.45, Vector3(0, 0, 2.75), shell)     # wedge nose
		_slab(grp, 2.2, 1.0, 0.45, 2.0, 0.3, 1.1, 0.3, Vector3(0, 0, -2.9), shell)        # sloped tail
		var ws: = _box(grp, Vector3(1.5, 0.75, 0.05), Vector3(0, 1.62, 1.13), glass)
		ws.rotation_degrees = Vector3(-50, 0, 0)
		for sx in [-1.0, 1.0]:
			var sw: = _box(grp, Vector3(0.05, 0.5, 1.5), Vector3(sx * 0.98, 1.6, -0.5), glass)
			sw.rotation_degrees = Vector3(0, 0, sx * 25.0)
			_box(grp, Vector3(0.07, 0.16, 4.9), Vector3(sx * 1.23, 0.98, 0), accent)       # colour stripe
			_box(grp, Vector3(0.09, 0.4, 5.0), Vector3(sx * 1.26, 0.55, 0), plate)         # raised skirt
		_box(grp, Vector3(1.9, 0.06, 0.5), Vector3(0, 1.16, 2.2), accent)                 # hood stripe
		_roof_gear(grp, 2.0, -0.3, accent)
		_lights(grp, 0.8, 0.95, 3.49, -3.38)
		_stakes(grp, [[-1.4, 1.9],[1.4, 1.9],[-1.4, -1.9],[1.4, -1.9]],
			[[Vector3(0.09, 0.45, 5.0), Vector3(-1.28, 0.22, 0)], [Vector3(0.09, 0.45, 5.0), Vector3(1.28, 0.22, 0)],
			[Vector3(2.5, 0.45, 0.09), Vector3(0, 0.22, 2.6)], [Vector3(2.5, 0.45, 0.09), Vector3(0, 0.22, -2.6)]], plate)
		label_y = 4.3
	var label: = Label3D.new()
	label.text = pname
	label.font_size = 96
	label.pixel_size = 0.012
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = Color(1, 1, 1)
	label.outline_size = 16
	label.outline_modulate = Color(0, 0, 0, 0.9)
	label.position = Vector3(0, label_y, 0)
	grp.add_child(label)
	return grp

func _make_probe(color: Color)-> Node3D:
	var p: = Node3D.new()
	_sphere(p, 0.42, Vector3.ZERO, _glow(Color(1.0, 0.55, 0.1), 3.0))
	_cyl(p, 0.2, 0.42, 0.7, Vector3(0, -0.5, 0), _mat(Color(0.85, 0.85, 0.88), 1.0, 0.3, 0.7), 8)
	_box(p, Vector3(1.3, 0.05, 0.3), Vector3(0, 0.1, 0), _mat(color))
	_box(p, Vector3(0.3, 0.05, 1.3), Vector3(0, 0.1, 0), _mat(color))
	var tr: = CPUParticles3D.new()
	tr.amount = 14
	tr.lifetime = 0.5
	tr.direction = Vector3(0, 1, 0)
	tr.spread = 180.0
	tr.initial_velocity_min = 0.2
	tr.initial_velocity_max = 0.8
	tr.gravity = Vector3.ZERO
	tr.scale_amount_min = 0.5
	tr.scale_amount_max = 1.0
	var q: = QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	var m: = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.7, 0.3, 0.55)
	m.albedo_texture = soft_tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	q.material = m
	tr.mesh = q
	tr.local_coords = false
	p.add_child(tr)
	return p

# ---------------------------------------------------------------- UI
func _build_ui()-> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var pl_panel: = PanelContainer.new()
	pl_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	pl_panel.position = Vector2(14, 14)
	hud.add_child(pl_panel)
	player_list_label = Label.new()
	player_list_label.add_theme_font_size_override("font_size", 16)
	player_list_label.text = "IN THIS WORLD"
	pl_panel.add_child(player_list_label)
	var t_panel: = PanelContainer.new()
	t_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	t_panel.position = Vector2(-110, 12)
	t_panel.custom_minimum_size = Vector2(220, 0)
	hud.add_child(t_panel)
	var t_vbox: = VBoxContainer.new()
	t_panel.add_child(t_vbox)
	tornado_arrow = ArrowControl.new()
	tornado_arrow.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	t_vbox.add_child(tornado_arrow)
	tornado_dist_label = Label.new()
	tornado_dist_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tornado_dist_label.add_theme_font_size_override("font_size", 22)
	tornado_dist_label.text = "TORNADO ? m"
	t_vbox.add_child(tornado_dist_label)
	probe_label = Label.new()
	probe_label.text = "PROBE READY"
	probe_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	probe_label.add_theme_font_size_override("font_size", 14)
	t_vbox.add_child(probe_label)
	anchored_label = Label.new()
	anchored_label.text = "ANCHORED - SPIKES DOWN - YOU ARE SAFE"
	anchored_label.add_theme_font_size_override("font_size", 24)
	anchored_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	anchored_label.position = Vector2(-240, -110)
	anchored_label.visible = false
	hud.add_child(anchored_label)
	tossed_label = Label.new()
	tossed_label.text = "WHOA! THE TORNADO TOSSED YOU!"
	tossed_label.add_theme_font_size_override("font_size", 32)
	tossed_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	tossed_label.position = Vector2(-260, 150)
	tossed_label.visible = false
	hud.add_child(tossed_label)
	feed_label = Label.new()
	feed_label.add_theme_font_size_override("font_size", 16)
	feed_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	feed_label.add_theme_constant_override("outline_size", 6)
	feed_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	feed_label.position = Vector2(14, -150)
	hud.add_child(feed_label)
	reading_panel = PanelContainer.new()
	reading_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	reading_panel.position = Vector2(-300, -80)
	reading_panel.custom_minimum_size = Vector2(280, 0)
	reading_panel.visible = false
	hud.add_child(reading_panel)
	reading_label = Label.new()
	reading_label.add_theme_font_size_override("font_size", 18)
	reading_panel.add_child(reading_label)
	inside_panel = PanelContainer.new()
	inside_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	inside_panel.position = Vector2(-260, -130)
	inside_panel.custom_minimum_size = Vector2(520, 0)
	inside_panel.visible = false
	hud.add_child(inside_panel)
	inside_label = Label.new()
	inside_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	inside_label.add_theme_font_size_override("font_size", 20)
	inside_panel.add_child(inside_label)
	var help: = Label.new()
	help.text = "W A S D / ARROWS = drive   |   F or LEFT CLICK = shoot probe   |   V = inside view   |   SPACE = anchor   |   G = graphics low/high"
	help.add_theme_font_size_override("font_size", 14)
	help.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	help.add_theme_constant_override("outline_size", 5)
	help.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	help.position = Vector2(-470, -34)
	hud.add_child(help)
	hud.visible = false
	join_panel = PanelContainer.new()
	join_panel.set_anchors_preset(Control.PRESET_CENTER)
	join_panel.position = Vector2(-240, -210)
	join_panel.custom_minimum_size = Vector2(480, 420)
	add_child(join_panel)
	var vbox: = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	join_panel.add_child(vbox)
	var title: = Label.new()
	title.text = "OUR TORNADO GAME  2"
	title.add_theme_font_size_override("font_size", 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	var sub: = Label.new()
	sub.text = "Chase the tornado, shoot probes into it, see inside it.\nType your name, pick your vehicle and you're in."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 15)
	vbox.add_child(sub)
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Your name"
	name_edit.max_length = 16
	name_edit.add_theme_font_size_override("font_size", 22)
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	if arg_name != "":
		name_edit.text = arg_name
	vbox.add_child(name_edit)
	var vl: = Label.new()
	vl.text = "PICK YOUR VEHICLE"
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vl.add_theme_font_size_override("font_size", 15)
	vbox.add_child(vl)
	var hb: = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 10)
	vbox.add_child(hb)
	var grp: = ButtonGroup.new()
	for v in VEHICLES:
		var b: = Button.new()
		b.text = VEHICLE_NAMES[v]
		b.toggle_mode = true
		b.button_group = grp
		b.custom_minimum_size = Vector2(140, 44)
		b.add_theme_font_size_override("font_size", 18)
		b.button_pressed = v == my_vehicle
		b.pressed.connect(_pick_vehicle.bind(v))
		hb.add_child(b)
		veh_buttons[v] = b
	var go: = Button.new()
	go.text = "JOIN THE CHASE"
	go.add_theme_font_size_override("font_size", 22)
	go.pressed.connect(join_game)
	vbox.add_child(go)
	join_status = Label.new()
	join_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	join_status.add_theme_font_size_override("font_size", 14)
	vbox.add_child(join_status)
	var hint: = Label.new()
	hint.text = "Drive: WASD or arrows.  F or left click: shoot a probe at the tornado.\nV: inside view.  SPACE: anchor down so the tornado can't toss you."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 13)
	vbox.add_child(hint)
	http_req = HTTPRequest.new()
	add_child(http_req)
	http_req.request_completed.connect(_on_status_response)
	down_panel = PanelContainer.new()
	down_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	down_panel.visible = false
	add_child(down_panel)
	var dv: = VBoxContainer.new()
	dv.alignment = BoxContainer.ALIGNMENT_CENTER
	dv.add_theme_constant_override("separation", 18)
	down_panel.add_child(dv)
	var dtitle: = Label.new()
	down_title_label = dtitle
	dtitle.text = "SERVERS ARE DOWN FOR AN UPDATE"
	dtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dtitle.add_theme_font_size_override("font_size", 34)
	dv.add_child(dtitle)
	down_note_label = Label.new()
	down_note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	down_note_label.add_theme_font_size_override("font_size", 18)
	dv.add_child(down_note_label)
	down_count_label = Label.new()
	down_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	down_count_label.add_theme_font_size_override("font_size", 54)
	dv.add_child(down_count_label)
	down_status_label = Label.new()
	down_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	down_status_label.add_theme_font_size_override("font_size", 15)
	down_status_label.text = "Don't close the game - this screen goes away by itself when the servers come back."
	dv.add_child(down_status_label)

func _pick_vehicle(v: String)-> void:
	my_vehicle = v

# ---------------------------------------------------------------- network
func join_game()-> void:
	my_name = name_edit.text.strip_edges()
	if my_name == "":
		my_name = "Chaser"
	my_name = my_name.substr(0, 16)
	join_status.text = "Joining..."
	join_attempt = true
	var err: = ws.connect_to_url(server_url)
	if err != OK:
		join_status.text = "Could not reach the server (%d)" % err
		return
	ws_started = true

func _show_down(back_at: float, note: String, prelive: = false, season: = 1)-> void:
	down_active = true
	down_back_at = back_at
	down_retry_t = 8.0
	down_prelive = prelive
	down_season = season
	join_panel.visible = false
	down_panel.visible = true
	if prelive:
		down_title_label.text = "SEASON %d STARTS IN" % season
		down_note_label.text = "Our Tornado Game - everyone gets let in at the same second."
		down_status_label.text = "Stay on this screen. You will drop in by yourself the moment it starts."
	else:
		down_title_label.text = "SERVERS ARE DOWN FOR AN UPDATE"
		down_note_label.text = note if note != "" else "We're updating the game - back soon!"
		down_status_label.text = "Don't close the game - this screen goes away by itself when the servers come back."
	down_count_label.text = "RECONNECTING..."
	print("[GAME] servers down. back_at=", back_at, " note=", note)

func _hide_down()-> void:
	down_active = false
	down_panel.visible = false

func _status_url()-> String:
	var u: = server_url
	if u.begins_with("wss://"):
		u = "https://" + u.trim_prefix("wss://")
	elif u.begins_with("ws://"):
		u = "http://" + u.trim_prefix("ws://")
	var parts: = u.split("/")
	if parts.size()> 3:
		u = parts[0]+ "//" + parts[2]
	return u + "/status"

func _fetch_status()-> void:
	if http_in_flight or http_req == null:
		return
	http_in_flight = true
	if http_req.request(_status_url())!= OK:
		http_in_flight = false

func _on_status_response(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray)-> void:
	http_in_flight = false
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var msg = JSON.parse_string(body.get_string_from_utf8())
	if typeof(msg)== TYPE_DICTIONARY and bool(msg.get("down", false)):
		if bool(msg.get("prelive", false)) and not down_prelive:
			_show_down(float(msg.get("back_at", 0)), "", true, int(msg.get("season", 1)))
			return
		var ba: = float(msg.get("back_at", 0))
		if ba > 0.0:
			down_back_at = ba
		var n: = str(msg.get("note", ""))
		if n != "" and down_note_label:
			down_note_label.text = n

func _reset_session()-> void:
	# new in v2: if the server drops us while playing, clean up so we can rejoin by ourselves
	joined = false
	my_id = -1
	if car:
		car.queue_free()
		car = null
	for pid in remotes.keys():
		remotes[pid]["node"].queue_free()
	remotes.clear()
	for k in probes.keys():
		probes[k]["node"].queue_free()
	probes.clear()
	anchored = false
	anchored_label.visible = false
	toss.clear()
	car_y = 0.0
	_end_inside()
	hud.visible = false

func _retry_join()-> void:
	ws = WebSocketPeer.new()
	my_id = -1
	ws_started = false
	join_game()

func _update_down(delta: float)-> void:
	var now: = Time.get_unix_time_from_system()
	if down_back_at > 0.0:
		var remain: = int(ceil(down_back_at - now))
		if remain > 0:
			var clock: = "%d:%02d" %[remain / 60, remain % 60]
			if remain >= 3600:
				clock = "%d:%02d:%02d" %[remain / 3600, (remain % 3600) / 60, remain % 60]
			down_count_label.text = clock if down_prelive else "BACK IN " + clock
		else:
			down_count_label.text = "STARTING..." if down_prelive else "BACK ANY MOMENT..."
	else:
		down_count_label.text = "RECONNECTING..."
	down_retry_t -= delta
	if down_prelive and ws_started and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		# waiting on the countdown: keep the line open, the server lets us in at the exact second
		wait_ping -= delta
		if wait_ping <= 0.0:
			wait_ping = 20.0
			ws.send_text(JSON.stringify({ "type": "wait" }))
		if now < down_back_at + 5.0:
			return
	var due: = down_back_at <= 0.0 or now >= down_back_at or down_prelive
	if due and down_retry_t <= 0.0:
		down_retry_t = 6.0
		if down_back_at <= 0.0:
			_fetch_status()
		_retry_join()

func _poll_ws()-> void:
	if not ws_started:
		return
	ws.poll()
	var state: = ws.get_ready_state()
	while ws.get_available_packet_count()> 0:
		var txt: = ws.get_packet().get_string_from_utf8()
		var msg = JSON.parse_string(txt)
		if typeof(msg)== TYPE_DICTIONARY:
			_handle_msg(msg)
	if state == WebSocketPeer.STATE_OPEN:
		if not joined and my_id == -1:
			if not ws.has_meta("join_sent"):
				ws.set_meta("join_sent", true)
				ws.send_text(JSON.stringify({ "type": "join", "name": my_name, "vehicle": my_vehicle }))
	elif state == WebSocketPeer.STATE_CLOSED:
		ws_started = false
		if joined:
			print("[GAME] disconnected from server")
			_reset_session()
			join_attempt = true
			_show_down(0.0, "Lost the connection - trying to get back in.")
			_fetch_status()
		elif join_attempt and not down_active:
			_show_down(0.0, "")
			_fetch_status()

func _handle_msg(msg: Dictionary)-> void:
	match msg.get("type", ""):
		"down":
			if joined:
				_reset_session()
				join_attempt = true
			_show_down(float(msg.get("back_at", 0)), str(msg.get("note", "")), bool(msg.get("prelive", false)), int(msg.get("season", 1)))
		"welcome":
			my_id = int(msg["id"])
			my_color = _color_from_int(int(msg["color"]))
			car_pos = Vector3(float(msg["x"]), 0, float(msg["z"]))
			heading = float(msg["heading"])
			speed = 0.0
			car = _make_car(my_color, my_name, my_vehicle)
			if not low_gfx:
				var sl: = SpotLight3D.new()
				sl.position = Vector3(0, 1.1, 3.6)
				sl.rotation_degrees = Vector3(-6, 180, 0)
				sl.spot_range = 38.0
				sl.spot_angle = 30.0
				sl.light_energy = 2.2
				sl.light_color = Color(1.0, 0.95, 0.8)
				car.add_child(sl)
			add_child(car)
			joined = true
			join_attempt = false
			_hide_down()
			join_panel.visible = false
			hud.visible = true
			cam_heading = heading
			cam_init = true
			ap_last_pos = Vector2(car_pos.x, car_pos.z)
			down_prelive = false
			print("[GAME] joined as ", my_name, " id ", my_id, " vehicle ", my_vehicle, " spawn ", car_pos)
		"snapshot":
			var t = msg["tornado"]
			tornado_pos = Vector3(float(t["x"]), 0, float(t["z"]))
			tornado_strength = float(t["strength"])
			var seen: = { }
			var rows: Array = []
			for p in msg["players"]:
				var pid: = int(p["id"])
				var hits: = int(p.get("hits", 0))
				rows.append("%s%s   probes delivered: %d" % [str(p["name"]), " (you)" if pid == my_id else "", hits])
				if pid == my_id:
					my_hits = hits
					continue
				seen[pid]= true
				var veh: = str(p.get("vehicle", "dominator"))
				if remotes.has(pid) and str(remotes[pid].get("vehicle", "")) != veh:
					remotes[pid]["node"].queue_free()
					remotes.erase(pid)
				if not remotes.has(pid):
					var node: = _make_car(_color_from_int(int(p["color"])), str(p["name"]), veh)
					node.position = Vector3(float(p["x"]), 0, float(p["z"]))
					add_child(node)
					remotes[pid]= { "node": node, "target": p, "name": str(p["name"]), "vehicle": veh, "color": _color_from_int(int(p["color"]))}
					var d: = Vector2(float(p["x"])- car_pos.x, float(p["z"])- car_pos.z).length()
					print("[GAME] REMOTE SEEN: ", p["name"], " vehicle ", veh, " distance ", snappedf(d, 0.1), " m")
				remotes[pid]["target"]= p
				remotes[pid]["node"].get_node("Stakes").visible = bool(p["anchored"])
			for pid in remotes.keys():
				if not seen.has(pid):
					remotes[pid]["node"].queue_free()
					remotes.erase(pid)
			var lines: Array[String] = []
			for r in rows:
				lines.append(str(r))
			player_list_label.text = "IN THIS WORLD\n• " + "\n• ".join(lines)
			var pseen: = { }
			for q in msg.get("probes", []):
				var qid: = int(q["id"])
				pseen[qid] = true
				var pos: = Vector3(float(q["x"]), float(q["y"]), float(q["z"]))
				if not probes.has(qid):
					var owner_id: = int(q["owner"])
					var col: = my_color
					if remotes.has(owner_id):
						col = remotes[owner_id]["color"]
					var pn: = _make_probe(col)
					pn.position = pos
					add_child(pn)
					probes[qid] = { "node": pn, "target": pos, "owner": owner_id, "st": str(q["st"]) }
					if owner_id == my_id:
						print("[GAME] PROBE LAUNCHED id ", qid)
				probes[qid]["target"] = pos
				if str(q["st"]) != str(probes[qid]["st"]):
					probes[qid]["st"] = str(q["st"])
					if int(probes[qid]["owner"]) == my_id:
						print("[GAME] probe ", qid, " now ", q["st"])
			for qid in probes.keys():
				if not pseen.has(qid):
					probes[qid]["node"].queue_free()
					probes.erase(qid)
		"hit":
			var who: = str(msg.get("name", "?"))
			var mine: = int(msg.get("id", -1)) == my_id
			_feed("%s's probe went in!   wind %d mph   EF%d" % [who, int(msg.get("wind", 0)), int(msg.get("ef", 0))])
			print("[GAME] HIT by ", who, " delivered ", int(msg.get("hits", 0)), " wind ", int(msg.get("wind", 0)), " mine ", mine)
			if mine:
				inside_reading = msg
				reading_label.text = "PROBE DATA\nWind speed:  %d mph\nPressure:  %d mb\nRating:  EF%d\nShot from:  %d m\nProbes you delivered:  %d" % [
					int(msg.get("wind", 0)), int(msg.get("pressure", 0)), int(msg.get("ef", 0)), int(msg.get("dist", 0)), int(msg.get("hits", 0))]
				reading_panel.visible = true
				reading_t = 11.0
				_start_inside()

func _feed(text: String)-> void:
	feed.append({ "s": text, "t": 9.0 })
	while feed.size() > 5:
		feed.pop_front()

func _color_from_int(c: int)-> Color:
	return Color(float((c >> 16)& 255)/ 255.0, float((c >> 8)& 255)/ 255.0, float(c & 255)/ 255.0)

# ---------------------------------------------------------------- input
func _fire_probe()-> void:
	if not joined or probe_cool > 0.0:
		return
	if ws.get_ready_state()== WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify({ "type": "probe" }))
		probe_cool = PROBE_COOLDOWN
		print("[GAME] probe fired")

func _start_inside()-> void:
	if not joined:
		return
	inside_t = 0.0
	inner_wall.visible = true
	eye_disc.visible = true
	inside_panel.visible = true
	rain.emitting = false
	print("[GAME] INSIDE VIEW start")

func _end_inside()-> void:
	if inside_t < 0.0:
		return
	inside_t = -1.0
	inner_wall.visible = false
	eye_disc.visible = false
	inside_panel.visible = false
	rain.emitting = true
	camera.fov = 70.0
	env.fog_density = 0.006
	cam_init = false
	print("[GAME] INSIDE VIEW end")

func _set_low(v: bool)-> void:
	low_gfx = v
	sun.shadow_enabled = not v
	rain.amount = 220 if v else 650
	dust.amount = 40 if v else 110
	_feed("Graphics: " + ("LOW (faster)" if v else "HIGH"))

func _input(event: InputEvent)-> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if joined:
			if event.keycode == KEY_SPACE:
				anchored = not anchored
				if anchored:
					speed = 0.0
				anchored_label.visible = anchored
				if car:
					car.get_node("Stakes").visible = anchored
				print("[GAME] anchored=", anchored)
			elif event.keycode == KEY_F:
				_fire_probe()
			elif event.keycode == KEY_V:
				if inside_t < 0.0:
					inside_reading = { }
					_start_inside()
				else:
					_end_inside()
			elif event.keycode == KEY_G:
				_set_low(not low_gfx)
		if event.keycode == KEY_ENTER and not joined and join_panel.visible:
			join_game()

func _unhandled_input(event: InputEvent)-> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and joined:
		_fire_probe()

func _key(code: Key)-> bool:
	return Input.is_physical_key_pressed(code)

# ---------------------------------------------------------------- frame
func _process(delta: float)-> void:
	delta = minf(delta, 0.083)
	elapsed += delta
	_poll_ws()
	if down_active:
		_update_down(delta)
	if joined:
		_step_game(delta)
		send_acc += delta
		if send_acc >= 0.066:
			send_acc = 0.0
			if ws.get_ready_state()== WebSocketPeer.STATE_OPEN:
				ws.send_text(JSON.stringify({
					"type": "state", "x": car_pos.x, "z": car_pos.z,
					"heading": heading, "speed": speed, "anchored": anchored
				}))
		log_acc += delta
		if log_acc >= 2.0:
			log_acc = 0.0
			print("[GAME] pos ", snappedf(car_pos.x, 0.1), ",", snappedf(car_pos.z, 0.1),
				" speed ", snappedf(speed, 0.1), " remotes ", remotes.size(), " probes ", probes.size(), " delivered ", my_hits,
				" tornado_dist ", snappedf(Vector2(tornado_pos.x - car_pos.x, tornado_pos.z - car_pos.z).length(), 0.1),
				" fps ", Engine.get_frames_per_second())
		if arg_insideat > 0.0 and elapsed >= arg_insideat:
			arg_insideat = -1.0
			_start_inside()
	_step_storm(delta)
	if arg_screenshot != "" and not screenshot_done and elapsed >= arg_shotat:
		screenshot_done = true
		_take_screenshot()
	if arg_lifetime > 0.0 and elapsed >= arg_lifetime:
		print("[GAME] lifetime reached, quitting")
		get_tree().quit()

func _step_storm(delta: float)-> void:
	tornado_node.position.x = lerpf(tornado_node.position.x, tornado_pos.x, minf(1.0, delta * 3.0))
	tornado_node.position.z = lerpf(tornado_node.position.z, tornado_pos.z, minf(1.0, delta * 3.0))
	var ts: = 0.7 + tornado_strength * 0.25
	tornado_node.scale = Vector3(ts, 1, ts)
	wall_cloud.position = Vector3(tornado_node.position.x, FUNNEL_H - 1.5, tornado_node.position.z)
	wall_cloud.rotation.y -= delta * 0.25
	# lightning
	flash_next -= delta
	if flash_next <= 0.0:
		flash_next = randf_range(3.5, 10.0) if inside_t < 0.0 else randf_range(1.2, 2.6)
		_strike()
	if flash_t > 0.0:
		flash_t -= delta
		flash_level = 1.0 if (flash_t > 0.24 or (flash_t < 0.16 and flash_t > 0.08)) else 0.15
		if flash_t <= 0.0:
			flash_level = 0.0
			bolt.visible = false
		else:
			bolt.visible = flash_level > 0.5
	sun.light_energy = 0.75 + flash_level * 2.2
	env.ambient_light_energy = 0.55 + flash_level * 0.9
	env.background_color = Color(0.3, 0.33, 0.38).lerp(Color(0.6, 0.65, 0.78), flash_level * 0.6)
	cloud_mat.set_shader_parameter("t", elapsed)
	cloud_mat.set_shader_parameter("flash", flash_level)
	for m in funnel_mats:
		m.set_shader_parameter("t", elapsed)
		m.set_shader_parameter("flash", flash_level)
	for d in debris:
		d["a"] = float(d["a"]) + float(d["w"]) * delta
		d["h"] = float(d["h"]) + float(d["up"]) * delta
		if float(d["h"]) > 0.8:
			d["h"] = 0.02
		var h: float = d["h"]
		var r: = _funnel_r(h) * float(d["k"]) + 0.8
		var sw: = _sway(h)
		var n: MeshInstance3D = d["n"]
		n.position = Vector3(sin(float(d["a"])) * r + sw.x, h * FUNNEL_H + 0.6, cos(float(d["a"])) * r + sw.y)
		n.rotation += Vector3(2.1, 3.3, 1.7) * delta
	rain.position = camera.position + Vector3(0, 13, 0) - camera.global_transform.basis.z * 22.0
	if reading_t > 0.0:
		reading_t -= delta
		if reading_t <= 0.0:
			reading_panel.visible = false
	var ftxt: = ""
	for f in feed:
		f["t"] = float(f["t"]) - delta
		ftxt += str(f["s"]) + "\n"
	feed = feed.filter(func(f): return float(f["t"]) > 0.0)
	feed_label.text = ftxt
	probe_cool = maxf(0.0, probe_cool - delta)
	for qid in probes:
		var pr: Dictionary = probes[qid]
		var pn: Node3D = pr["node"]
		var tg: Vector3 = pr["target"]
		pn.position = pn.position.lerp(tg, 1.0 - exp(-14.0 * delta))
		pn.rotation.y += delta * 9.0

func _take_screenshot()-> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img: = get_viewport().get_texture().get_image()
	var path: = arg_screenshot
	img.save_png(path)
	print("[GAME] screenshot saved: ", path)

func _lerp_angle(a: float, b: float, t: float)-> float:
	return a + wrapf(b - a, - PI, PI)* t

func _resolve_collisions()-> void:
	var p: = Vector2(car_pos.x, car_pos.z)
	for c in colliders:
		if c["t"]== "dot":
			var ctr: Vector2 = c["c"]
			var rr: float = float(c["r"])+ CAR_R
			var d: = p - ctr
			var d2: = d.length_squared()
			if d2 < rr * rr:
				d = d.normalized()if d2 > 0.0001 else Vector2(1, 0)
				p = ctr + d * rr
		else:
			var mn: Vector2 = c["mn"]- Vector2(CAR_R, CAR_R)
			var mx: Vector2 = c["mx"]+ Vector2(CAR_R, CAR_R)
			if p.x > mn.x and p.x < mx.x and p.y > mn.y and p.y < mx.y:
				var push_l: = p.x - mn.x
				var push_r: = mx.x - p.x
				var push_t: = p.y - mn.y
				var push_b: = mx.y - p.y
				var m: = minf(minf(push_l, push_r), minf(push_t, push_b))
				if m == push_l:
					p.x = mn.x
				elif m == push_r:
					p.x = mx.x
				elif m == push_t:
					p.y = mn.y
				else:
					p.y = mx.y
	car_pos.x = p.x
	car_pos.z = p.y

func _drive_input(delta: float)-> Vector2:
	if arg_autopilot or arg_driveto:
		var me: = Vector2(car_pos.x, car_pos.z)
		var target: Vector2
		if arg_driveto:
			target = arg_driveto_pos
		else:
			# v2 autopilot: chase the tornado, circle it at a safe distance and shoot probes
			var tp: = Vector2(tornado_pos.x, tornado_pos.z)
			var away: = me - tp
			var dist: = away.length()
			var dirv: = away.normalized() if dist > 0.1 else Vector2(1, 0)
			var tang: = Vector2(-dirv.y, dirv.x) * ap_side
			if dist > 85.0:
				target = tp + dirv * 60.0
			elif dist < 48.0:
				target = me + dirv * 30.0 + tang * 10.0
			else:
				target = tp + (dirv * 62.0 + tang * 30.0)
			if dist < 105.0 and probe_cool <= 0.0 and toss.is_empty():
				_fire_probe()
				probe_cool = 3.0
		var to: = target - me
		var desired: = atan2(to.x, to.y)
		var diff: = wrapf(desired - heading, - PI, PI)
		var steer: = clampf(diff * 1.6, -1.0, 1.0)
		ap_move_acc += me.distance_to(ap_last_pos)
		ap_last_pos = me
		ap_check_t += delta
		if ap_check_t >= 1.0:
			if ap_move_acc < 0.4 and ap_reverse_t <= 0.0:
				ap_reverse_t = 0.9
				ap_side = - ap_side
			ap_move_acc = 0.0
			ap_check_t = 0.0
		if ap_reverse_t > 0.0:
			ap_reverse_t -= delta
			return Vector2(-1.0, - steer)
		if arg_driveto and to.length() < 3.0:
			return Vector2(0.0, 0.0)
		var cruise: = 15.0 if absf(diff)< 1.0 else 8.0
		var throttle: = 1.0
		if speed >= cruise:
			throttle = 0.0
		return Vector2(throttle, steer)
	if arg_testdrive and elapsed >= 0.8 and elapsed <= 2.2:
		return Vector2(0.3, 0.0)
	var throttle: = 0.0
	if _key(KEY_W)or _key(KEY_UP):
		throttle = 1.0
	elif _key(KEY_S)or _key(KEY_DOWN):
		throttle = -1.0
	var steer: =(1.0 if(_key(KEY_A)or _key(KEY_LEFT))else 0.0)-(1.0 if(_key(KEY_D)or _key(KEY_RIGHT))else 0.0)
	return Vector2(throttle, steer)

func _step_game(delta: float)-> void:
	var viewing: = inside_t >= 0.0
	if not toss.is_empty():
		toss["t"]= float(toss["t"])+ delta
		car_pos.x += float(toss["vx"])* delta
		car_pos.z += float(toss["vz"])* delta
		car_y = maxf(0.0, car_y + float(toss["vy"])* delta)
		toss["vy"]= float(toss["vy"])- 22.0 * delta
		if car_y <= 0.0 and float(toss["vy"])< 0.0:
			toss["vy"]= - float(toss["vy"])* 0.35
		_resolve_collisions()
		if float(toss["t"])> 1.6:
			toss.clear()
			car_y = 0.0
			toss_spin = 0.0
			tossed_label.visible = false
		else:
			toss_spin += delta * 9.0
	else:
		if not anchored:
			var inp: = Vector2.ZERO if viewing else _drive_input(delta)
			var ramp: = 5.0 if inp.y != 0.0 else 7.0
			steer_smooth = move_toward(steer_smooth, inp.y, ramp * delta)
			if inp.x > 0.0:
				speed += 22.0 * inp.x * delta
			elif inp.x < 0.0:
				speed += 16.0 * inp.x * delta
			else:
				speed -= speed * (3.0 if viewing else 1.4) * delta
			speed = clampf(speed, -9.0, 30.0)
			if absf(speed)> 0.15:
				var sf: = 1.0 /(1.0 + absf(speed)* 0.045)
				heading += steer_smooth * 1.9 * sf * delta *(1.0 if speed >= 0.0 else -1.0)
			var fwd: = Vector3(sin(heading), 0, cos(heading))
			car_pos += fwd * speed * delta
			var lim: = WORLD / 2.0 - 4.0
			car_pos.x = clampf(car_pos.x, - lim, lim)
			car_pos.z = clampf(car_pos.z, - lim, lim)
			_resolve_collisions()
		var d_t: = Vector2(tornado_pos.x - car_pos.x, tornado_pos.z - car_pos.z).length()
		# while you watch the inside view your vehicle cannot be tossed (you cannot steer then)
		if not anchored and not viewing and d_t < 16.0 + tornado_strength * 4.0:
			var ang: = atan2(car_pos.x - tornado_pos.x, car_pos.z - tornado_pos.z)
			toss = { "t": 0.0, "vx": sin(ang)* 16.0, "vz": cos(ang)* 16.0, "vy": 13.0 }
			speed = 0.0
			tossed_label.visible = true
			print("[GAME] TOSSED by the tornado!")
	if car:
		car.position = Vector3(car_pos.x, car_y, car_pos.z)
		car.rotation = Vector3(0, heading, sin(toss_spin)* 0.5 if not toss.is_empty()else 0.0)
		var cups: = car.get_node_or_null("Cups")
		if cups:
			cups.rotation.y += delta * (6.0 + 400.0 / maxf(d_tornado(), 20.0))
	for pid in remotes:
		var r: Dictionary = remotes[pid]
		var node: Node3D = r["node"]
		var t: Dictionary = r["target"]
		var pk: = 1.0 - exp(-10.0 * delta)
		node.position.x = lerpf(node.position.x, float(t["x"]), pk)
		node.position.z = lerpf(node.position.z, float(t["z"]), pk)
		var vh: float = float(r.get("vis_h", float(t["heading"])))
		vh = _lerp_angle(vh, float(t["heading"]), pk)
		r["vis_h"]= vh
		node.rotation.y = vh
		var rc: = node.get_node_or_null("Cups")
		if rc:
			rc.rotation.y += delta * 8.0
	var dx: = tornado_pos.x - car_pos.x
	var dz: = tornado_pos.z - car_pos.z
	var dist: = Vector2(dx, dz).length()
	if viewing:
		_step_inside(delta)
	else:
		if not cam_init:
			cam_heading = heading
			cam_init = true
			camera.position = Vector3(car_pos.x, 4.4, car_pos.z) - Vector3(sin(heading), 0, cos(heading)) * 9.5
		cam_heading = _lerp_angle(cam_heading, heading, 1.0 - exp(-3.8 * delta))
		var cam_back: = Vector3(sin(cam_heading), 0, cos(cam_heading))
		var target_cam: = Vector3(car_pos.x, 0, car_pos.z)- cam_back * 9.5 + Vector3(0, car_y + 4.4, 0)
		camera.position = camera.position.lerp(target_cam, 1.0 - exp(-5.5 * delta))
		camera.look_at(Vector3(car_pos.x, 3.2 + car_y, car_pos.z)+ cam_back * 6.0)
	tornado_dist_label.text = "TORNADO %d m  (EF%d)" %[int(dist), clampi(int(round(tornado_strength)), 1, 5)]
	var rel: = atan2(dx, dz)- heading
	tornado_arrow.rotation_degrees = - rad_to_deg(rel)
	if probe_cool > 0.0:
		probe_label.text = "PROBE RELOADING..."
	elif dist > 130.0:
		probe_label.text = "PROBE READY - GET CLOSER (reach 130 m)"
	else:
		probe_label.text = "PROBE READY - PRESS F"

func d_tornado()-> float:
	return Vector2(tornado_pos.x - car_pos.x, tornado_pos.z - car_pos.z).length()

func _step_inside(delta: float)-> void:
	inside_t += delta
	var k: = clampf(inside_t / INSIDE_TIME, 0.0, 1.0)
	if k >= 1.0:
		_end_inside()
		return
	var ts: = tornado_node.scale.x
	var hgt: = 2.2 + 26.0 * smoothstep(0.0, 1.0, k)
	var h01: = hgt / FUNNEL_H
	var sw: = _sway(h01) * ts
	var a: = inside_t * 1.5
	var base: = tornado_node.position + Vector3(sw.x, 0, sw.y)
	var pos: = base + Vector3(sin(a) * 0.7, hgt, cos(a) * 0.7)
	var up_k: = smoothstep(0.3, 0.75, k)
	var look_a: = inside_t * 0.8
	var wall: = Vector3(sin(look_a) * 6.0, hgt + 3.0, cos(look_a) * 6.0)
	var top_sw: = _sway(0.85) * ts
	var top: = Vector3(top_sw.x, FUNNEL_H * 0.98, top_sw.y)
	var tgt: = tornado_node.position + wall.lerp(top, up_k)
	camera.position = pos
	camera.fov = 96.0
	env.fog_density = 0.0008
	camera.look_at(tgt, Vector3(sin(look_a + 1.6), 0.6 * (1.0 - up_k) + 0.05, cos(look_a + 1.6)).normalized())
	var wind: = int(inside_reading.get("wind", 60 + int(tornado_strength * 28.0)))
	var pres: = int(inside_reading.get("pressure", -int(20 + tornado_strength * 12.0)))
	var wob: = int(sin(inside_t * 9.0) * 6.0)
	inside_label.text = "PROBE CAM - INSIDE THE FUNNEL\nwind %d mph    pressure %d mb    height %d m    spin %d rpm" % [
		wind + wob, pres - int(k * 6.0), int(hgt), 20 + int(tornado_strength * 9.0) + wob / 3]
