extends Node3D
## Construit la maison (32 x 22 m) : pièces, murs, fenêtres, lumières,
## meubles fouillables avec portes / tiroirs / couvercles animés,
## décor, télé, et graphe de déplacement pour l'IA.

const MU = preload("res://scripts/mesh_util.gd")
const FX = preload("res://scripts/fx.gd")
const HidingSpot = preload("res://scripts/hiding_spot.gd")

const WALL_H := 2.7
const DOOR_H := 2.15
const T := 0.2
const DOOR_W := 1.4
const W := 29.0
const D := 19.0

# La maison est construite avec un plan "large" puis resserrée :
# les meubles collés aux murs gardent leur distance au mur, le reste est compressé.
const OLD_A: Array[float] = [0.0, 11.0, 17.0, 25.0, 32.0]
const NEW_A: Array[float] = [0.0, 9.5, 15.0, 23.0, 29.0]
const OLD_C: Array[float] = [0.0, 9.0, 14.0, 21.0, 27.0, 32.0]
const NEW_C: Array[float] = [0.0, 8.0, 12.5, 18.5, 24.0, 29.0]
const OLD_Z: Array[float] = [0.0, 9.0, 12.0, 22.0]
const NEW_Z: Array[float] = [0.0, 8.0, 11.0, 19.0]
const HALL_Z1 := 11.0
const BAND := 1.2

const COL_WALL := Color(0.93, 0.88, 0.78)
const COL_WOOD := Color(0.6, 0.4, 0.24)
const COL_DARK_WOOD := Color(0.38, 0.24, 0.15)
const COL_LIGHT_WOOD := Color(0.8, 0.66, 0.46)
const COL_WHITE := Color(0.94, 0.94, 0.91)
const COL_TRIM := Color(0.98, 0.97, 0.94)
const COL_METAL := Color(0.62, 0.64, 0.67)
const COL_BLACK := Color(0.12, 0.12, 0.13)
const COL_INSIDE := Color(0.22, 0.18, 0.15)
const CLUTTER: Array[Color] = [Color(0.9, 0.9, 0.85), Color(0.3, 0.5, 0.85), Color(0.85, 0.3, 0.25), Color(0.95, 0.8, 0.3), Color(0.4, 0.7, 0.4)]

var rooms: Dictionary = {
	"salon": Rect2(0, 0, 11, 9),
	"salle à manger": Rect2(11, 0, 6, 9),
	"cuisine": Rect2(17, 0, 8, 9),
	"garage": Rect2(25, 0, 7, 9),
	"couloir": Rect2(0, 9, 32, 3),
	"chambre": Rect2(0, 12, 9, 10),
	"salle de bain": Rect2(9, 12, 5, 10),
	"chambre du petit": Rect2(14, 12, 7, 10),
	"bureau": Rect2(21, 12, 6, 10),
	"buanderie": Rect2(27, 12, 5, 10),
}

# Points "centre de pièce" pour l'IA
var nodes: Dictionary = {
	"salon": Vector2(8.5, 4.5),
	"salle à manger": Vector2(14, 7.2),
	"cuisine": Vector2(21, 6),
	"garage": Vector2(27, 6.5),
	"chambre": Vector2(4.5, 17),
	"salle de bain": Vector2(11.5, 17),
	"chambre du petit": Vector2(17.5, 17),
	"bureau": Vector2(24, 17),
	"buanderie": Vector2(29.5, 17),
}

# [position, le mur court le long de X ?, pièce A, pièce B ("couloir" = noeud du couloir à ce x)]
var doors: Array = [
	[Vector2(11, 4.5), false, "salon", "salle à manger"],
	[Vector2(17, 4.5), false, "salle à manger", "cuisine"],
	[Vector2(25, 6), false, "cuisine", "garage"],
	[Vector2(8.5, 9), true, "salon", "couloir"],
	[Vector2(14, 9), true, "salle à manger", "couloir"],
	[Vector2(21, 9), true, "cuisine", "couloir"],
	[Vector2(4.5, 12), true, "chambre", "couloir"],
	[Vector2(11.5, 12), true, "salle de bain", "couloir"],
	[Vector2(17.5, 12), true, "chambre du petit", "couloir"],
	[Vector2(24, 12), true, "bureau", "couloir"],
	[Vector2(9, 17), false, "chambre", "salle de bain"],
	# passages entre les chambres : on peut faire le tour et semer la femme
	[Vector2(14, 17.2), false, "salle de bain", "chambre du petit"],
	[Vector2(21, 16.5), false, "chambre du petit", "bureau"],
	[Vector2(27, 17.3), false, "bureau", "buanderie"],
]

var hall_z := 9.25
var hide_spots: Array = []
var debug_spawn := Vector3(11.5, 0, 18.6)
var debug_spawn_armoire := Vector3(1.5, 0, 15.0)

var spots: Array[HidingSpot] = []
var astar := AStar3D.new()
var node_ids: Dictionary = {}

var couch_sit_pos := Vector3(4.5, 0, 5.9)
var couch_return_pos := Vector3(4.5, 0, 4.7)

var tv_players: Array[MeshInstance3D] = []
var tv_ball: MeshInstance3D
var tv_label: Label3D
var tv_halftime := false
var _tv_t := 0.0
var tv_glow: OmniLight3D
var _rng := RandomNumberGenerator.new()
var _parent: Node3D = null
var _base_y := 0.0
var room_lights: Array = []
var room_floor: Dictionary = {}


func _par() -> Node3D:
	return _parent if _parent else self


func _seg_map(v: float, olds: Array[float], news: Array[float]) -> float:
	var last := olds.size() - 2
	for i in olds.size() - 1:
		var a := olds[i]
		var b := olds[i + 1]
		if v <= b or i == last:
			var a2 := news[i]
			var b2 := news[i + 1]
			if v - a < BAND:
				return a2 + (v - a)
			if b - v < BAND:
				return b2 - (b - v)
			return a2 + BAND + (v - a - BAND) * (b2 - a2 - 2.0 * BAND) / (b - a - 2.0 * BAND)
	return v


func mx(x: float, z_old: float) -> float:
	if z_old < 10.5:
		return _seg_map(x, OLD_A, NEW_A)
	return _seg_map(x, OLD_C, NEW_C)


func mz(z: float) -> float:
	return _seg_map(z, OLD_Z, NEW_Z)


func m(v: Vector3) -> Vector3:
	return Vector3(mx(v.x, v.z), v.y, mz(v.z))


func _remap_layout() -> void:
	# Meubles et décor déjà construits (coordonnées "larges") -> plan resserré
	for c in get_children():
		var n := c as Node3D
		if n:
			n.position = m(n.position)
	for key in rooms.keys():
		var r: Rect2 = rooms[key]
		var zc := r.get_center().y
		var p0 := Vector2(mx(r.position.x, zc), mz(r.position.y))
		var p1 := Vector2(mx(r.end.x, zc), mz(r.end.y))
		rooms[key] = Rect2(p0, p1 - p0)
	for key in nodes.keys():
		var nv: Vector2 = nodes[key]
		nodes[key] = Vector2(mx(nv.x, nv.y), mz(nv.y))
	for dd in doors:
		var p: Vector2 = dd[0]
		dd[0] = Vector2(mx(p.x, p.y), mz(p.y))
	couch_sit_pos = m(couch_sit_pos)
	couch_return_pos = m(couch_return_pos)
	debug_spawn = m(debug_spawn)
	debug_spawn_armoire = m(debug_spawn_armoire)
	hall_z = mz(10.5) + 0.6


func build() -> void:
	_rng.seed = 1234
	MU.register_style(COL_WALL, "plaster")
	for c in [COL_WOOD, COL_DARK_WOOD, COL_LIGHT_WOOD, COL_WOOD.darkened(0.06), COL_DARK_WOOD.darkened(0.06), COL_LIGHT_WOOD.darkened(0.06), Color(0.82, 0.74, 0.62)]:
		MU.register_style(c, "wood")
	MU.register_style(COL_METAL, "metal")
	_build_salon()
	_build_salle_a_manger()
	_build_cuisine()
	_build_garage()
	_build_couloir()
	_build_chambre()
	_build_sdb()
	_build_chambre_petit()
	_build_bureau()
	_build_buanderie()
	_remap_layout()
	unlock_map = UNLOCK_BIG.duplicate() if big_map else UNLOCK.duplicate()
	rooms["couloir"] = Rect2(-WING if big_map else 0.0, 8.0, CAGE_X + (WING if big_map else 0.0), HALL_Z1 - 8.0)
	rooms["cage d'escalier"] = Rect2(CAGE_X, 8.0, W - CAGE_X, HALL_Z1 - 8.0)
	for key in rooms:
		room_floor[key] = 0
	_build_floors()
	_build_walls()
	_build_windows()
	_build_lights()
	_build_stairs()
	_build_upstairs()
	if big_map:
		_build_wing()
	_build_door_leaves()
	_build_graph()
	for sp in spots:
		sp.room = room_of(sp.global_position)
		_mark_special(sp)
	set_unlocked(1)
	optimize_static()


func _clutter_col() -> Color:
	return CLUTTER[_rng.randi() % CLUTTER.size()]


# ================================================================ sols, murs, fenêtres, lumières

func _build_floors() -> void:
	var ground := StaticBody3D.new()
	add_child(ground)
	MU.collider_box(ground, Vector3(W + 50, 0.2, D + 10), Vector3(W * 0.5 - 10.0, -0.1, D * 0.5))
	MU.box(self, Vector3(W + 60, 0.1, D + 60), Vector3(W * 0.5, -0.12, D * 0.5), Color(0.38, 0.62, 0.3))

	var floor_mats: Dictionary = {
		"salon": _planks_mat(Color(0.66, 0.46, 0.3), rooms["salon"].size),
		"salle à manger": _planks_mat(Color(0.55, 0.36, 0.24), rooms["salle à manger"].size),
		"cuisine": _checker_mat(Color(0.95, 0.94, 0.9), Color(0.25, 0.28, 0.32), rooms["cuisine"].size, 0.5),
		"garage": _flat_mat(Color(0.52, 0.52, 0.53)),
		"couloir": _planks_mat(Color(0.62, 0.44, 0.3), rooms["couloir"].size),
		"cage d'escalier": _planks_mat(Color(0.62, 0.44, 0.3), rooms["cage d'escalier"].size),
		"chambre": _flat_mat(Color(0.55, 0.62, 0.78)),
		"salle de bain": _checker_mat(Color(0.88, 0.95, 0.98), Color(0.55, 0.75, 0.85), rooms["salle de bain"].size, 0.3),
		"chambre du petit": _flat_mat(Color(0.6, 0.8, 0.6)),
		"bureau": _planks_mat(Color(0.5, 0.34, 0.22), rooms["bureau"].size),
		"buanderie": _checker_mat(Color(0.85, 0.85, 0.82), Color(0.7, 0.7, 0.68), rooms["buanderie"].size, 0.4),
	}
	for key in rooms:
		var r: Rect2 = rooms[key]
		var pm := PlaneMesh.new()
		pm.size = r.size
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.position = Vector3(r.position.x + r.size.x * 0.5, 0.002, r.position.y + r.size.y * 0.5)
		mi.material_override = floor_mats[key]
		add_child(mi)

	# Dalle entre le rez-de-chaussée et l'étage (plafond en bas, sol en haut), trouée pour l'escalier
	var slab := StaticBody3D.new()
	add_child(slab)
	var hx0 := STAIR_X_BOT
	var hx1 := STAIR_X_TOP
	var hz0 := 8.0
	var hz1 := STAIR_Z1 + 0.05
	var e := T * 0.5
	var pieces: Array[Rect2] = [
		Rect2(-e, -e, W + T, hz0 + e),
		Rect2(-e, hz1, W + T, D + e - hz1),
		Rect2(-e, hz0, hx0 + e, hz1 - hz0),
		Rect2(hx1, hz0, W + e - hx1, hz1 - hz0),
	]
	for r in pieces:
		var size := Vector3(r.size.x, 0.1, r.size.y)
		var pos := Vector3(r.position.x + r.size.x * 0.5, WALL_H + 0.05, r.position.y + r.size.y * 0.5)
		MU.box(slab, size, pos, Color(0.97, 0.96, 0.93))
		MU.collider_box(slab, size, pos)
		_occ_box(slab, size - Vector3(0.1, 0.04, 0.1), pos)


func _flat_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	m.normal_enabled = true
	m.normal_texture = MU.noise_tex("fabric", true)
	m.normal_scale = 0.4
	m.uv1_scale = Vector3(6, 6, 1)
	return m


func _checker_mat(c1: Color, c2: Color, size: Vector2, tile: float) -> StandardMaterial3D:
	var img := Image.create(2, 2, false, Image.FORMAT_RGB8)
	img.set_pixel(0, 0, c1)
	img.set_pixel(1, 1, c1)
	img.set_pixel(1, 0, c2)
	img.set_pixel(0, 1, c2)
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.uv1_scale = Vector3(size.x / (tile * 2.0), size.y / (tile * 2.0), 1)
	m.roughness = 0.35
	return m


func _planks_mat(c: Color, size: Vector2) -> StandardMaterial3D:
	var img := Image.create(8, 1, false, Image.FORMAT_RGB8)
	var shades: Array[float] = [1.0, 0.9, 1.05, 0.94, 0.98, 0.88, 1.03, 0.92]
	for i in 8:
		img.set_pixel(i, 0, c * shades[i])
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.uv1_scale = Vector3(size.x / 1.6, 1, 1)
	m.roughness = 0.6
	m.normal_enabled = true
	m.normal_texture = MU.noise_tex("wood", true)
	m.normal_scale = 0.3
	return m


func _build_walls() -> void:
	var e := T * 0.5
	# coordonnées du plan "large", converties par _wall_m
	_wall_m(true, 0.0, -e, 32.0 + e, [])
	_wall_m(true, 22.0, -e, 32.0 + e, [])
	if big_map:
		# grande maison : le couloir continue vers l'aile ouest
		_wall(false, 0.0, -e, D + e, [hall_z])
	else:
		_wall_m(false, 0.0, -e, 22.0 + e, [])
	_wall_m(false, 32.0, -e, 22.0 + e, [])
	_wall_m(false, 11.0, 0.0, 9.0, [4.5])
	_wall_m(false, 17.0, 0.0, 9.0, [4.5])
	_wall_m(false, 25.0, 0.0, 9.0, [6.0])
	_wall_m(true, 9.0, 0.0, 32.0, [8.5, 14.0, 21.0])
	_wall_m(true, 12.0, 0.0, 32.0, [4.5, 11.5, 17.5, 24.0])
	_wall_m(false, 9.0, 12.0, 22.0, [17.0])
	_wall_m(false, 14.0, 12.0, 22.0, [17.2])
	_wall_m(false, 21.0, 12.0, 22.0, [16.5])
	_wall_m(false, 27.0, 12.0, 22.0, [17.3])


func _wall_m(along_x: bool, fixed: float, a: float, b: float, gaps: Array) -> void:
	var ng: Array = []
	if along_x:
		for g in gaps:
			ng.append(mx(float(g), fixed))
		_wall(true, mz(fixed), mx(a, fixed), mx(b, fixed), ng)
	else:
		var zmid := (a + b) * 0.5
		for g in gaps:
			ng.append(mz(float(g)))
		_wall(false, mx(fixed, zmid), mz(a), mz(b), ng)


func _wall(along_x: bool, fixed: float, a: float, b: float, gaps: Array, base_y: float = 0.0) -> void:
	var body := StaticBody3D.new()
	_par().add_child(body)
	var start: float = a
	var sorted_gaps: Array = gaps.duplicate()
	sorted_gaps.sort()
	for g in sorted_gaps:
		var g0: float = float(g) - DOOR_W * 0.5
		var g1: float = float(g) + DOOR_W * 0.5
		_wall_piece(body, along_x, fixed, start, g0, base_y, base_y + WALL_H, true)
		_wall_piece(body, along_x, fixed, g0, g1, base_y + DOOR_H, base_y + WALL_H, false)
		_door_frame(along_x, fixed, g0, g1, base_y)
		start = g1
	_wall_piece(body, along_x, fixed, start, b, base_y, base_y + WALL_H, true)


func _wall_piece(body: StaticBody3D, along_x: bool, fixed: float, s0: float, s1: float, y0: float, y1: float, base_trim: bool) -> void:
	if s1 - s0 <= 0.01:
		return
	var length := s1 - s0
	var h := y1 - y0
	var c := (s0 + s1) * 0.5
	var size: Vector3
	var pos: Vector3
	var base_size: Vector3
	if along_x:
		size = Vector3(length, h, T)
		pos = Vector3(c, y0 + h * 0.5, fixed)
		base_size = Vector3(length, 0.12, T + 0.04)
	else:
		size = Vector3(T, h, length)
		pos = Vector3(fixed, y0 + h * 0.5, c)
		base_size = Vector3(T + 0.04, 0.12, length)
	MU.box(body, size, pos, COL_WALL)
	MU.collider_box(body, size, pos)
	# occulteur : ce qui est derrière un mur plein n'est pas dessiné du tout
	if length > 0.6 and h > 0.5:
		var occ := OccluderInstance3D.new()
		var bo := BoxOccluder3D.new()
		if along_x:
			bo.size = Vector3(length - 0.04, h - 0.02, T * 0.5)
		else:
			bo.size = Vector3(T * 0.5, h - 0.02, length - 0.04)
		occ.occluder = bo
		occ.position = pos
		body.add_child(occ)
	if base_trim:
		MU.box(body, base_size, Vector3(pos.x, y0 + 0.06, pos.z), COL_TRIM)
	MU.box(body, Vector3(base_size.x, 0.08, base_size.z), Vector3(pos.x, y1 - 0.04, pos.z), COL_TRIM)


func _door_frame(along_x: bool, fixed: float, g0: float, g1: float, base_y: float = 0.0) -> void:
	var th := T + 0.06
	var posts: Array[float] = [g0 + 0.04, g1 - 0.04]
	for p in posts:
		if along_x:
			MU.box(_par(), Vector3(0.08, DOOR_H, th), Vector3(p, base_y + DOOR_H * 0.5, fixed), COL_TRIM)
		else:
			MU.box(_par(), Vector3(th, DOOR_H, 0.08), Vector3(fixed, base_y + DOOR_H * 0.5, p), COL_TRIM)
	var c := (g0 + g1) * 0.5
	if along_x:
		MU.box(_par(), Vector3(g1 - g0, 0.08, th), Vector3(c, base_y + DOOR_H + 0.04, fixed), COL_TRIM)
	else:
		MU.box(_par(), Vector3(th, 0.08, g1 - g0), Vector3(fixed, base_y + DOOR_H + 0.04, c), COL_TRIM)


func _build_windows() -> void:
	for x in [1.7, 8.0, 12.6, 21.0]:
		_window(true, 0.0, mx(x, 0.0), 1.0)
	for x in [1.8, 7.2, 11.5, 17.5, 22.6, 30.5]:
		_window(true, D, mx(x, 22.0), -1.0)
	if not big_map:
		for z in [6.5, 18.5]:
			_window(false, 0.0, mz(z), 1.0)
	for z in [7.5, 19.0]:
		_window(false, W, mz(z), -1.0)


func _window(along_x: bool, fixed: float, c: float, inward: float, base_y: float = 0.0) -> void:
	var par := _par()
	var off := (T * 0.5 + 0.012) * inward
	var frame_size: Vector3
	var glass_size: Vector3
	var bar_v: Vector3
	var bar_h: Vector3
	var pos: Vector3
	if along_x:
		frame_size = Vector3(1.5, 1.2, 0.03)
		glass_size = Vector3(1.3, 1.0, 0.035)
		bar_v = Vector3(0.05, 1.0, 0.045)
		bar_h = Vector3(1.3, 0.05, 0.045)
		pos = Vector3(c, base_y + 1.6, fixed + off)
	else:
		frame_size = Vector3(0.03, 1.2, 1.5)
		glass_size = Vector3(0.035, 1.0, 1.3)
		bar_v = Vector3(0.045, 1.0, 0.05)
		bar_h = Vector3(0.045, 0.05, 1.3)
		pos = Vector3(fixed + off, base_y + 1.6, c)
	MU.box(par, frame_size, pos, COL_TRIM)
	var g := MU.box(par, glass_size, pos, Color(0.6, 0.82, 1.0))
	g.material_override = MU.mat(Color(0.6, 0.82, 1.0), 0.2, 1.4)
	MU.box(par, bar_v, pos, COL_TRIM)
	MU.box(par, bar_h, pos, COL_TRIM)
	var normal := Vector3(0, 0, inward) if along_x else Vector3(inward, 0, 0)
	var side := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var curtain_col := Color(0.85, 0.78, 0.6)
	MU.register_style(curtain_col, "fabric")
	for sgn in [-1.0, 1.0]:
		var cp: Vector3 = pos + side * (0.85 * sgn) + normal * 0.07
		cp.y = base_y + 1.45
		var csize := Vector3(0.32, 1.75, 0.06) if along_x else Vector3(0.06, 1.75, 0.32)
		MU.rbox(par, csize, cp, curtain_col, 0.025)
	var rod_pos: Vector3 = pos + normal * 0.09
	rod_pos.y = base_y + 2.36
	var rod := MU.cyl(par, 0.015, 2.1, rod_pos, COL_DARK_WOOD, -1.0, 8)
	if along_x:
		rod.rotation.z = PI * 0.5
	else:
		rod.rotation.x = PI * 0.5
	var sill_pos: Vector3 = pos + normal * 0.07
	sill_pos.y = base_y + 0.98
	var sill_size := Vector3(1.6, 0.04, 0.16) if along_x else Vector3(0.16, 0.04, 1.6)
	MU.rbox(par, sill_size, sill_pos, COL_TRIM, 0.01)
	var sun := SpotLight3D.new()
	par.add_child(sun)
	sun.global_position = pos + normal * 0.15 + Vector3(0, 0.4, 0)
	sun.look_at(pos + normal * 2.2 + Vector3(0, -1.9, 0), Vector3.UP)
	sun.light_color = Color(1.0, 0.66, 0.42)
	sun.light_energy = 0.7
	sun.spot_range = 5.0
	sun.spot_angle = 32.0
	sun.spot_attenuation = 0.8
	sun.shadow_enabled = false
	sun.light_cull_mask = 2 if base_y > 0.5 else 1


func _build_lights() -> void:
	for key in rooms:
		if int(room_floor.get(key, 0)) != 0 or key == "cage d'escalier":
			continue
		_room_lights(key, 0.0)


func _room_lights(key: String, base_y: float) -> void:
	var r: Rect2 = rooms[key]
	var positions: Array[Vector2] = []
	if r.size.x > 12.0:
		var n := int(ceil(r.size.x / 8.0))
		for i in n:
			positions.append(Vector2(r.position.x + r.size.x * (i + 0.5) / n, r.get_center().y))
	else:
		positions.append(r.get_center())
	for c in positions:
		var l := OmniLight3D.new()
		# soirée : lampes chaudes, assez basses et à décroissance douce (moins de « points chauds »
		# en haut des murs, coins moins gris)
		l.position = Vector3(c.x, base_y + 2.05, c.y)
		l.omni_range = minf(maxf(r.size.x, r.size.y), 9.0) * 1.05
		l.omni_attenuation = 0.7
		l.light_energy = 0.36
		l.light_specular = 0.35
		l.light_color = Color(0.85, 0.9, 1.0) if key == "garage" or key == "atelier" else Color(1.0, 0.84, 0.64)
		l.shadow_enabled = false
		l.light_size = 0.2
		l.shadow_blur = 1.5
		l.light_cull_mask = 2 if base_y > 0.5 else 1
		_par().add_child(l)
		room_lights.append(l)
		var lamp := MU.cyl(_par(), 0.25, 0.08, Vector3(c.x, base_y + WALL_H - 0.04, c.y), Color(1, 0.95, 0.8), 0.18, 16)
		lamp.material_override = MU.mat(Color(1, 0.93, 0.78), 0.5, 0.9)
	# poussière en suspension qui brille dans la lumière des lampes
	if key != "garage" and key != "jardin":
		motes.append(FX.ambient_motes(_par(), r, base_y, WALL_H))


# ================================================================ outils meubles

func _spot(label: String, pos: Vector3, size: Vector3, time: float = 1.2, rot_y: float = 0.0) -> HidingSpot:
	var b: HidingSpot = HidingSpot.new()
	b.display_name = label
	b.search_time = time
	b.size = size
	b.position = pos
	b.rotation.y = rot_y
	_par().add_child(b)
	MU.collider_box(b, size, Vector3(0, size.y * 0.5, 0))
	spots.append(b)
	return b


func _obstacle(pos: Vector3, size: Vector3, rot_y: float = 0.0) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.position = pos
	b.rotation.y = rot_y
	_par().add_child(b)
	MU.collider_box(b, size, Vector3(0, size.y * 0.5, 0))
	return b


## Porte sur charnière. hinge_side = -1 : charnière à gauche (la porte s'étend vers +X).
func _door(b: HidingSpot, hinge: Vector3, w: float, h: float, color: Color, hinge_side: float, glass: bool = false) -> Node3D:
	var piv := Node3D.new()
	piv.position = hinge
	b.add_child(piv)
	var cx := -hinge_side * w * 0.5
	MU.rbox(piv, Vector3(w - 0.008, h, 0.024), Vector3(cx, h * 0.5, 0.012), color, 0.008)
	if glass:
		var gl := MU.box(piv, Vector3(w - 0.14, h - 0.14, 0.01), Vector3(cx, h * 0.5, 0.026), Color(0.7, 0.85, 0.95))
		gl.material_override = MU.mat(Color(0.7, 0.85, 0.95), 0.1, 0.25)
	else:
		MU.box(piv, Vector3(w - 0.1, h - 0.1, 0.006), Vector3(cx, h * 0.5, 0.026), color.darkened(0.06))
	var hy := h * 0.5 if h > 1.0 else h * 0.8
	MU.rbox(piv, Vector3(0.022, minf(0.14, h * 0.3), 0.022), Vector3(-hinge_side * (w - 0.06), hy, 0.04), COL_METAL, 0.008)
	b.add_part(piv, "rotation:y", 1.75 * hinge_side)
	return piv


## Tiroir qui coulisse vers l'avant. center = centre de la façade.
func _drawer(b: HidingSpot, center: Vector3, w: float, h: float, depth: float, color: Color, slide: float = 0.32) -> Node3D:
	var n := Node3D.new()
	n.position = center
	b.add_child(n)
	MU.rbox(n, Vector3(w - 0.02, h - 0.02, 0.024), Vector3(0, 0, 0), color, 0.008)
	MU.rbox(n, Vector3(minf(0.18, w * 0.35), 0.024, 0.024), Vector3(0, h * 0.15, 0.03), COL_METAL, 0.008)
	var d := minf(depth, slide + 0.1)
	MU.box(n, Vector3(w - 0.08, h - 0.07, 0.015), Vector3(0, -0.01, -d), COL_INSIDE)
	for sx in [-1.0, 1.0]:
		MU.box(n, Vector3(0.015, h - 0.07, d), Vector3(sx * (w * 0.5 - 0.045), -0.01, -d * 0.5), color.darkened(0.06))
	MU.box(n, Vector3(w - 0.08, 0.015, d), Vector3(0, -h * 0.5 + 0.035, -d * 0.5), COL_INSIDE)
	for i in 3:
		MU.rbox(n, Vector3(_rng.randf_range(0.05, 0.12), 0.03, _rng.randf_range(0.05, 0.1)), Vector3(_rng.randf_range(-w * 0.3, w * 0.3), -h * 0.5 + 0.06, -_rng.randf_range(0.05, maxf(0.06, d - 0.05))), _clutter_col(), 0.008)
	b.add_part(n, "position:z", center.z + slide)
	return n


## Couvercle articulé à l'arrière (s'ouvre vers le haut). hinge = arête arrière supérieure.
func _lid(b: HidingSpot, hinge: Vector3, size: Vector3, color: Color, angle: float = -1.3) -> Node3D:
	var piv := Node3D.new()
	piv.position = hinge
	b.add_child(piv)
	MU.rbox(piv, size, Vector3(0, size.y * 0.5, size.z * 0.5), color)
	b.add_part(piv, "rotation:x", angle)
	return piv


## Porte abattante (four, lave-vaisselle) articulée en bas.
func _flap(b: HidingSpot, hinge: Vector3, w: float, h: float, color: Color, glass: bool = false) -> Node3D:
	var piv := Node3D.new()
	piv.position = hinge
	b.add_child(piv)
	MU.rbox(piv, Vector3(w - 0.01, h, 0.03), Vector3(0, h * 0.5, 0.015), color, 0.01)
	if glass:
		var gl := MU.box(piv, Vector3(w - 0.16, h * 0.45, 0.01), Vector3(0, h * 0.5, 0.032), COL_BLACK)
		gl.material_override = MU.mat(Color(0.1, 0.1, 0.12), 0.1)
	MU.rbox(piv, Vector3(w * 0.6, 0.025, 0.025), Vector3(0, h - 0.06, 0.05), COL_METAL, 0.008)
	b.add_part(piv, "rotation:x", 1.35)
	return piv


## Caisson creux (ouvert devant) avec étagère et quelques objets dedans.
func _carcass(b: Node3D, size: Vector3, color: Color, y0: float = 0.0) -> void:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var t := 0.025
	MU.rbox(b, Vector3(size.x, t, size.z), Vector3(0, y0 + size.y - t * 0.5, 0), color, 0.008)
	MU.box(b, Vector3(size.x - 2 * t, t, size.z - t), Vector3(0, y0 + t * 0.5 + 0.06, -t * 0.5), color)
	MU.box(b, Vector3(size.x, 0.06, size.z - 0.04), Vector3(0, y0 + 0.03, -0.02), color.darkened(0.15))
	for sx in [-1.0, 1.0]:
		MU.rbox(b, Vector3(t, size.y, size.z), Vector3(sx * (hx - t * 0.5), y0 + size.y * 0.5, 0), color, 0.006)
	MU.box(b, Vector3(size.x - 2 * t, size.y - t, t), Vector3(0, y0 + size.y * 0.5, -hz + t * 0.5), COL_INSIDE)
	if size.y > 0.6:
		MU.box(b, Vector3(size.x - 2 * t, 0.02, size.z - 0.06), Vector3(0, y0 + size.y * 0.5, -0.02), color.darkened(0.08))
	for i in int(size.x / 0.3):
		var ih := _rng.randf_range(0.08, minf(0.25, size.y * 0.35))
		MU.rbox(b, Vector3(_rng.randf_range(0.08, 0.16), ih, _rng.randf_range(0.08, 0.15)), Vector3(_rng.randf_range(-hx + 0.12, hx - 0.12), y0 + 0.085 + ih * 0.5, _rng.randf_range(-hz + 0.1, 0.0)), _clutter_col())


## Meuble à portes : caisson + n portes.
func _cabinet(b: HidingSpot, size: Vector3, color: Color, n_doors: int = 2, glass: bool = false, y0: float = 0.0) -> void:
	_carcass(b, size, color, y0)
	var dw := size.x / n_doors
	for i in n_doors:
		var left := -size.x * 0.5 + dw * i
		var hinge_side := -1.0 if (i % 2 == 0) else 1.0
		var hx := left if hinge_side < 0.0 else left + dw
		_door(b, Vector3(hx, y0 + 0.07, size.z * 0.5), dw, size.y - 0.1, color, hinge_side, glass)


## Commode à tiroirs.
func _chest_of_drawers(b: HidingSpot, size: Vector3, color: Color, rows: int, cols: int = 1) -> void:
	MU.rbox(b, Vector3(size.x, size.y - 0.06, size.z - 0.02), Vector3(0, 0.06 + (size.y - 0.06) * 0.5, -0.01), color)
	MU.rbox(b, Vector3(size.x + 0.03, 0.03, size.z + 0.02), Vector3(0, size.y - 0.015, 0), color.darkened(0.06), 0.01)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			MU.cyl(b, 0.025, 0.06, Vector3(sx * (size.x * 0.5 - 0.06), 0.03, sz * (size.z * 0.5 - 0.06)), COL_DARK_WOOD, 0.02, 8)
	var h := (size.y - 0.1) / rows
	var w := size.x / cols
	var amounts: Array[float] = [0.45, 1.0, 0.2, 0.75]
	var k := 0
	for r in rows:
		for c in cols:
			var slide := minf(0.3, size.z * 0.6) * amounts[(k + rows) % amounts.size()]
			_drawer(b, Vector3(-size.x * 0.5 + w * (c + 0.5), 0.07 + h * (r + 0.5), size.z * 0.5), w, h, size.z - 0.06, color.lightened(0.05), slide)
			k += 1


func _vis_sofa(b: HidingSpot, w: float, color: Color, cushions_part: bool = false) -> void:
	for c in [color, color.darkened(0.12), color.darkened(0.05), color.darkened(0.2), color.lightened(0.15)]:
		MU.register_style(c, "fabric")
	MU.rbox(b, Vector3(w, 0.36, 0.92), Vector3(0, 0.26, -0.02), color.darkened(0.12), 0.05)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			MU.cyl(b, 0.025, 0.1, Vector3(sx * (w * 0.5 - 0.08), 0.05, sz * 0.38), COL_DARK_WOOD, 0.018, 8)
	var n := 2 if w > 1.6 else 1
	var inner := w - 0.5
	for i in n:
		var x := -inner * 0.5 + inner / n * (i + 0.5)
		var cush := Node3D.new()
		cush.position = Vector3(x, 0.5, 0.08)
		b.add_child(cush)
		MU.rbox(cush, Vector3(inner / n - 0.03, 0.17, 0.72), Vector3.ZERO, color, 0.07)
		if cushions_part:
			b.add_part(cush, "position:y", 0.85)
			b.add_part(cush, "rotation:x", -0.5)
	MU.rbox(b, Vector3(w - 0.1, 0.52, 0.24), Vector3(0, 0.68, -0.34), color.darkened(0.05), 0.08)
	for s in [-1.0, 1.0]:
		MU.rbox(b, Vector3(0.24, 0.6, 0.92), Vector3(s * (w * 0.5 - 0.12), 0.38, -0.02), color.darkened(0.2), 0.09)
	if w > 1.6:
		for s in [-1.0, 1.0]:
			var cushion := MU.rbox(b, Vector3(0.42, 0.4, 0.14), Vector3(s * (w * 0.5 - 0.5), 0.78, -0.18), color.lightened(0.15), 0.06)
			cushion.rotation = Vector3(-0.25, 0, s * 0.15)


func _vis_shelf(b: Node3D, size: Vector3, color: Color, y0: float = 0.0) -> void:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	MU.box(b, Vector3(size.x, size.y - y0, 0.03), Vector3(0, y0 + (size.y - y0) * 0.5, -hz + 0.015), color.darkened(0.15))
	MU.rbox(b, Vector3(0.035, size.y, size.z), Vector3(-hx + 0.018, size.y * 0.5, 0), color, 0.008)
	MU.rbox(b, Vector3(0.035, size.y, size.z), Vector3(hx - 0.018, size.y * 0.5, 0), color, 0.008)
	var levels := maxi(2, int((size.y - y0) / 0.42))
	var book_cols: Array[Color] = [Color(0.8, 0.2, 0.2), Color(0.2, 0.4, 0.8), Color(0.95, 0.75, 0.2), Color(0.3, 0.65, 0.35), Color(0.9, 0.9, 0.85), Color(0.5, 0.25, 0.55)]
	var deco_cols: Array[Color] = [Color(0.9, 0.5, 0.3), Color(0.4, 0.7, 0.8)]
	for i in levels + 1:
		var y := y0 + 0.02 + (size.y - y0 - 0.04) * i / levels
		MU.rbox(b, Vector3(size.x, 0.035, size.z), Vector3(0, y, 0), color, 0.008)
		if i == levels:
			continue
		var x := -hx + 0.06
		var lh := (size.y - y0) / levels
		while x < hx - 0.1:
			if _rng.randf() < 0.12:
				MU.sphere(b, 0.06, Vector3(x + 0.07, y + 0.08, 0.02), deco_cols[_rng.randi() % 2], 10)
				x += 0.18
				continue
			var bw := _rng.randf_range(0.035, 0.075)
			var bh := _rng.randf_range(0.18, maxf(0.2, lh - 0.08))
			var book := MU.rbox(b, Vector3(bw, bh, size.z * 0.7), Vector3(x + bw * 0.5, y + 0.02 + bh * 0.5, 0.02), book_cols[_rng.randi() % book_cols.size()], 0.006)
			if _rng.randf() < 0.1:
				book.rotation.z = 0.25
			x += bw + 0.008


func _vis_plant(b: Node3D, big: bool = false) -> void:
	var s := 1.3 if big else 1.0
	MU.cyl(b, 0.19 * s, 0.4 * s, Vector3(0, 0.2 * s, 0), Color(0.78, 0.42, 0.25), 0.24 * s, 14)
	MU.cyl(b, 0.25 * s, 0.05, Vector3(0, 0.42 * s, 0), Color(0.7, 0.38, 0.22), 0.25 * s, 14)
	MU.cyl(b, 0.22 * s, 0.03, Vector3(0, 0.43 * s, 0), Color(0.3, 0.2, 0.12), -1.0, 14)
	var leaf_cols: Array[Color] = [Color(0.25, 0.6, 0.28), Color(0.3, 0.68, 0.3), Color(0.2, 0.52, 0.24)]
	for i in 9:
		var ang := TAU * i / 9.0 + _rng.randf() * 0.4
		var leaf := MU.sphere(b, 0.16 * s, Vector3(cos(ang) * 0.15 * s, (0.65 + _rng.randf() * 0.45) * s, sin(ang) * 0.15 * s), leaf_cols[i % 3], 8)
		leaf.scale = Vector3(0.45, 1.0, 1.2)
		leaf.rotation = Vector3(0, -ang, 0.5)


func _chair(pos: Vector3, rot: float, color: Color) -> void:
	var c := _obstacle(pos, Vector3(0.45, 0.95, 0.45), rot)
	MU.rbox(c, Vector3(0.44, 0.05, 0.44), Vector3(0, 0.46, 0), color, 0.02)
	MU.rbox(c, Vector3(0.44, 0.42, 0.04), Vector3(0, 0.72, -0.2), color, 0.015)
	for sx in [-0.18, 0.18]:
		for sz in [-0.18, 0.18]:
			MU.cyl(c, 0.018, 0.45, Vector3(sx, 0.225, sz), color.darkened(0.15), 0.014, 8)


func _rug(rect: Rect2, c1: Color, c2: Color) -> void:
	var cen := rect.get_center()
	MU.box(_par(), Vector3(rect.size.x, 0.012, rect.size.y), Vector3(cen.x, _base_y + 0.006, cen.y), c1)
	MU.box(_par(), Vector3(rect.size.x - 0.3, 0.014, rect.size.y - 0.3), Vector3(cen.x, _base_y + 0.007, cen.y), c2)


func _frame(pos: Vector3, rot_y: float, w: float, h: float, col: Color) -> void:
	var f := Node3D.new()
	f.position = pos
	f.rotation.y = rot_y
	_par().add_child(f)
	MU.rbox(f, Vector3(w, h, 0.035), Vector3.ZERO, COL_DARK_WOOD, 0.008)
	MU.box(f, Vector3(w - 0.08, h - 0.08, 0.04), Vector3.ZERO, col)
	MU.box(f, Vector3(w - 0.08, (h - 0.08) * 0.35, 0.042), Vector3(0, -(h - 0.08) * 0.32, 0), col.darkened(0.25))


func _rot_x(mi: MeshInstance3D, a: float) -> MeshInstance3D:
	mi.rotation.x = a
	return mi


func _rot_z(mi: MeshInstance3D, a: float) -> MeshInstance3D:
	mi.rotation.z = a
	return mi


# ================================================================ SALON

func _build_salon() -> void:
	var couch := _spot("le canapé", Vector3(4.5, 0, 5.8), Vector3(3.0, 0.9, 1.0), 1.4, PI)
	_vis_sofa(couch, 3.0, Color(0.33, 0.47, 0.65))

	var stand := _spot("le meuble télé", Vector3(4.5, 0, 0.36), Vector3(2.4, 0.55, 0.5), 1.2)
	_cabinet(stand, Vector3(2.4, 0.55, 0.5), COL_DARK_WOOD, 2)
	_build_tv(Vector3(4.5, 0.55, 0.32))
	for sx in [2.8, 6.2]:
		var spk := _obstacle(Vector3(sx, 0, 0.3), Vector3(0.3, 1.0, 0.3))
		MU.rbox(spk, Vector3(0.28, 0.95, 0.28), Vector3(0, 0.475, 0), COL_BLACK, 0.03)
		_rot_x(MU.cyl(spk, 0.08, 0.02, Vector3(0, 0.7, 0.14), Color(0.25, 0.25, 0.27), -1.0, 14), PI * 0.5)
		_rot_x(MU.cyl(spk, 0.05, 0.02, Vector3(0, 0.35, 0.14), Color(0.25, 0.25, 0.27), -1.0, 14), PI * 0.5)

	var table := _spot("la table basse", Vector3(4.5, 0, 3.4), Vector3(1.4, 0.45, 0.7), 0.9)
	MU.rbox(table, Vector3(1.4, 0.06, 0.7), Vector3(0, 0.42, 0), COL_WOOD, 0.02)
	MU.rbox(table, Vector3(1.26, 0.04, 0.58), Vector3(0, 0.12, 0), COL_WOOD.darkened(0.06), 0.01)
	for sx in [-0.62, 0.62]:
		for sz in [-0.28, 0.28]:
			MU.cyl(table, 0.025, 0.4, Vector3(sx, 0.2, sz), COL_DARK_WOOD, 0.02, 8)
	MU.rbox(table, Vector3(0.62, 0.13, 0.5), Vector3(0, 0.32, 0.05), COL_WOOD, 0.01)
	_drawer(table, Vector3(0, 0.32, 0.31), 0.6, 0.12, 0.45, COL_WOOD.darkened(0.06), 0.28)
	MU.cyl(table, 0.033, 0.12, Vector3(0.3, 0.51, 0.1), Color(0.85, 0.65, 0.15), -1.0, 12)
	MU.rbox(table, Vector3(0.18, 0.025, 0.06), Vector3(-0.3, 0.46, 0), COL_BLACK, 0.008)
	MU.rbox(table, Vector3(0.25, 0.02, 0.32), Vector3(-0.1, 0.46, -0.12), Color(0.9, 0.85, 0.75), 0.005)

	var chair := _spot("le fauteuil", Vector3(7.3, 0, 2.6), Vector3(1.0, 0.9, 1.0), 1.0, -2.2)
	_vis_sofa(chair, 1.05, Color(0.75, 0.5, 0.3))

	var shelf := _spot("la bibliothèque", Vector3(0.3, 0, 3.0), Vector3(1.6, 2.0, 0.42), 1.4, PI * 0.5)
	_cabinet(shelf, Vector3(1.6, 0.7, 0.42), COL_WOOD, 2)
	_vis_shelf(shelf, Vector3(1.6, 2.0, 0.42), COL_WOOD, 0.7)

	var dresser := _spot("la commode", Vector3(10.65, 0, 1.6), Vector3(1.2, 0.85, 0.5), 1.3, -PI * 0.5)
	_chest_of_drawers(dresser, Vector3(1.2, 0.85, 0.5), COL_WOOD, 3)
	MU.sphere(dresser, 0.08, Vector3(0.3, 0.93, 0), Color(0.3, 0.6, 0.8), 12)

	var plant := _spot("le pot de fleurs", Vector3(10.4, 0, 8.4), Vector3(0.5, 1.4, 0.5), 0.9)
	_vis_plant(plant, true)

	var pouf := _spot("le pouf", Vector3(1.2, 0, 7.6), Vector3(0.8, 0.45, 0.5), 0.9)
	MU.register_style(Color(0.85, 0.65, 0.3), "fabric")
	MU.rbox(pouf, Vector3(0.8, 0.36, 0.5), Vector3(0, 0.18, 0), Color(0.85, 0.65, 0.3), 0.06)
	MU.box(pouf, Vector3(0.7, 0.02, 0.4), Vector3(0, 0.36, 0), COL_INSIDE)
	_lid(pouf, Vector3(0, 0.36, -0.25), Vector3(0.82, 0.09, 0.52), Color(0.85, 0.65, 0.3))

	var buffet := _spot("le buffet du salon", Vector3(3.0, 0, 8.7), Vector3(1.8, 0.8, 0.45), 1.3, PI)
	_cabinet(buffet, Vector3(1.8, 0.8, 0.45), COL_LIGHT_WOOD, 3)
	MU.cyl(buffet, 0.09, 0.25, Vector3(-0.5, 0.92, 0), Color(0.9, 0.9, 0.95), 0.06, 12)
	_frame(Vector3(3.0, 1.6, 8.88), PI, 1.1, 0.75, Color(0.3, 0.55, 0.85))

	var lamp := _obstacle(Vector3(0.45, 0, 0.5), Vector3(0.4, 1.7, 0.4))
	MU.cyl(lamp, 0.18, 0.04, Vector3(0, 0.02, 0), COL_BLACK, -1.0, 16)
	MU.cyl(lamp, 0.015, 1.5, Vector3(0, 0.77, 0), COL_METAL, -1.0, 8)
	var shade := MU.cyl(lamp, 0.24, 0.3, Vector3(0, 1.6, 0), Color(1, 0.93, 0.75), 0.15, 16)
	shade.material_override = MU.mat(Color(1, 0.93, 0.75), 0.8, 1.0)
	var ll := OmniLight3D.new()
	ll.position = Vector3(0, 1.5, 0)
	ll.light_color = Color(1.0, 0.82, 0.55)
	ll.light_energy = 0.5
	ll.omni_range = 4.0
	lamp.add_child(ll)
	floor_lamp = ll

	_rug(Rect2(2.6, 2.4, 3.8, 2.4), Color(0.72, 0.28, 0.24), Color(0.85, 0.62, 0.35))
	MU.box(self, Vector3(1.6, 0.18, 0.03), Vector3(6.0, 2.05, 8.88), Color(0.35, 0.7, 0.95))
	MU.box(self, Vector3(1.6, 0.05, 0.035), Vector3(6.0, 2.05, 8.88), COL_WHITE)
	if not big_map:
		MU.rbox(self, Vector3(0.08, 2.1, 1.0), Vector3(0.12, 1.05, 11.3), COL_DARK_WOOD, 0.01)
		MU.sphere(self, 0.04, Vector3(0.19, 1.0, 11.65), Color(0.85, 0.7, 0.3), 10)


func _build_tv(pos: Vector3) -> void:
	var tv := Node3D.new()
	tv.set_meta("nomerge", true)
	tv.position = pos
	add_child(tv)
	MU.rbox(tv, Vector3(0.5, 0.03, 0.25), Vector3(0, 0.015, 0), COL_BLACK, 0.01)
	MU.rbox(tv, Vector3(0.08, 0.16, 0.04), Vector3(0, 0.1, -0.02), COL_BLACK, 0.01)
	MU.rbox(tv, Vector3(2.0, 1.15, 0.07), Vector3(0, 0.75, -0.02), Color(0.08, 0.08, 0.09), 0.02)
	var screen := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.9, 1.06)
	screen.mesh = q
	screen.position = Vector3(0, 0.75, 0.017)
	screen.material_override = MU.mat(Color(0.18, 0.55, 0.22), 0.9, 1.1)
	tv.add_child(screen)
	var line_mat := MU.mat(Color(1, 1, 1), 0.9, 1.5)
	var l1 := MU.box(tv, Vector3(0.012, 1.0, 0.002), Vector3(0, 0.75, 0.019), Color.WHITE)
	l1.material_override = line_mat
	for sx in [-0.85, 0.85]:
		var lb := MU.box(tv, Vector3(0.16, 0.012, 0.002), Vector3(sx, 0.75, 0.019), Color.WHITE)
		lb.material_override = line_mat
	for i in 10:
		var col := Color(0.9, 0.15, 0.15) if i < 5 else Color(0.2, 0.75, 1.0)
		var p := MU.box(tv, Vector3(0.035, 0.06, 0.004), Vector3(0, 0.75, 0.021), col)
		p.material_override = MU.mat(col, 0.9, 1.6)
		tv_players.append(p)
	tv_ball = MU.box(tv, Vector3(0.025, 0.025, 0.005), Vector3(0, 0.75, 0.023), Color.WHITE)
	tv_ball.material_override = line_mat
	tv_label = Label3D.new()
	tv_label.text = "MI-TEMPS\n1 - 1"
	tv_label.font_size = 72
	tv_label.pixel_size = 0.0035
	tv_label.outline_size = 18
	tv_label.position = Vector3(0, 0.75, 0.03)
	tv_label.visible = false
	tv.add_child(tv_label)
	# lueur de la télé dans le salon (scintille avec l'image)
	tv_glow = OmniLight3D.new()
	tv_glow.position = Vector3(0, 0.85, 0.9)
	tv_glow.light_color = Color(0.45, 0.75, 1.0)
	tv_glow.light_energy = 0.55
	tv_glow.omni_range = 5.0
	tv_glow.omni_attenuation = 1.4
	tv_glow.light_specular = 0.2
	tv.add_child(tv_glow)


func set_tv_halftime(on: bool, text: String = "MI-TEMPS\n1 - 1") -> void:
	tv_halftime = on
	tv_label.visible = on
	tv_label.text = Lang.t(text)
	for p in tv_players:
		p.visible = not on
	tv_ball.visible = not on


func _process(delta: float) -> void:
	_update_light_shadows(delta)
	if tv_glow:
		var fl := 0.5 + 0.12 * sin(_tv_t * 7.3) + 0.08 * sin(_tv_t * 17.1) + 0.05 * sin(_tv_t * 3.1)
		tv_glow.light_energy = fl
		tv_glow.light_color = Color(0.45, 0.75, 1.0).lerp(Color(0.55, 1.0, 0.6), 0.5 + 0.5 * sin(_tv_t * 0.6))
	if tv_halftime or tv_players.is_empty():
		_tv_t += delta
		return
	_tv_t += delta
	var ball := Vector2(sin(_tv_t * 0.9) * 0.7 + sin(_tv_t * 2.3) * 0.1, sin(_tv_t * 1.4) * 0.35)
	tv_ball.position = Vector3(ball.x, 0.75 + ball.y, 0.023)
	for i in tv_players.size():
		var home_x := (-0.6 + (i % 5) * 0.25) if i < 5 else (0.6 - (i % 5) * 0.25)
		var home_y := -0.36 + (i % 5) * 0.18
		var pull := 0.35 if i % 3 == 0 else 0.15
		var x := lerpf(home_x, ball.x, pull) + sin(_tv_t * (1.1 + i * 0.13) + i) * 0.05
		var y := lerpf(home_y, ball.y, pull) + cos(_tv_t * (0.9 + i * 0.11) + i) * 0.04
		tv_players[i].position = Vector3(x, 0.75 + y, 0.021)


# ================================================================ SALLE À MANGER

func _build_salle_a_manger() -> void:
	var table := _obstacle(Vector3(14, 0, 3.4), Vector3(2.0, 0.76, 1.1))
	MU.rbox(table, Vector3(2.0, 0.06, 1.1), Vector3(0, 0.73, 0), COL_DARK_WOOD, 0.02)
	for sx in [-0.88, 0.88]:
		for sz in [-0.45, 0.45]:
			MU.cyl(table, 0.035, 0.7, Vector3(sx, 0.35, sz), COL_DARK_WOOD, 0.028, 8)
	MU.rbox(table, Vector3(0.5, 0.01, 1.12), Vector3(0, 0.765, 0), Color(0.9, 0.85, 0.7), 0.004)
	MU.cyl(table, 0.16, 0.1, Vector3(0, 0.82, 0), COL_WHITE, 0.2, 16)
	var fruit_cols: Array[Color] = [Color(0.9, 0.2, 0.15), Color(0.95, 0.75, 0.1), Color(0.4, 0.75, 0.2), Color(0.9, 0.5, 0.1)]
	for f in 4:
		MU.sphere(table, 0.055, Vector3(-0.07 + (f % 2) * 0.12, 0.9, -0.05 + int(f / 2.0) * 0.1), fruit_cols[f], 10)
	for i in 3:
		_chair(Vector3(13.3 + i * 0.7, 0, 2.5), 0.0, COL_DARK_WOOD)
		_chair(Vector3(13.3 + i * 0.7, 0, 4.3), PI, COL_DARK_WOOD)

	var hutch := _spot("le vaisselier", Vector3(14.8, 0, 0.3), Vector3(1.8, 2.0, 0.5), 1.5)
	_cabinet(hutch, Vector3(1.8, 0.85, 0.5), COL_WOOD, 2)
	_carcass(hutch, Vector3(1.8, 1.1, 0.36), COL_WOOD, 0.88)
	_door(hutch, Vector3(-0.9, 0.95, 0.18), 0.9, 0.95, COL_WOOD, -1.0, true)
	_door(hutch, Vector3(0.9, 0.95, 0.18), 0.9, 0.95, COL_WOOD, 1.0, true)
	for i in 5:
		_rot_x(MU.cyl(hutch, 0.1, 0.015, Vector3(-0.6 + i * 0.3, 1.5, -0.1), COL_WHITE, -1.0, 16), 1.2)

	var sideboard := _spot("le buffet", Vector3(11.33, 0, 7.6), Vector3(1.4, 0.85, 0.45), 1.3, PI * 0.5)
	_chest_of_drawers(sideboard, Vector3(1.4, 0.85, 0.45), COL_DARK_WOOD, 2, 2)

	var clock := _spot("l'horloge comtoise", Vector3(16.6, 0, 0.3), Vector3(0.5, 2.1, 0.35), 1.0)
	_carcass(clock, Vector3(0.5, 1.5, 0.35), COL_DARK_WOOD)
	_door(clock, Vector3(-0.25, 0.07, 0.175), 0.5, 1.4, COL_DARK_WOOD, -1.0, true)
	MU.rbox(clock, Vector3(0.56, 0.6, 0.38), Vector3(0, 1.8, 0), COL_DARK_WOOD, 0.04)
	_rot_x(MU.cyl(clock, 0.17, 0.02, Vector3(0, 1.8, 0.19), COL_WHITE, -1.0, 20), PI * 0.5)
	_rot_x(MU.cyl(clock, 0.06, 0.01, Vector3(0, 0.6, 0.05), Color(0.85, 0.7, 0.3), -1.0, 14), PI * 0.5)

	var plant := _spot("la plante de la salle à manger", Vector3(16.5, 0, 8.5), Vector3(0.5, 1.2, 0.5), 0.9)
	_vis_plant(plant)
	_rug(Rect2(12.4, 2.0, 3.2, 2.8), Color(0.3, 0.35, 0.55), Color(0.85, 0.8, 0.7))
	_frame(Vector3(11.12, 1.7, 2.0), PI * 0.5, 0.9, 0.7, Color(0.85, 0.55, 0.35))


# ================================================================ CUISINE

func _build_cuisine() -> void:
	var cab_col := Color(0.32, 0.55, 0.5)
	var counter_top := Color(0.86, 0.84, 0.8)
	var depth := 0.6
	var zc := 0.32
	var drw := _spot("les tiroirs de la cuisine", Vector3(17.8, 0, zc), Vector3(1.0, 0.88, depth), 1.1)
	_chest_of_drawers(drw, Vector3(1.0, 0.88, depth), cab_col, 3)

	var dw := _spot("le lave-vaisselle", Vector3(18.6, 0, zc), Vector3(0.6, 0.88, depth), 1.0)
	MU.rbox(dw, Vector3(0.6, 0.86, depth - 0.02), Vector3(0, 0.43, -0.01), Color(0.25, 0.27, 0.3), 0.01)
	for i in 2:
		MU.box(dw, Vector3(0.5, 0.08, 0.5), Vector3(0, 0.25 + i * 0.3, 0.0), COL_METAL)
	for i in 6:
		_rot_x(MU.cyl(dw, 0.09, 0.01, Vector3(-0.2 + i * 0.08, 0.42, 0.05), COL_WHITE, -1.0, 14), PI * 0.5)
	_flap(dw, Vector3(0, 0.08, depth * 0.5), 0.6, 0.78, COL_METAL)

	var c1 := _spot("le placard de gauche", Vector3(19.55, 0, zc), Vector3(1.3, 0.88, depth), 1.2)
	_cabinet(c1, Vector3(1.3, 0.88, depth), cab_col, 2)

	var sink := _spot("le placard sous l'évier", Vector3(21.0, 0, zc), Vector3(1.6, 0.88, depth), 1.3)
	_cabinet(sink, Vector3(1.6, 0.7, depth), cab_col, 2)
	MU.rbox(sink, Vector3(1.6, 0.17, 0.03), Vector3(0, 0.795, depth * 0.5 - 0.015), cab_col, 0.008)
	var bottle_cols: Array[Color] = [Color(0.2, 0.5, 0.9), Color(0.9, 0.85, 0.2), Color(0.85, 0.25, 0.3)]
	for i in 3:
		MU.cyl(sink, 0.06, 0.22, Vector3(-0.4 + i * 0.25, 0.19, -0.05), bottle_cols[i], 0.05, 10)

	var oven := _spot("le four", Vector3(22.1, 0, zc), Vector3(0.6, 0.88, depth), 1.0)
	MU.rbox(oven, Vector3(0.6, 0.86, depth - 0.02), Vector3(0, 0.43, -0.01), Color(0.2, 0.2, 0.22), 0.01)
	MU.box(oven, Vector3(0.5, 0.02, 0.5), Vector3(0, 0.35, 0.0), COL_METAL)
	var glow := MU.box(oven, Vector3(0.5, 0.5, 0.02), Vector3(0, 0.4, -0.26), Color(1.0, 0.5, 0.2))
	glow.material_override = MU.mat(Color(1.0, 0.5, 0.2), 0.8, 0.6)
	MU.rbox(oven, Vector3(0.58, 0.1, 0.03), Vector3(0, 0.82, depth * 0.5), Color(0.15, 0.15, 0.16), 0.008)
	for k in 3:
		_rot_x(MU.cyl(oven, 0.02, 0.02, Vector3(-0.15 + k * 0.15, 0.82, depth * 0.5 + 0.02), COL_METAL, -1.0, 10), PI * 0.5)
	_flap(oven, Vector3(0, 0.08, depth * 0.5), 0.58, 0.66, Color(0.2, 0.2, 0.22), true)

	var c2 := _spot("le placard de droite", Vector3(23.15, 0, zc), Vector3(1.5, 0.88, depth), 1.2)
	_cabinet(c2, Vector3(1.5, 0.88, depth), cab_col, 2)

	# Plan de travail, évier, plaques, micro-ondes, crédence (décor fixe)
	# Plan de travail découpé autour de l'évier
	MU.rbox(self, Vector3(3.355, 0.05, 0.66), Vector3(18.9725, 0.905, 0.34), counter_top, 0.015)
	MU.rbox(self, Vector3(2.595, 0.05, 0.66), Vector3(22.6475, 0.905, 0.34), counter_top, 0.015)
	MU.box(self, Vector3(0.7, 0.05, 0.09), Vector3(21.0, 0.905, 0.055), counter_top)
	MU.box(self, Vector3(0.7, 0.05, 0.13), Vector3(21.0, 0.905, 0.605), counter_top)
	# Bac d'évier creux en inox
	var basin := MU.vessel(self, Vector3(21.0, 0.71, 0.32), Color(0.72, 0.74, 0.77), 0.72, 0.46, 0.22, 0.02, 0.2, 0.05, 1.0, 0.93)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.72, 0.74, 0.77)
	steel.metallic = 0.85
	steel.roughness = 0.3
	basin.material_override = steel
	MU.cyl(self, 0.03, 0.006, Vector3(21.0, 0.735, 0.32), COL_BLACK, -1.0, 14)
	MU.cyl(self, 0.015, 0.3, Vector3(21.0, 1.07, 0.1), COL_METAL, -1.0, 8)
	_rot_x(MU.cyl(self, 0.013, 0.18, Vector3(21.0, 1.21, 0.18), COL_METAL, -1.0, 8), PI * 0.5)
	for hx in [21.95, 22.25]:
		for hz in [0.2, 0.45]:
			MU.cyl(self, 0.09, 0.012, Vector3(hx, 0.935, hz), COL_BLACK, -1.0, 16)
	MU.rbox(self, Vector3(0.5, 0.3, 0.36), Vector3(18.0, 1.08, 0.2), COL_WHITE, 0.03)
	MU.box(self, Vector3(0.3, 0.2, 0.01), Vector3(17.95, 1.08, 0.385), COL_BLACK)
	MU.rbox(self, Vector3(0.2, 0.25, 0.15), Vector3(19.5, 1.05, 0.15), Color(0.85, 0.2, 0.2), 0.03)
	MU.box(self, Vector3(2.9, 0.6, 0.02), Vector3(18.75, 1.25, 0.11), Color(0.85, 0.92, 0.95))
	MU.box(self, Vector3(2.1, 0.6, 0.02), Vector3(22.85, 1.25, 0.11), Color(0.85, 0.92, 0.95))

	var up1 := _spot("les placards du haut", Vector3(18.45, 1.5, 0.2), Vector3(2.3, 0.7, 0.36), 1.2)
	_cabinet(up1, Vector3(2.3, 0.7, 0.36), cab_col, 3)
	var up2 := _spot("le placard à épices", Vector3(23.15, 1.5, 0.2), Vector3(1.5, 0.7, 0.36), 1.0)
	_cabinet(up2, Vector3(1.5, 0.7, 0.36), cab_col, 2)

	var fridge := _spot("le frigo", Vector3(24.35, 0, 0.45), Vector3(0.8, 1.95, 0.8), 1.0)
	MU.rbox(fridge, Vector3(0.8, 1.95, 0.76), Vector3(0, 0.975, -0.02), COL_WHITE, 0.04)
	MU.box(fridge, Vector3(0.7, 1.8, 0.02), Vector3(0, 0.98, 0.35), Color(0.85, 0.92, 0.95))
	for i in 3:
		MU.box(fridge, Vector3(0.7, 0.015, 0.6), Vector3(0, 0.6 + i * 0.4, 0.05), Color(0.8, 0.9, 0.95))
	MU.cyl(fridge, 0.05, 0.25, Vector3(-0.2, 0.75, 0.1), Color(0.95, 0.95, 0.95), -1.0, 10)
	MU.rbox(fridge, Vector3(0.25, 0.15, 0.2), Vector3(0.15, 1.1, 0.1), Color(0.95, 0.75, 0.3), 0.02)
	var fd := _door(fridge, Vector3(0.4, 0.04, 0.37), 0.8, 1.88, COL_WHITE, 1.0)
	MU.rbox(fd, Vector3(0.12, 0.12, 0.01), Vector3(-0.25, 1.5, 0.03), Color(0.95, 0.3, 0.3), 0.005)
	MU.rbox(fd, Vector3(0.1, 0.14, 0.01), Vector3(-0.5, 1.2, 0.03), Color(0.3, 0.6, 0.95), 0.005)

	var island := _spot("l'îlot", Vector3(21, 0, 3.2), Vector3(2.0, 0.92, 0.9), 1.3, 0.0)
	_cabinet(island, Vector3(2.0, 0.88, 0.9), cab_col, 3)
	MU.rbox(island, Vector3(2.1, 0.05, 1.0), Vector3(0, 0.905, 0), counter_top, 0.015)
	for sx in [-0.6, 0.6]:
		var stool := _obstacle(Vector3(21 + sx, 0, 2.2), Vector3(0.4, 0.75, 0.4))
		MU.cyl(stool, 0.2, 0.06, Vector3(0, 0.72, 0), Color(0.85, 0.3, 0.25), -1.0, 16)
		MU.cyl(stool, 0.025, 0.7, Vector3(0, 0.35, 0), COL_METAL, -1.0, 8)
		MU.cyl(stool, 0.18, 0.025, Vector3(0, 0.0125, 0), COL_METAL, -1.0, 16)

	var bin := _spot("la poubelle", Vector3(24.55, 0, 8.45), Vector3(0.42, 0.7, 0.42), 0.9)
	MU.cyl(bin, 0.2, 0.62, Vector3(0, 0.31, 0), COL_METAL, 0.2, 16)
	MU.cyl(bin, 0.17, 0.02, Vector3(0, 0.62, 0), COL_INSIDE, -1.0, 16)
	var lp := Node3D.new()
	lp.position = Vector3(0, 0.62, -0.2)
	bin.add_child(lp)
	MU.cyl(lp, 0.205, 0.05, Vector3(0, 0.025, 0.2), Color(0.5, 0.52, 0.55), 0.19, 16)
	bin.add_part(lp, "rotation:x", -1.4)

	_rot_z(MU.cyl(self, 0.22, 0.04, Vector3(24.88, 1.95, 4.0), COL_WHITE, -1.0, 20), PI * 0.5)
	_rot_z(MU.cyl(self, 0.24, 0.03, Vector3(24.9, 1.95, 4.0), Color(0.8, 0.2, 0.2), -1.0, 20), PI * 0.5)


# ================================================================ GARAGE

func _build_garage() -> void:
	var car := _spot("le coffre de la voiture", Vector3(29.8, 0, 3.2), Vector3(1.9, 1.45, 4.3), 1.6)
	var body := Color(0.85, 0.25, 0.2)
	MU.rbox(car, Vector3(1.85, 0.62, 4.25), Vector3(0, 0.6, 0), body, 0.16)
	MU.rbox(car, Vector3(1.62, 0.56, 2.1), Vector3(0, 1.15, -0.25), body, 0.14)
	var glass := Color(0.2, 0.28, 0.35)
	var win := MU.rbox(car, Vector3(1.64, 0.4, 2.0), Vector3(0, 1.17, -0.25), glass, 0.1)
	win.material_override = MU.mat(glass, 0.1)
	for sx in [-1.0, 1.0]:
		for sz in [-1.35, 1.3]:
			_rot_z(MU.cyl(car, 0.32, 0.24, Vector3(sx * 0.82, 0.32, sz), COL_BLACK, -1.0, 16), PI * 0.5)
			_rot_z(MU.cyl(car, 0.16, 0.25, Vector3(sx * 0.82, 0.32, sz), COL_METAL, -1.0, 12), PI * 0.5)
	for sx in [-0.65, 0.65]:
		var hl := MU.rbox(car, Vector3(0.35, 0.12, 0.04), Vector3(sx, 0.72, -2.12), Color(1, 1, 0.9), 0.03)
		hl.material_override = MU.mat(Color(1, 1, 0.9), 0.3, 1.0)
		var tl := MU.rbox(car, Vector3(0.3, 0.1, 0.04), Vector3(sx, 0.75, 2.12), Color(0.9, 0.1, 0.1), 0.03)
		tl.material_override = MU.mat(Color(0.9, 0.1, 0.1), 0.3, 0.8)
	MU.rbox(car, Vector3(1.88, 0.14, 0.12), Vector3(0, 0.38, -2.12), Color(0.2, 0.2, 0.22), 0.05)
	MU.rbox(car, Vector3(1.88, 0.14, 0.12), Vector3(0, 0.38, 2.12), Color(0.2, 0.2, 0.22), 0.05)
	MU.rbox(car, Vector3(0.4, 0.1, 0.02), Vector3(0, 0.5, 2.135), COL_WHITE, 0.01)
	MU.box(car, Vector3(1.5, 0.3, 0.9), Vector3(0, 0.78, 1.55), COL_INSIDE)
	MU.rbox(car, Vector3(0.5, 0.25, 0.35), Vector3(-0.3, 0.95, 1.5), Color(0.3, 0.5, 0.3), 0.03)
	var trunk := _lid(car, Vector3(0, 0.91, 0.85), Vector3(1.75, 0.08, 1.25), body, -1.2)
	# On peut se planquer dans le coffre (on voit dehors par l'entrebâillement)
	car.set_hideable("coffre", Vector3(0, 1.12, 1.95), Vector3(0, 0, 2.85))
	hide_spots.append(car)
	MU.rbox(trunk, Vector3(1.4, 0.3, 0.05), Vector3(0, -0.12, 1.26), body, 0.04)

	var bench := _spot("l'établi", Vector3(26.6, 0, 0.4), Vector3(2.4, 0.92, 0.7), 1.3)
	MU.rbox(bench, Vector3(2.4, 0.08, 0.7), Vector3(0, 0.88, 0), COL_LIGHT_WOOD, 0.015)
	MU.rbox(bench, Vector3(2.3, 0.04, 0.6), Vector3(0, 0.2, 0), COL_LIGHT_WOOD, 0.01)
	for sx in [-1.12, 1.12]:
		for sz in [-0.3, 0.3]:
			MU.rbox(bench, Vector3(0.07, 0.84, 0.07), Vector3(sx, 0.42, sz), COL_WOOD, 0.01)
	MU.rbox(bench, Vector3(0.8, 0.3, 0.6), Vector3(0.6, 0.69, -0.02), COL_WOOD, 0.01)
	_drawer(bench, Vector3(0.6, 0.69, 0.3), 0.8, 0.28, 0.55, COL_WOOD.darkened(0.06), 0.3)
	MU.rbox(bench, Vector3(0.22, 0.14, 0.15), Vector3(-0.85, 0.99, 0.2), Color(0.25, 0.4, 0.7), 0.02)
	MU.rbox(bench, Vector3(0.4, 0.1, 0.2), Vector3(-0.3, 0.97, 0), Color(0.85, 0.2, 0.2), 0.02)
	MU.box(self, Vector3(2.2, 1.0, 0.03), Vector3(26.6, 1.7, 0.12), Color(0.75, 0.6, 0.4))
	var tool_cols: Array[Color] = [COL_METAL, Color(0.85, 0.2, 0.2), COL_BLACK, Color(0.95, 0.75, 0.2)]
	for i in 7:
		MU.rbox(self, Vector3(0.05, 0.3 + (i % 3) * 0.08, 0.04), Vector3(25.7 + i * 0.3, 1.7, 0.15), tool_cols[i % 4], 0.01)

	var locker := _spot("l'armoire métallique", Vector3(25.32, 0, 2.5), Vector3(1.0, 1.9, 0.5), 1.3, PI * 0.5)
	_cabinet(locker, Vector3(1.0, 1.9, 0.5), Color(0.4, 0.5, 0.6), 2)
	locker.set_hideable("armoire", Vector3(0, 1.45, 0.29), Vector3(0, 0, 0.85))
	hide_spots.append(locker)

	var freezer := _spot("le congélateur", Vector3(31.5, 0, 7.6), Vector3(1.2, 0.9, 0.75), 1.2, -PI * 0.5)
	MU.rbox(freezer, Vector3(1.2, 0.82, 0.75), Vector3(0, 0.41, 0), Color(0.92, 0.94, 0.96), 0.04)
	MU.box(freezer, Vector3(1.1, 0.02, 0.65), Vector3(0, 0.82, 0), Color(0.75, 0.85, 0.92))
	var food_cols: Array[Color] = [Color(0.6, 0.8, 0.95), Color(0.95, 0.95, 0.95), Color(0.9, 0.5, 0.4), Color(0.6, 0.8, 0.95)]
	for i in 4:
		MU.rbox(freezer, Vector3(0.25, 0.12, 0.2), Vector3(-0.4 + i * 0.27, 0.76, 0.05), food_cols[i], 0.02)
	_lid(freezer, Vector3(0, 0.82, -0.375), Vector3(1.22, 0.08, 0.77), Color(0.92, 0.94, 0.96))

	var tools := _spot("la caisse à outils", Vector3(25.7, 0, 8.4), Vector3(0.8, 0.45, 0.42), 1.0)
	MU.rbox(tools, Vector3(0.8, 0.36, 0.42), Vector3(0, 0.18, 0), Color(0.85, 0.15, 0.12), 0.03)
	MU.box(tools, Vector3(0.72, 0.02, 0.34), Vector3(0, 0.355, 0), COL_INSIDE)
	var tl2 := _lid(tools, Vector3(0, 0.36, -0.21), Vector3(0.82, 0.07, 0.44), Color(0.6, 0.1, 0.08), -1.6)
	MU.rbox(tl2, Vector3(0.3, 0.05, 0.05), Vector3(0, 0.1, 0.22), COL_BLACK, 0.015)

	var rack := _obstacle(Vector3(31.65, 0, 4.0), Vector3(0.5, 1.8, 1.4), -PI * 0.5)
	for y in [0.4, 1.0, 1.6]:
		MU.rbox(rack, Vector3(1.4, 0.04, 0.5), Vector3(0, y, 0), COL_METAL, 0.01)
	for sx in [-0.68, 0.68]:
		MU.rbox(rack, Vector3(0.04, 1.8, 0.04), Vector3(sx, 0.9, 0.23), COL_METAL, 0.01)
		MU.rbox(rack, Vector3(0.04, 1.8, 0.04), Vector3(sx, 0.9, -0.23), COL_METAL, 0.01)
	var can_cols: Array[Color] = [Color(0.2, 0.5, 0.25), Color(0.9, 0.6, 0.1), Color(0.2, 0.3, 0.8)]
	for i in 3:
		MU.rbox(rack, Vector3(0.25, 0.35, 0.2), Vector3(-0.4 + i * 0.4, 0.6, 0), can_cols[i], 0.03)
	_rot_x(MU.cyl(rack, 0.3, 0.2, Vector3(0, 1.32, 0), COL_BLACK, -1.0, 16), PI * 0.5)
	for wz in [5.6, 6.5]:
		_rot_z(MU.cyl(self, 0.32, 0.04, Vector3(31.8, 0.34, wz), COL_BLACK, -1.0, 18), PI * 0.5)
	MU.rbox(self, Vector3(0.04, 0.05, 0.9), Vector3(31.8, 0.6, 6.05), Color(0.2, 0.6, 0.9), 0.02)


# ================================================================ COULOIR

func _build_couloir() -> void:
	var shoes := _spot("le meuble à chaussures", Vector3(6.6, 0, 11.68), Vector3(1.2, 0.9, 0.35), 1.0, PI)
	_cabinet(shoes, Vector3(1.2, 0.9, 0.35), COL_WHITE, 2)
	MU.rbox(shoes, Vector3(0.3, 0.15, 0.2), Vector3(0.3, 0.98, 0), Color(0.3, 0.3, 0.32), 0.03)
	var console := _spot("la console de l'entrée", Vector3(19.5, 0, 9.3), Vector3(1.2, 0.82, 0.38), 0.9)
	MU.rbox(console, Vector3(1.2, 0.04, 0.38), Vector3(0, 0.8, 0), COL_WOOD, 0.012)
	for sx in [-0.55, 0.55]:
		for sz in [-0.15, 0.15]:
			MU.cyl(console, 0.02, 0.78, Vector3(sx, 0.39, sz), COL_DARK_WOOD, 0.015, 8)
	MU.rbox(console, Vector3(0.7, 0.14, 0.34), Vector3(0, 0.71, -0.01), COL_WOOD, 0.01)
	_drawer(console, Vector3(0, 0.71, 0.19), 0.7, 0.14, 0.32, COL_WOOD.darkened(0.06), 0.26)
	MU.rbox(console, Vector3(0.25, 0.04, 0.2), Vector3(0.35, 0.84, 0), Color(0.9, 0.85, 0.6), 0.01)
	var closet := _spot("le placard du couloir", Vector3(14.6, 0, 11.6), Vector3(1.4, 2.1, 0.6), 1.4, PI)
	_cabinet(closet, Vector3(1.4, 2.1, 0.6), Color(0.9, 0.88, 0.82), 2)
	var coat_cols: Array[Color] = [Color(0.25, 0.3, 0.45), Color(0.6, 0.35, 0.2), Color(0.2, 0.2, 0.22)]
	for i in 3:
		MU.rbox(closet, Vector3(0.08, 0.9, 0.45), Vector3(-0.35 + i * 0.35, 1.35, -0.05), coat_cols[i], 0.03)
	closet.set_hideable("armoire", Vector3(0, 1.45, 0.34), Vector3(0, 0, 0.9))
	hide_spots.append(closet)
	var plant := _spot("la plante du couloir", Vector3(25.6, 0, 11.55), Vector3(0.5, 1.4, 0.5), 0.9)
	_vis_plant(plant, true)
	var rack := _obstacle(Vector3(1.0, 0, 11.6) if not big_map else Vector3(3.2, 0, 11.6), Vector3(0.4, 1.8, 0.4))
	MU.cyl(rack, 0.2, 0.04, Vector3(0, 0.02, 0), COL_DARK_WOOD, -1.0, 12)
	MU.cyl(rack, 0.025, 1.8, Vector3(0, 0.9, 0), COL_DARK_WOOD, -1.0, 8)
	MU.rbox(rack, Vector3(0.35, 0.7, 0.2), Vector3(0.05, 1.3, 0.12), Color(0.2, 0.3, 0.5), 0.06)
	MU.sphere(rack, 0.12, Vector3(-0.05, 1.75, -0.05), Color(0.85, 0.3, 0.2), 10)
	_rug(Rect2(3.0, 9.9, 22.0, 1.2), Color(0.55, 0.2, 0.2), Color(0.8, 0.55, 0.35))
	var frame_cols: Array[Color] = [Color(0.85, 0.55, 0.35), Color(0.4, 0.6, 0.85), Color(0.5, 0.75, 0.45), Color(0.9, 0.8, 0.4), Color(0.7, 0.4, 0.6)]
	for i in 5:
		if i == 2 or i == 4:
			continue
		_frame(Vector3(3.0 + i * 6.0, 1.7, 11.88), PI, 0.6, 0.45, frame_cols[i])


# ================================================================ CHAMBRE

func _build_chambre() -> void:
	var bed := _spot("le lit", Vector3(4.5, 0, 20.8), Vector3(1.8, 0.6, 2.2), 1.5, PI)
	# Cadre surélevé : on peut se glisser dessous
	for sx in [-0.87, 0.87]:
		MU.rbox(bed, Vector3(0.06, 0.18, 2.2), Vector3(sx, 0.33, 0), COL_WOOD, 0.02)
	MU.rbox(bed, Vector3(1.8, 0.18, 0.06), Vector3(0, 0.33, 1.07), COL_WOOD, 0.02)
	MU.rbox(bed, Vector3(1.7, 0.03, 2.1), Vector3(0, 0.4, 0), COL_DARK_WOOD, 0.01)
	for sx in [-0.85, 0.85]:
		for sz in [-1.05, 1.05]:
			MU.cyl(bed, 0.04, 0.25, Vector3(sx, 0.125, sz), COL_DARK_WOOD, 0.035, 10)
	MU.rbox(bed, Vector3(0.3, 0.1, 0.4), Vector3(-0.4, 0.05, -0.3), Color(0.55, 0.4, 0.3), 0.03)
	MU.rbox(bed, Vector3(1.86, 1.05, 0.08), Vector3(0, 0.52, -1.12), COL_DARK_WOOD, 0.03)
	bed.set_hideable("lit", Vector3(0.0, 0.15, 0.85), Vector3(0.0, 0, 1.75))
	hide_spots.append(bed)
	var mattress := Node3D.new()
	mattress.position = Vector3(0, 0.42, -1.05)
	bed.add_child(mattress)
	MU.rbox(mattress, Vector3(1.7, 0.2, 2.1), Vector3(0, 0.1, 1.05), COL_WHITE, 0.07)
	MU.register_style(Color(0.85, 0.45, 0.35), "fabric")
	MU.rbox(mattress, Vector3(1.76, 0.1, 1.45), Vector3(0, 0.2, 1.4), Color(0.85, 0.45, 0.35), 0.05)
	MU.rbox(mattress, Vector3(0.62, 0.14, 0.38), Vector3(-0.4, 0.27, 0.3), COL_WHITE, 0.06)
	MU.rbox(mattress, Vector3(0.62, 0.14, 0.38), Vector3(0.4, 0.27, 0.3), COL_WHITE, 0.06)

	for sx in [3.15, 5.85]:
		var night := _spot("la table de chevet", Vector3(sx, 0, 21.6), Vector3(0.48, 0.52, 0.42), 0.8, PI)
		_chest_of_drawers(night, Vector3(0.48, 0.52, 0.42), COL_WOOD, 2)
		MU.cyl(night, 0.07, 0.04, Vector3(0, 0.54, 0), COL_DARK_WOOD, -1.0, 12)
		MU.cyl(night, 0.012, 0.22, Vector3(0, 0.66, 0), COL_DARK_WOOD, -1.0, 6)
		var shade := MU.cyl(night, 0.13, 0.16, Vector3(0, 0.82, 0), Color(1, 0.92, 0.7), 0.08, 14)
		shade.material_override = MU.mat(Color(1, 0.92, 0.7), 0.8, 0.8)

	var wardrobe := _spot("l'armoire", Vector3(0.35, 0, 15.0), Vector3(1.8, 2.1, 0.6), 1.5, PI * 0.5)
	_cabinet(wardrobe, Vector3(1.8, 2.1, 0.6), Color(0.82, 0.74, 0.62), 2)
	wardrobe.set_hideable("armoire", Vector3(0, 1.45, 0.34), Vector3(0, 0, 0.95))
	hide_spots.append(wardrobe)
	var cloth_cols: Array[Color] = [Color(0.3, 0.4, 0.7), Color(0.9, 0.9, 0.9), Color(0.7, 0.3, 0.3), Color(0.3, 0.6, 0.4), Color(0.2, 0.2, 0.25)]
	for i in 5:
		MU.rbox(wardrobe, Vector3(0.06, 0.8, 0.4), Vector3(-0.6 + i * 0.25, 1.4, -0.05), cloth_cols[i], 0.02)

	var dresser := _spot("la commode de la chambre", Vector3(8.62, 0, 20.5), Vector3(1.2, 0.9, 0.5), 1.2, -PI * 0.5)
	_chest_of_drawers(dresser, Vector3(1.2, 0.9, 0.5), Color(0.9, 0.88, 0.84), 3, 2)

	var chest := _spot("le coffre à couvertures", Vector3(0.3, 0, 19.3), Vector3(1.2, 0.5, 0.45), 1.0, PI * 0.5)
	MU.rbox(chest, Vector3(1.2, 0.42, 0.45), Vector3(0, 0.21, 0), COL_DARK_WOOD, 0.03)
	MU.box(chest, Vector3(1.1, 0.02, 0.35), Vector3(0, 0.415, 0), COL_INSIDE)
	_lid(chest, Vector3(0, 0.42, -0.225), Vector3(1.22, 0.08, 0.47), COL_DARK_WOOD)

	_rug(Rect2(2.8, 16.6, 3.4, 2.2), Color(0.85, 0.8, 0.7), Color(0.75, 0.6, 0.5))
	var pic_cols: Array[Color] = [Color(0.9, 0.6, 0.5), Color(0.5, 0.7, 0.9), Color(0.6, 0.85, 0.55)]
	for i in 3:
		_frame(Vector3(8.88, 1.75, 13.4 + i * 0.6), -PI * 0.5, 0.35, 0.45, pic_cols[i])


# ================================================================ SALLE DE BAIN

func _build_sdb() -> void:
	var tub := _spot("la baignoire", Vector3(11.5, 0, 21.48), Vector3(1.8, 0.6, 0.85), 1.1, PI)
	# Coque creuse : bord épais, parois intérieures inclinées, fond arrondi
	MU.vessel(tub, Vector3.ZERO, Color(0.97, 0.97, 0.98), 1.8, 0.85, 0.58, 0.08, 0.5, 0.24, 1.0, 0.78)
	# Eau à mi-hauteur
	var water := MU.rbox(tub, Vector3(1.46, 0.01, 0.6), Vector3(0, 0.3, 0), Color(0.5, 0.8, 0.95), 0.2)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.45, 0.78, 0.95, 0.55)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.03
	wm.metallic_specular = 1.0
	water.material_override = wm
	# Bonde au fond
	MU.cyl(tub, 0.035, 0.006, Vector3(0.62, 0.085, 0), COL_METAL, -1.0, 14)
	# Robinetterie au bout de la baignoire
	MU.cyl(tub, 0.025, 0.18, Vector3(0.82, 0.66, -0.3), COL_METAL, -1.0, 10)
	var spout := MU.cyl(tub, 0.018, 0.16, Vector3(0.76, 0.74, -0.3), COL_METAL, -1.0, 10)
	spout.rotation.z = PI * 0.5
	for sz in [-0.18, -0.42]:
		MU.cyl(tub, 0.03, 0.04, Vector3(0.82, 0.62, sz + 0.12), Color(0.9, 0.9, 0.92), -1.0, 12)
	# Canard qui flotte
	MU.sphere(tub, 0.07, Vector3(-0.3, 0.34, 0.05), Color(1.0, 0.85, 0.1), 12)
	MU.sphere(tub, 0.045, Vector3(-0.25, 0.42, 0.05), Color(1.0, 0.85, 0.1), 10)
	var beak := MU.sphere(tub, 0.02, Vector3(-0.21, 0.41, 0.05), Color(1.0, 0.5, 0.1), 8)
	beak.scale = Vector3(1.6, 0.6, 1.0)
	_rot_z(MU.cyl(tub, 0.012, 1.8, Vector3(0, 2.0, 0.42), COL_METAL, -1.0, 8), PI * 0.5)
	var curtain := Node3D.new()
	curtain.position = Vector3(0, 0, 0.42)
	tub.add_child(curtain)
	var cc := Color(0.6, 0.85, 0.9)
	MU.register_style(cc, "fabric")
	MU.rbox(curtain, Vector3(1.7, 1.35, 0.03), Vector3(0, 1.32, 0), cc, 0.012)
	tub.add_part(curtain, "position:x", -0.65)
	tub.add_part(curtain, "scale:x", 0.25)
	MU.cyl(self, 0.015, 0.8, Vector3(12.25, 1.6, 21.88), COL_METAL, -1.0, 8)
	var shower := MU.cyl(self, 0.07, 0.03, Vector3(12.25, 2.0, 21.8), COL_METAL, -1.0, 14)
	shower.rotation.x = 0.4

	var sink := _spot("le meuble vasque", Vector3(13.68, 0, 14.2), Vector3(1.0, 0.85, 0.55), 1.0, -PI * 0.5)
	_cabinet(sink, Vector3(1.0, 0.82, 0.55), COL_WHITE, 2)
	MU.rbox(sink, Vector3(1.04, 0.05, 0.58), Vector3(0, 0.845, 0), Color(0.55, 0.42, 0.3), 0.015)
	MU.vessel(sink, Vector3(0, 0.87, 0.04), Color(0.97, 0.97, 0.98), 0.46, 0.38, 0.15, 0.015, 0.13, 0.19, 0.75, 0.55)
	MU.cyl(sink, 0.02, 0.006, Vector3(0, 0.885, 0.04), COL_METAL, -1.0, 12)
	MU.cyl(sink, 0.015, 0.32, Vector3(0, 1.03, -0.2), COL_METAL, -1.0, 10)
	_rot_x(MU.cyl(sink, 0.012, 0.14, Vector3(0, 1.18, -0.14), COL_METAL, -1.0, 10), PI * 0.5)
	MU.rbox(sink, Vector3(0.06, 0.12, 0.06), Vector3(0.35, 0.93, -0.15), Color(0.95, 0.6, 0.7), 0.02)
	var pharma := _spot("l'armoire à pharmacie", Vector3(13.82, 1.3, 14.2), Vector3(0.7, 0.7, 0.2), 0.9, -PI * 0.5)
	_carcass(pharma, Vector3(0.7, 0.7, 0.2), COL_WHITE)
	var md := _door(pharma, Vector3(-0.35, 0.03, 0.1), 0.7, 0.64, COL_WHITE, -1.0)
	var mirror := MU.box(md, Vector3(0.6, 0.55, 0.01), Vector3(0.35, 0.32, 0.03), Color(0.85, 0.92, 0.98))
	mirror.material_override = MU.mat(Color(0.8, 0.88, 0.95), 0.02)

	var basket := _spot("le panier à linge", Vector3(13.6, 0, 19.6), Vector3(0.48, 0.62, 0.48), 0.9)
	MU.cyl(basket, 0.21, 0.56, Vector3(0, 0.28, 0), Color(0.75, 0.6, 0.4), 0.24, 14)
	for i in 4:
		MU.cyl(basket, 0.225 + i * 0.006, 0.02, Vector3(0, 0.1 + i * 0.13, 0), Color(0.65, 0.5, 0.32), -1.0, 14)
	MU.sphere(basket, 0.17, Vector3(0, 0.55, 0), Color(0.45, 0.6, 0.85), 8)
	_lid(basket, Vector3(0, 0.56, -0.24), Vector3(0.5, 0.05, 0.5), Color(0.7, 0.55, 0.36), -1.5)

	var wc := _spot("le réservoir des WC", Vector3(9.42, 0, 20.9), Vector3(0.45, 0.85, 0.72), 0.9, PI * 0.5)
	var porcelain := Color(0.97, 0.97, 0.98)
	MU.rbox(wc, Vector3(0.42, 0.38, 0.17), Vector3(0, 0.6, -0.26), porcelain, 0.04)
	# Cuvette creuse et évasée (pied plus étroit), eau au fond
	MU.vessel(wc, Vector3(0, 0, 0.06), porcelain, 0.38, 0.48, 0.4, 0.035, 0.3, 0.19, 0.55, 0.3)
	var wwater := MU.cyl(wc, 0.065, 0.006, Vector3(0, 0.125, 0.07), Color(0.4, 0.65, 0.8), -1.0, 16)
	wwater.scale = Vector3(1.0, 1.0, 1.3)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.35, 0.6, 0.8, 0.8)
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.roughness = 0.02
	wwater.material_override = wmat
	# Lunette (anneau) + abattant relevé contre le réservoir
	var seat := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.12
	tor.outer_radius = 0.18
	tor.rings = 24
	tor.ring_segments = 8
	seat.mesh = tor
	seat.material_override = MU.mat(COL_WHITE, 0.35)
	seat.position = Vector3(0, 0.415, 0.07)
	seat.scale = Vector3(1.0, 0.3, 1.25)
	wc.add_child(seat)
	var cover := Node3D.new()
	cover.position = Vector3(0, 0.43, -0.16)
	cover.rotation.x = -1.35
	wc.add_child(cover)
	MU.rbox(cover, Vector3(0.36, 0.022, 0.44), Vector3(0, 0.011, 0.22), COL_WHITE, 0.01)

	var tank_lid := _lid(wc, Vector3(0, 0.79, -0.35), Vector3(0.45, 0.04, 0.2), porcelain, -1.4)
	MU.cyl(tank_lid, 0.025, 0.012, Vector3(0, 0.045, 0.1), COL_METAL, -1.0, 12)
	for i in 6:
		_rot_z(MU.cyl(self, 0.012, 0.5, Vector3(13.1, 0.8 + i * 0.15, 12.13), COL_METAL, -1.0, 8), PI * 0.5)
	MU.rbox(self, Vector3(0.45, 0.6, 0.04), Vector3(13.1, 1.2, 12.16), Color(0.3, 0.7, 0.85), 0.015)
	_rug(Rect2(10.8, 19.9, 1.4, 0.6), Color(0.3, 0.6, 0.75), Color(0.4, 0.7, 0.85))


# ================================================================ CHAMBRE DU PETIT

func _build_chambre_petit() -> void:
	var bed := _spot("le lit du petit", Vector3(15.2, 0, 20.95), Vector3(1.0, 0.55, 1.9), 1.2, PI)
	MU.rbox(bed, Vector3(1.0, 0.28, 1.9), Vector3(0, 0.18, 0), Color(0.95, 0.95, 0.95), 0.04)
	_drawer(bed, Vector3(0, 0.15, 0.95), 0.9, 0.2, 0.8, Color(0.4, 0.7, 0.95), 0.5)
	MU.rbox(bed, Vector3(1.04, 0.8, 0.07), Vector3(0, 0.4, -0.98), Color(0.4, 0.7, 0.95), 0.03)
	MU.rbox(bed, Vector3(0.92, 0.16, 1.8), Vector3(0, 0.38, 0), COL_WHITE, 0.06)
	MU.register_style(Color(0.95, 0.6, 0.2), "fabric")
	MU.rbox(bed, Vector3(0.96, 0.08, 1.2), Vector3(0, 0.47, 0.3), Color(0.95, 0.6, 0.2), 0.04)
	MU.rbox(bed, Vector3(0.6, 0.12, 0.3), Vector3(0, 0.51, -0.7), COL_WHITE, 0.05)
	MU.sphere(bed, 0.12, Vector3(0.25, 0.6, -0.6), Color(0.6, 0.4, 0.25), 10)

	var toys := _spot("le coffre à jouets", Vector3(19.5, 0, 21.5), Vector3(1.0, 0.5, 0.5), 1.0, PI)
	MU.rbox(toys, Vector3(1.0, 0.44, 0.5), Vector3(0, 0.22, 0), Color(0.95, 0.75, 0.2), 0.04)
	MU.box(toys, Vector3(0.9, 0.02, 0.4), Vector3(0, 0.435, 0), COL_INSIDE)
	var toy_cols: Array[Color] = [Color(0.9, 0.2, 0.2), Color(0.2, 0.5, 0.9), Color(0.3, 0.8, 0.3), Color(0.95, 0.8, 0.2)]
	for i in 3:
		MU.rbox(toys, Vector3(0.12, 0.12, 0.12), Vector3(-0.3 + i * 0.3, 0.4, 0), toy_cols[i], 0.02)
	_lid(toys, Vector3(0, 0.44, -0.25), Vector3(1.02, 0.07, 0.52), Color(0.3, 0.6, 0.9))

	var wardrobe := _spot("l'armoire du petit", Vector3(20.68, 0, 14.0), Vector3(1.2, 1.7, 0.5), 1.2, -PI * 0.5)
	_cabinet(wardrobe, Vector3(1.2, 1.7, 0.5), Color(0.95, 0.95, 0.95), 2)
	wardrobe.set_hideable("armoire", Vector3(0, 1.3, 0.29), Vector3(0, 0, 0.85))
	hide_spots.append(wardrobe)

	var desk := _spot("le bureau du petit", Vector3(14.32, 0, 15.0), Vector3(1.1, 0.7, 0.55), 1.0, PI * 0.5)
	MU.rbox(desk, Vector3(1.1, 0.04, 0.55), Vector3(0, 0.68, 0), COL_LIGHT_WOOD, 0.012)
	for sx in [-0.5, 0.5]:
		MU.rbox(desk, Vector3(0.04, 0.66, 0.5), Vector3(sx, 0.33, 0), COL_WHITE, 0.01)
	MU.rbox(desk, Vector3(0.5, 0.12, 0.48), Vector3(0.2, 0.6, -0.02), COL_WHITE, 0.01)
	_drawer(desk, Vector3(0.2, 0.6, 0.26), 0.5, 0.12, 0.45, Color(0.95, 0.5, 0.5), 0.28)
	MU.rbox(desk, Vector3(0.3, 0.02, 0.22), Vector3(-0.25, 0.71, 0), Color(0.95, 0.95, 0.9), 0.005)
	MU.cyl(desk, 0.04, 0.12, Vector3(-0.4, 0.76, -0.15), Color(0.3, 0.7, 0.4), -1.0, 10)
	_chair(Vector3(15.0, 0, 15.0), -PI * 0.5, Color(0.95, 0.5, 0.5))

	var shelf := _spot("l'étagère du petit", Vector3(20.75, 0, 18.6), Vector3(1.2, 1.2, 0.35), 1.0, -PI * 0.5)
	_vis_shelf(shelf, Vector3(1.2, 1.2, 0.35), Color(0.95, 0.95, 0.95))

	MU.cyl(self, 1.1, 0.012, Vector3(17.5, 0.006, 17.6), Color(0.95, 0.85, 0.4), -1.0, 28)
	MU.sphere(self, 0.11, Vector3(18.4, 0.11, 18.3), Color(0.9, 0.2, 0.2), 12)
	for i in 4:
		MU.rbox(self, Vector3(0.1, 0.1, 0.1), Vector3(16.6 + i * 0.13, 0.05 + (i % 2) * 0.1, 18.0 - (i % 2) * 0.05), toy_cols[i], 0.015)
	_frame(Vector3(16.0, 1.7, 12.12), 0.0, 0.8, 0.6, Color(0.95, 0.7, 0.3))


# ================================================================ BUREAU

func _build_bureau() -> void:
	var desk := _spot("le bureau", Vector3(24.0, 0, 21.5), Vector3(1.8, 0.76, 0.75), 1.3, PI)
	MU.rbox(desk, Vector3(1.8, 0.05, 0.75), Vector3(0, 0.735, 0), COL_WOOD, 0.015)
	MU.rbox(desk, Vector3(0.5, 0.7, 0.7), Vector3(0.62, 0.36, -0.02), COL_DARK_WOOD, 0.01)
	for i in 2:
		_drawer(desk, Vector3(0.62, 0.2 + i * 0.3, 0.34), 0.48, 0.28, 0.6, COL_DARK_WOOD.darkened(0.06), 0.32)
	MU.rbox(desk, Vector3(0.05, 0.7, 0.7), Vector3(-0.85, 0.36, -0.02), COL_DARK_WOOD, 0.01)
	MU.rbox(desk, Vector3(0.8, 0.48, 0.04), Vector3(-0.1, 1.06, -0.2), COL_BLACK, 0.015)
	var scr := MU.box(desk, Vector3(0.74, 0.42, 0.01), Vector3(-0.1, 1.06, -0.177), Color(0.3, 0.5, 0.9))
	scr.material_override = MU.mat(Color(0.3, 0.5, 0.9), 0.5, 1.2)
	MU.rbox(desk, Vector3(0.08, 0.24, 0.06), Vector3(-0.1, 0.87, -0.22), COL_BLACK, 0.01)
	MU.rbox(desk, Vector3(0.45, 0.02, 0.15), Vector3(-0.1, 0.77, 0.1), Color(0.25, 0.25, 0.27), 0.006)
	MU.rbox(desk, Vector3(0.06, 0.03, 0.1), Vector3(0.25, 0.77, 0.12), Color(0.25, 0.25, 0.27), 0.012)
	MU.cyl(desk, 0.04, 0.1, Vector3(0.5, 0.81, -0.1), Color(0.9, 0.9, 0.9), -1.0, 12)
	var chair := _obstacle(Vector3(24.0, 0, 20.6), Vector3(0.55, 1.0, 0.55), 0.0)
	MU.rbox(chair, Vector3(0.5, 0.08, 0.5), Vector3(0, 0.48, 0), COL_BLACK, 0.03)
	MU.rbox(chair, Vector3(0.48, 0.6, 0.07), Vector3(0, 0.85, 0.23), COL_BLACK, 0.03)
	MU.cyl(chair, 0.03, 0.42, Vector3(0, 0.23, 0), COL_METAL, -1.0, 8)
	for i in 5:
		var a := TAU * i / 5.0
		var leg := MU.rbox(chair, Vector3(0.05, 0.03, 0.28), Vector3(sin(a) * 0.14, 0.03, cos(a) * 0.14), COL_BLACK, 0.01)
		leg.rotation.y = a

	var shelf := _spot("l'étagère", Vector3(26.72, 0, 15.5), Vector3(1.6, 1.9, 0.42), 1.4, -PI * 0.5)
	_vis_shelf(shelf, Vector3(1.6, 1.9, 0.42), Color(0.9, 0.9, 0.88))

	var filing := _spot("le classeur métallique", Vector3(21.33, 0, 14.0), Vector3(0.5, 1.2, 0.6), 1.2, PI * 0.5)
	MU.rbox(filing, Vector3(0.5, 1.2, 0.58), Vector3(0, 0.6, -0.01), Color(0.5, 0.55, 0.6), 0.02)
	for i in 3:
		_drawer(filing, Vector3(0, 0.22 + i * 0.38, 0.3), 0.5, 0.36, 0.55, Color(0.55, 0.6, 0.65), 0.4)

	var boxes := _spot("les cartons", Vector3(21.65, 0, 21.3), Vector3(0.9, 0.9, 0.8), 1.3)
	var card := Color(0.78, 0.6, 0.38)
	MU.rbox(boxes, Vector3(0.9, 0.5, 0.8), Vector3(0, 0.25, 0), card, 0.015)
	MU.rbox(boxes, Vector3(0.6, 0.35, 0.55), Vector3(0.1, 0.675, 0.05), card.darkened(0.08), 0.015)
	MU.box(boxes, Vector3(0.5, 0.02, 0.45), Vector3(0.1, 0.84, 0.05), COL_INSIDE)
	for sgn in [-1.0, 1.0]:
		var flap := Node3D.new()
		flap.position = Vector3(0.1 + sgn * 0.3, 0.85, 0.05)
		boxes.add_child(flap)
		MU.box(flap, Vector3(0.3, 0.01, 0.55), Vector3(-sgn * 0.15, 0, 0), card)
		boxes.add_part(flap, "rotation:z", sgn * -2.0)

	var sofa := _spot("le clic-clac", Vector3(26.45, 0, 19.3), Vector3(1.9, 0.9, 0.9), 1.3, -PI * 0.5)
	_vis_sofa(sofa, 1.9, Color(0.45, 0.55, 0.35))

	_rug(Rect2(22.6, 15.8, 2.8, 2.2), Color(0.3, 0.45, 0.4), Color(0.4, 0.55, 0.5))
	MU.rbox(self, Vector3(0.9, 1.2, 0.03), Vector3(25.5, 1.6, 12.12), Color(0.15, 0.45, 0.8), 0.01)
	MU.sphere(self, 0.18, Vector3(25.5, 1.5, 12.14), COL_WHITE, 12)


# ================================================================ BUANDERIE

func _build_buanderie() -> void:
	var load_cols: Array[Color] = [Color(0.4, 0.6, 0.9), Color(0.9, 0.5, 0.5)]
	for i in 2:
		var label := "la machine à laver" if i == 0 else "le sèche-linge"
		var m := _spot(label, Vector3(27.95 + i * 0.75, 0, 21.6), Vector3(0.65, 0.88, 0.62), 1.0, PI)
		MU.rbox(m, Vector3(0.65, 0.88, 0.6), Vector3(0, 0.44, -0.01), COL_WHITE, 0.04)
		MU.rbox(m, Vector3(0.6, 0.1, 0.02), Vector3(0, 0.8, 0.3), Color(0.85, 0.87, 0.9), 0.01)
		_rot_x(MU.cyl(m, 0.03, 0.03, Vector3(0.2, 0.8, 0.31), COL_METAL, -1.0, 12), PI * 0.5)
		_rot_x(MU.cyl(m, 0.2, 0.02, Vector3(0, 0.4, 0.29), COL_INSIDE, -1.0, 18), PI * 0.5)
		MU.sphere(m, 0.12, Vector3(0, 0.38, 0.15), load_cols[i], 8)
		var piv := Node3D.new()
		piv.position = Vector3(-0.22, 0.4, 0.31)
		m.add_child(piv)
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.15
		tor.outer_radius = 0.21
		tor.rings = 20
		tor.ring_segments = 8
		ring.mesh = tor
		ring.material_override = MU.mat(Color(0.75, 0.77, 0.8), 0.3)
		ring.rotation.x = PI * 0.5
		ring.position = Vector3(0.22, 0, 0.02)
		piv.add_child(ring)
		var gl := MU.cyl(piv, 0.16, 0.02, Vector3(0.22, 0, 0.02), Color(0.4, 0.5, 0.6), -1.0, 18)
		gl.rotation.x = PI * 0.5
		gl.material_override = MU.mat(Color(0.35, 0.45, 0.55), 0.05)
		m.add_part(piv, "rotation:y", -1.8)

	var cab := _spot("l'armoire à produits", Vector3(31.72, 0, 15.8), Vector3(1.4, 1.8, 0.45), 1.3, -PI * 0.5)
	_cabinet(cab, Vector3(1.4, 1.8, 0.45), Color(0.95, 0.95, 0.95), 2)
	cab.set_hideable("armoire", Vector3(0, 1.4, 0.27), Vector3(0, 0, 0.8))
	hide_spots.append(cab)

	var basket := _spot("la corbeille à linge", Vector3(30.9, 0, 21.55), Vector3(0.6, 0.4, 0.45), 0.8, PI)
	MU.rbox(basket, Vector3(0.6, 0.34, 0.45), Vector3(0, 0.17, 0), Color(0.3, 0.6, 0.85), 0.06)
	MU.rbox(basket, Vector3(0.5, 0.15, 0.35), Vector3(0, 0.34, 0), Color(0.95, 0.95, 0.95), 0.06)
	_lid(basket, Vector3(0, 0.36, -0.225), Vector3(0.62, 0.05, 0.47), Color(0.3, 0.6, 0.85), -1.5)

	var boiler := _obstacle(Vector3(27.6, 0, 12.6), Vector3(0.6, 1.6, 0.6))
	MU.cyl(boiler, 0.28, 1.4, Vector3(0, 0.9, 0), COL_WHITE, -1.0, 18)
	var cap := MU.sphere(boiler, 0.28, Vector3(0, 1.6, 0), COL_WHITE, 18)
	cap.scale = Vector3(1, 0.3, 1)
	var rack := _obstacle(Vector3(29.5, 0, 20.0), Vector3(1.2, 1.0, 0.5))
	for sx in [-0.55, 0.55]:
		MU.cyl(rack, 0.012, 1.0, Vector3(sx, 0.5, 0), COL_METAL, -1.0, 6)
	for i in 4:
		_rot_z(MU.cyl(rack, 0.008, 1.1, Vector3(0, 0.95, -0.18 + i * 0.12), COL_METAL, -1.0, 6), PI * 0.5)
	var linen_cols: Array[Color] = [Color(0.9, 0.3, 0.3), Color(0.3, 0.5, 0.9), COL_WHITE]
	for i in 3:
		MU.rbox(rack, Vector3(0.3, 0.45, 0.01), Vector3(-0.35 + i * 0.35, 0.72, -0.06 + (i % 2) * 0.12), linen_cols[i], 0.005)


# ================================================================ ÉTAGE, ESCALIER, PORTES À CLÉ

const FLOOR_H := 2.8
const CAGE_X := 23.5
const CAGE_DOOR_Z := 8.72
const STAIR_X_BOT := 24.0
const STAIR_X_TOP := 28.2
const STAIR_Z0 := 8.05
const STAIR_Z1 := 9.25
const STAIR_ZC := 8.65
const UP_HALL_Z := 10.1

## Round à partir duquel chaque pièce est ouverte.
const UNLOCK := {
	"salon": 1, "couloir": 1, "salle à manger": 1, "chambre": 1, "salle de bain": 1,
	"cuisine": 2, "chambre du petit": 3, "garage": 4, "bureau": 6, "buanderie": 8,
	"cage d'escalier": 10, "palier": 10, "home cinéma": 10, "salle de musique": 10,
	"débarras": 11, "bureau de madame": 11,
	"salle de sport": 12, "atelier": 12,
	"bibliothèque": 13, "lingerie": 13,
	"salle de jeux": 14, "toilettes": 14,
	"dressing": 15, "salle de bain de l'étage": 15,
	"chambre d'amis": 16, "chambre de la belle-mère": 16,
}

const UP_NORTH := [["chambre d'amis", 0.0, 7.0], ["dressing", 7.0, 10.7], ["salle de jeux", 10.7, 14.4], ["bibliothèque", 14.4, 18.1], ["salle de sport", 18.1, 21.8], ["home cinéma", 21.8, 25.4], ["débarras", 25.4, 29.0]]
const UP_SOUTH := [["chambre de la belle-mère", 0.0, 4.5], ["salle de bain de l'étage", 4.5, 8.5], ["toilettes", 8.5, 12.5], ["lingerie", 12.5, 16.6], ["atelier", 16.6, 20.7], ["bureau de madame", 20.7, 24.8], ["salle de musique", 24.8, 29.0]]

var node3: Dictionary = {}
var unlocked: Dictionary = {}
var current_round := 1
var door_leaves: Array = []
var door_point_ids: Array = []
var stair_ids: Array[int] = []
var stair_gate: StaticBody3D
var upstairs_root: Node3D
var up_lights: Array = []
## Grande maison (multijoueur) : une aile ouest en plus, sur les deux niveaux
var big_map := false
## Navmesh (cuit au runtime depuis les collisions) : la femme contourne vraiment tables, lits, canapés
var nav_map: RID
var nav_region: RID
var nav_ok := false
var _nav_baking := false
var _nav_pending := false
var _nav_t0 := 0
var unlock_map: Dictionary = {}
var player_ref: Node3D
var _shadow_t := 0.0
## Nombre de lampes proches qui projettent des ombres (réglage de qualité)
var max_shadow_lights := 3
var motes: Array = []


func motes_visible(on: bool) -> void:
	for m in motes:
		if is_instance_valid(m):
			m.visible = on
			m.emitting = on


func room_unlock_round(key: String) -> int:
	return int(unlock_map.get(key, 1))


# ---------------------------------------------------------------- escalier

func _build_stairs() -> void:
	# Cage d'escalier au bout du couloir (côté opposé à l'entrée), montée vers +x
	var run := STAIR_X_TOP - STAIR_X_BOT
	var steps := 16
	var step_run := run / steps
	var step_h := FLOOR_H / steps
	var width := STAIR_Z1 - STAIR_Z0
	var sr := Node3D.new()
	sr.name = "Escalier"
	add_child(sr)
	for i in steps:
		var top := (i + 1) * step_h
		var x0 := STAIR_X_BOT + i * step_run
		var cx := x0 + step_run * 0.5
		MU.rbox(sr, Vector3(step_run + 0.02, 0.05, width), Vector3(cx, top - 0.025, STAIR_ZC), COL_WOOD, 0.01)
		MU.box(sr, Vector3(0.02, step_h, width - 0.02), Vector3(x0 + 0.01, top - step_h * 0.5, STAIR_ZC), COL_WHITE)
	# Rampe : collision lisse pour monter
	var length := sqrt(run * run + FLOOR_H * FLOOR_H) + 0.15
	var ang := atan2(FLOOR_H, run)
	var ramp := StaticBody3D.new()
	add_child(ramp)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(length, 0.2, width)
	cs.shape = shape
	cs.rotation.z = ang
	var mid := Vector3((STAIR_X_TOP + STAIR_X_BOT) * 0.5, FLOOR_H * 0.5, STAIR_ZC)
	cs.position = mid + Vector3(sin(ang), -cos(ang), 0) * 0.1
	ramp.add_child(cs)
	# dessous de l'escalier fermé (planche de limon côté mur)
	var under := MU.box(sr, Vector3(length, 0.3, width), mid + Vector3(sin(ang), -cos(ang), 0) * 0.2, COL_WHITE)
	under.rotation.z = ang
	# Murs de la cage : côté couloir (x = CAGE_X, porte) et côté sud (z = STAIR_Z1)
	var e := T * 0.5
	_wall(false, CAGE_X, 8.0, HALL_Z1, [CAGE_DOOR_Z])
	var enclosure := StaticBody3D.new()
	add_child(enclosure)
	_wall_piece(enclosure, true, STAIR_Z1 + 0.05 + e, CAGE_X, W, 0.0, WALL_H, true)
	# main courante contre le mur
	var rail := MU.rbox(sr, Vector3(length - 0.1, 0.06, 0.06), Vector3(mid.x, mid.y + 0.9, STAIR_Z1 - 0.02), COL_DARK_WOOD, 0.02)
	rail.rotation.z = ang
	var rail2 := MU.rbox(sr, Vector3(length - 0.1, 0.06, 0.06), Vector3(mid.x, mid.y + 0.9, 8.14), COL_DARK_WOOD, 0.02)
	rail2.rotation.z = ang
	# Lampe de la cage (éclaire les deux niveaux)
	var l := OmniLight3D.new()
	l.position = Vector3(26.0, 2.4, STAIR_ZC)
	l.omni_range = 5.5
	l.light_energy = 0.4
	l.light_color = Color(1.0, 0.9, 0.76)
	l.light_cull_mask = 3
	l.light_size = 0.2
	add_child(l)
	room_lights.append(l)
	# Rambarde de l'étage autour de la trémie
	var up_y := FLOOR_H
	var rb := StaticBody3D.new()
	add_child(rb)
	var segs: Array = [
		[Vector3((STAIR_X_BOT + STAIR_X_TOP - 0.6) * 0.5, up_y, STAIR_Z1 + 0.06), Vector3(run - 0.6, 1.0, 0.06)],
		[Vector3(STAIR_X_BOT - 0.03, up_y, (8.0 + STAIR_Z1) * 0.5), Vector3(0.06, 1.0, STAIR_Z1 - 8.0)],
	]
	for sg in segs:
		var c: Vector3 = sg[0]
		var sz: Vector3 = sg[1]
		MU.collider_box(rb, sz, c + Vector3(0, sz.y * 0.5, 0))
		MU.rbox(sr, Vector3(maxf(sz.x, 0.07), 0.06, maxf(sz.z, 0.07)), c + Vector3(0, 0.95, 0), COL_DARK_WOOD, 0.02)
		var n := int(maxf(sz.x, sz.z) / 0.25)
		for k in n + 1:
			var t := float(k) / maxf(1.0, n)
			var off := Vector3(-sz.x * 0.5 + sz.x * t, 0, -sz.z * 0.5 + sz.z * t)
			MU.cyl(sr, 0.016, 0.95, c + off + Vector3(0, 0.475, 0), COL_WHITE, -1.0, 8)
	set_layers(sr, 3)
	# Porte de la cage d'escalier, fermée à clé tant que l'étage n'est pas débloqué
	stair_gate = _make_leaf(false, CAGE_X, CAGE_DOOR_Z, DOOR_W - 0.06, 0.0, room_unlock_round("cage d'escalier"))


# ---------------------------------------------------------------- portes à clé

func _make_leaf(along_x: bool, fixed: float, c: float, w: float, base_y: float, round_n: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.set_meta("unlock_round", round_n)
	add_child(b)
	b.set_meta("base_y", base_y)
	var h := DOOR_H - 0.03
	var size := Vector3(w, h, 0.06) if along_x else Vector3(0.06, h, w)
	var pos := Vector3(c, base_y + h * 0.5, fixed) if along_x else Vector3(fixed, base_y + h * 0.5, c)
	MU.collider_box(b, size, pos)
	MU.rbox(b, size, pos, COL_DARK_WOOD, 0.015)
	# panneaux moulurés
	for k in 2:
		var py := base_y + h * (0.3 + 0.42 * k)
		var psize := Vector3(w * 0.7, h * 0.32, 0.075) if along_x else Vector3(0.075, h * 0.32, w * 0.7)
		var pp := Vector3(c, py, fixed) if along_x else Vector3(fixed, py, c)
		MU.rbox(b, psize, pp, COL_DARK_WOOD.lightened(0.08), 0.01)
	# poignée + cadenas des deux côtés
	for sgn in [-1.0, 1.0]:
		var n := Vector3(0, 0, sgn) if along_x else Vector3(sgn, 0, 0)
		var along := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
		var hp := pos + along * (w * 0.38) + n * 0.06 + Vector3(0, -0.05, 0)
		MU.sphere(b, 0.035, hp, Color(0.85, 0.7, 0.3), 10)
		var lock := MU.rbox(b, Vector3(0.09, 0.11, 0.09), hp + Vector3(0, -0.2, 0) + n * 0.02, Color(0.95, 0.75, 0.15), 0.02)
		lock.material_override = MU.mat(Color(0.95, 0.75, 0.15), 0.3, 0.15)
		var shackle := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.025
		tor.outer_radius = 0.035
		shackle.mesh = tor
		shackle.material_override = MU.mat(COL_METAL, 0.3)
		shackle.position = hp + Vector3(0, -0.13, 0) + n * 0.02
		shackle.rotation = Vector3(0, 0, PI * 0.5) if along_x else Vector3(PI * 0.5, 0, 0)
		b.add_child(shackle)
	if base_y > 0.5:
		set_layers(b, 2)
	return b


func _build_door_leaves() -> void:
	door_leaves.clear()
	for dd in doors:
		var p: Vector2 = dd[0]
		var along_x: bool = dd[1]
		var fl: int = dd[4] if dd.size() > 4 else 0
		var r := maxi(room_unlock_round(dd[2]), room_unlock_round(dd[3]))
		var fixed := p.y if along_x else p.x
		var c := p.x if along_x else p.y
		var leaf := _make_leaf(along_x, fixed, c, DOOR_W - 0.06, fl * FLOOR_H, r)
		door_leaves.append(leaf)


func _set_leaf(leaf: StaticBody3D, locked: bool) -> void:
	leaf.visible = locked
	leaf.collision_layer = 1 if locked else 0


## Ouvre les pièces prévues jusqu'à ce round. Renvoie les pièces nouvellement ouvertes.
func set_unlocked(round_n: int) -> Array:
	current_round = round_n
	var newly: Array = []
	unlocked.clear()
	for key in unlock_map:
		var r := int(unlock_map[key])
		if r <= round_n:
			unlocked[key] = true
			if r == round_n and round_n > 1:
				newly.append(key)
	for i in doors.size():
		var dd: Array = doors[i]
		var open: bool = unlocked.has(dd[2]) and unlocked.has(dd[3])
		_set_leaf(door_leaves[i], not open)
		if i < door_point_ids.size():
			for id in door_point_ids[i]:
				astar.set_point_disabled(int(id), not open)
	var up_open := unlocked.has("palier")
	_set_leaf(stair_gate, not up_open)
	for id in stair_ids:
		astar.set_point_disabled(id, not up_open)
	for l in up_lights:
		l.visible = up_open
	bake_nav()
	for key in node_ids:
		var k: String = key
		var base := k
		if k.begins_with("couloir_"):
			base = "couloir"
		elif k.begins_with("palier_"):
			base = "palier"
		if unlock_map.has(base):
			astar.set_point_disabled(int(node_ids[k]), not unlocked.has(base))
	return newly


func is_unlocked(key: String) -> bool:
	return unlocked.has(key)


# ---------------------------------------------------------------- étage

func _build_upstairs() -> void:
	upstairs_root = Node3D.new()
	upstairs_root.name = "Etage"
	add_child(upstairs_root)
	_parent = upstairs_root
	_base_y = FLOOR_H
	var y := FLOOR_H
	# Pièces
	rooms["palier"] = Rect2(-WING if big_map else 0.0, 8.0, W + (WING if big_map else 0.0), HALL_Z1 - 8.0)
	room_floor["palier"] = 1
	for rr in UP_NORTH:
		rooms[rr[0]] = Rect2(rr[1], 0.0, rr[2] - rr[1], 8.0)
		room_floor[rr[0]] = 1
		node3[rr[0]] = Vector3((rr[1] + rr[2]) * 0.5, y, 4.6)
	for rr in UP_SOUTH:
		rooms[rr[0]] = Rect2(rr[1], HALL_Z1, rr[2] - rr[1], D - HALL_Z1)
		room_floor[rr[0]] = 1
		node3[rr[0]] = Vector3((rr[1] + rr[2]) * 0.5, y, 15.0)
	node3["chambre d'amis"] = Vector3(4.6, y, 4.6)
	# Portes
	var north_doors: Array = []
	for i in UP_NORTH.size():
		var rr: Array = UP_NORTH[i]
		if rr[0] == "débarras":
			continue
		var dx: float = (rr[1] + rr[2]) * 0.5
		if i == 0:
			dx = 6.3
		elif rr[0] == "home cinéma":
			dx = 22.8
		north_doors.append(dx)
		doors.append([Vector2(dx, 8.0), true, rr[0], "palier", 1])
	var south_doors: Array = []
	for rr in UP_SOUTH:
		var dx: float = (rr[1] + rr[2]) * 0.5
		south_doors.append(dx)
		doors.append([Vector2(dx, HALL_Z1), true, rr[0], "palier", 1])
	# passages entre pièces (boucles)
	doors.append([Vector2(7.0, 6.0), false, "chambre d'amis", "dressing", 1])
	doors.append([Vector2(10.7, 4.0), false, "dressing", "salle de jeux", 1])
	doors.append([Vector2(18.1, 4.0), false, "bibliothèque", "salle de sport", 1])
	doors.append([Vector2(25.4, 4.0), false, "home cinéma", "débarras", 1])
	for i in range(1, UP_SOUTH.size()):
		doors.append([Vector2(UP_SOUTH[i][1], 15.0), false, UP_SOUTH[i - 1][0], UP_SOUTH[i][0], 1])
	# Murs
	var e := T * 0.5
	_wall(true, 0.0, -e, W + e, [], y)
	_wall(true, D, -e, W + e, [], y)
	_wall(false, 0.0, -e, D + e, [UP_HALL_Z] if big_map else [], y)
	_wall(false, W, -e, D + e, [], y)
	_wall(true, 8.0, 0.0, W, north_doors, y)
	_wall(true, HALL_Z1, 0.0, W, south_doors, y)
	var ngaps := {7.0: [6.0], 10.7: [4.0], 18.1: [4.0], 25.4: [4.0]}
	for i in range(1, UP_NORTH.size()):
		var x: float = UP_NORTH[i][1]
		_wall(false, x, 0.0, 8.0, ngaps.get(x, []), y)
	for i in range(1, UP_SOUTH.size()):
		var x2: float = UP_SOUTH[i][1]
		_wall(false, x2, HALL_Z1, D, [15.0], y)
	# Sols, plafond
	var mats := [
		_planks_mat(Color(0.7, 0.52, 0.36), Vector2(7, 8)), _flat_mat(Color(0.78, 0.66, 0.72)),
		_flat_mat(Color(0.55, 0.75, 0.9)), _planks_mat(Color(0.5, 0.34, 0.22), Vector2(4, 8)),
		_flat_mat(Color(0.35, 0.35, 0.38)), _flat_mat(Color(0.45, 0.15, 0.18)), _flat_mat(Color(0.6, 0.6, 0.58)),
	]
	var smats := [
		_flat_mat(Color(0.62, 0.55, 0.72)), _checker_mat(Color(0.95, 0.95, 0.92), Color(0.4, 0.6, 0.75), Vector2(4, 8.5), 0.3),
		_checker_mat(Color(0.9, 0.9, 0.88), Color(0.3, 0.3, 0.32), Vector2(4, 8.5), 0.25), _checker_mat(Color(0.88, 0.9, 0.92), Color(0.72, 0.76, 0.8), Vector2(4, 8.5), 0.4),
		_flat_mat(Color(0.5, 0.5, 0.5)), _planks_mat(Color(0.75, 0.6, 0.45), Vector2(4, 8.5)), _planks_mat(Color(0.45, 0.3, 0.2), Vector2(4, 8.5)),
	]
	for i in UP_NORTH.size():
		_floor_plane(rooms[UP_NORTH[i][0]], mats[i], y)
	for i in UP_SOUTH.size():
		_floor_plane(rooms[UP_SOUTH[i][0]], smats[i], y)
	var hall_mat := _planks_mat(Color(0.62, 0.44, 0.3), Vector2(W, 2.5))
	for r in [Rect2(0, STAIR_Z1 + 0.05, W, HALL_Z1 - STAIR_Z1 - 0.05), Rect2(0, 8.0, STAIR_X_BOT, STAIR_Z1 + 0.05 - 8.0), Rect2(STAIR_X_TOP, 8.0, W - STAIR_X_TOP, STAIR_Z1 + 0.05 - 8.0)]:
		_floor_plane(r, hall_mat, y)
	MU.box(upstairs_root, Vector3(W + T, 0.1, D + T), Vector3(W * 0.5, y + WALL_H + 0.05, D * 0.5), Color(0.97, 0.96, 0.93))
	# Fenêtres
	for rr in UP_NORTH:
		if rr[0] != "home cinéma":
			_window(true, 0.0, (rr[1] + rr[2]) * 0.5, 1.0, y)
	for rr in UP_SOUTH:
		_window(true, D, (rr[1] + rr[2]) * 0.5, -1.0, y)
	# Lumières
	for key in ["palier"] + UP_NORTH.map(func(a): return a[0]) + UP_SOUTH.map(func(a): return a[0]):
		_room_lights(key, y)
	_furnish_upstairs()
	set_layers(upstairs_root, 2)
	for nd in upstairs_root.find_children("*", "Light3D", true, false):
		up_lights.append(nd)
	_parent = null
	_base_y = 0.0


func _floor_plane(r: Rect2, mat: Material, y: float) -> void:
	var pm := PlaneMesh.new()
	pm.size = r.size
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.position = Vector3(r.position.x + r.size.x * 0.5, y + 0.002, r.position.y + r.size.y * 0.5)
	mi.material_override = mat
	_par().add_child(mi)


const KIND_SIZE := {
	"armoire": Vector3(1.6, 2.1, 0.6), "commode": Vector3(1.2, 0.9, 0.5), "chevet": Vector3(0.48, 0.52, 0.42),
	"etagere": Vector3(1.4, 1.9, 0.42), "lit": Vector3(1.6, 0.6, 2.1), "canape": Vector3(2.0, 0.9, 0.95),
	"coffre": Vector3(1.0, 0.5, 0.5), "cartons": Vector3(0.9, 0.9, 0.8), "bureau": Vector3(1.6, 0.76, 0.7),
	"classeur": Vector3(0.5, 1.2, 0.6), "plante": Vector3(0.5, 1.3, 0.5), "metal": Vector3(1.0, 1.9, 0.5),
	"machine": Vector3(0.65, 0.88, 0.62), "panier": Vector3(0.48, 0.62, 0.48), "baignoire": Vector3(1.7, 0.6, 0.8),
	"vasque": Vector3(0.9, 0.85, 0.5), "wc": Vector3(0.45, 0.85, 0.72), "etabli": Vector3(2.0, 0.92, 0.7),
	"piano": Vector3(1.5, 1.25, 0.6), "meuble_tv": Vector3(1.8, 0.55, 0.45), "fauteuil": Vector3(1.0, 0.9, 1.0),
}


## Place un meuble fouillable contre un mur d'une pièce de l'étage.
func _put(kind: String, label: String, room: String, wall: String, t: float, hide: bool = false, color: Color = COL_WOOD) -> HidingSpot:
	var r: Rect2 = rooms[room]
	var sz: Vector3 = KIND_SIZE[kind]
	var d := sz.z
	var y := _base_y
	var pos := Vector3.ZERO
	var rot := 0.0
	match wall:
		"N":
			pos = Vector3(r.position.x + t * r.size.x, y, r.position.y + d * 0.5 + 0.12)
			rot = 0.0
		"S":
			pos = Vector3(r.position.x + t * r.size.x, y, r.end.y - d * 0.5 - 0.12)
			rot = PI
		"W":
			pos = Vector3(r.position.x + d * 0.5 + 0.12, y, r.position.y + t * r.size.y)
			rot = PI * 0.5
		"E":
			pos = Vector3(r.end.x - d * 0.5 - 0.12, y, r.position.y + t * r.size.y)
			rot = -PI * 0.5
	var b := _spot(label, pos, sz, 1.2, rot)
	match kind:
		"armoire":
			_cabinet(b, sz, color, 2)
			for i in 4:
				MU.rbox(b, Vector3(0.06, 0.8, 0.38), Vector3(-0.5 + i * 0.33, 1.35, -0.05), _clutter_col(), 0.02)
		"metal":
			_cabinet(b, sz, Color(0.4, 0.5, 0.6), 2)
		"commode":
			_chest_of_drawers(b, sz, color, 3)
		"chevet":
			_chest_of_drawers(b, sz, color, 2)
			var shade := MU.cyl(b, 0.13, 0.16, Vector3(0, 0.75, 0), Color(1, 0.92, 0.7), 0.08, 14)
			shade.material_override = MU.mat(Color(1, 0.92, 0.7), 0.8, 0.8)
		"etagere":
			_vis_shelf(b, sz, color)
		"canape":
			_vis_sofa(b, sz.x, color)
		"fauteuil":
			_vis_sofa(b, 1.05, color)
		"lit":
			for sx in [-0.77, 0.77]:
				MU.rbox(b, Vector3(0.06, 0.18, sz.z), Vector3(sx, 0.33, 0), color, 0.02)
			MU.rbox(b, Vector3(sz.x, 0.18, 0.06), Vector3(0, 0.33, sz.z * 0.5 - 0.03), color, 0.02)
			MU.rbox(b, Vector3(sz.x - 0.1, 0.03, sz.z - 0.1), Vector3(0, 0.4, 0), COL_DARK_WOOD, 0.01)
			for sx in [-0.75, 0.75]:
				for sz2 in [-sz.z * 0.5 + 0.05, sz.z * 0.5 - 0.05]:
					MU.cyl(b, 0.04, 0.25, Vector3(sx, 0.125, sz2), COL_DARK_WOOD, 0.035, 10)
			MU.rbox(b, Vector3(sz.x + 0.06, 1.0, 0.08), Vector3(0, 0.5, -sz.z * 0.5 - 0.02), color.darkened(0.2), 0.03)
			MU.rbox(b, Vector3(sz.x - 0.1, 0.2, sz.z - 0.1), Vector3(0, 0.52, 0), COL_WHITE, 0.07)
			MU.rbox(b, Vector3(sz.x - 0.04, 0.1, sz.z * 0.65), Vector3(0, 0.62, sz.z * 0.15), _clutter_col(), 0.05)
			MU.rbox(b, Vector3(0.55, 0.14, 0.35), Vector3(-0.35, 0.68, -sz.z * 0.5 + 0.3), COL_WHITE, 0.06)
			MU.rbox(b, Vector3(0.55, 0.14, 0.35), Vector3(0.35, 0.68, -sz.z * 0.5 + 0.3), COL_WHITE, 0.06)
		"coffre":
			MU.rbox(b, Vector3(sz.x, 0.42, sz.z), Vector3(0, 0.21, 0), color, 0.03)
			MU.box(b, Vector3(sz.x - 0.1, 0.02, sz.z - 0.1), Vector3(0, 0.415, 0), COL_INSIDE)
			_lid(b, Vector3(0, 0.42, -sz.z * 0.5), Vector3(sz.x + 0.02, 0.08, sz.z + 0.02), color.darkened(0.1))
		"cartons":
			var card := Color(0.78, 0.6, 0.38)
			MU.rbox(b, Vector3(0.9, 0.5, 0.8), Vector3(0, 0.25, 0), card, 0.015)
			MU.rbox(b, Vector3(0.6, 0.35, 0.55), Vector3(0.05, 0.675, 0.05), card.darkened(0.08), 0.015)
			MU.box(b, Vector3(0.5, 0.02, 0.45), Vector3(0.05, 0.84, 0.05), COL_INSIDE)
			for sgn in [-1.0, 1.0]:
				var flap := Node3D.new()
				flap.position = Vector3(0.05 + sgn * 0.3, 0.85, 0.05)
				b.add_child(flap)
				MU.box(flap, Vector3(0.3, 0.01, 0.55), Vector3(-sgn * 0.15, 0, 0), card)
				b.add_part(flap, "rotation:z", sgn * -2.0)
		"bureau":
			MU.rbox(b, Vector3(sz.x, 0.05, sz.z), Vector3(0, 0.735, 0), color, 0.015)
			MU.rbox(b, Vector3(0.48, 0.7, sz.z - 0.05), Vector3(sz.x * 0.5 - 0.27, 0.36, -0.02), color.darkened(0.15), 0.01)
			for i in 2:
				_drawer(b, Vector3(sz.x * 0.5 - 0.27, 0.2 + i * 0.3, sz.z * 0.5 - 0.02), 0.46, 0.28, 0.6, color.darkened(0.1), 0.3)
			MU.rbox(b, Vector3(0.05, 0.7, sz.z - 0.05), Vector3(-sz.x * 0.5 + 0.03, 0.36, -0.02), color.darkened(0.15), 0.01)
			MU.rbox(b, Vector3(0.3, 0.02, 0.22), Vector3(-0.2, 0.77, 0), Color(0.95, 0.95, 0.9), 0.005)
		"classeur":
			MU.rbox(b, Vector3(0.5, 1.2, 0.58), Vector3(0, 0.6, -0.01), Color(0.5, 0.55, 0.6), 0.02)
			for i in 3:
				_drawer(b, Vector3(0, 0.22 + i * 0.38, 0.3), 0.5, 0.36, 0.55, Color(0.55, 0.6, 0.65), 0.4)
		"plante":
			_vis_plant(b, true)
		"machine":
			MU.rbox(b, Vector3(0.65, 0.88, 0.6), Vector3(0, 0.44, -0.01), COL_WHITE, 0.04)
			_rot_x(MU.cyl(b, 0.2, 0.02, Vector3(0, 0.4, 0.29), COL_INSIDE, -1.0, 18), PI * 0.5)
			var piv := Node3D.new()
			piv.position = Vector3(-0.22, 0.4, 0.31)
			b.add_child(piv)
			var gl := MU.cyl(piv, 0.18, 0.03, Vector3(0.22, 0, 0.02), Color(0.5, 0.55, 0.62), -1.0, 18)
			gl.rotation.x = PI * 0.5
			b.add_part(piv, "rotation:y", -1.8)
		"panier":
			MU.cyl(b, 0.21, 0.56, Vector3(0, 0.28, 0), Color(0.75, 0.6, 0.4), 0.24, 14)
			_lid(b, Vector3(0, 0.56, -0.24), Vector3(0.5, 0.05, 0.5), Color(0.7, 0.55, 0.36), -1.5)
		"baignoire":
			MU.vessel(b, Vector3.ZERO, Color(0.97, 0.97, 0.98), sz.x, sz.z, 0.58, 0.08, 0.5, 0.22, 1.0, 0.78)
			var water := MU.rbox(b, Vector3(sz.x - 0.35, 0.01, sz.z - 0.25), Vector3(0, 0.3, 0), Color(0.5, 0.8, 0.95), 0.18)
			var wm := StandardMaterial3D.new()
			wm.albedo_color = Color(0.45, 0.78, 0.95, 0.55)
			wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			wm.roughness = 0.03
			water.material_override = wm
			MU.cyl(b, 0.025, 0.18, Vector3(sz.x * 0.5 - 0.08, 0.66, -0.28), COL_METAL, -1.0, 10)
		"vasque":
			_cabinet(b, Vector3(sz.x, 0.82, sz.z), COL_WHITE, 2)
			MU.rbox(b, Vector3(sz.x + 0.04, 0.05, sz.z + 0.04), Vector3(0, 0.845, 0), Color(0.55, 0.42, 0.3), 0.015)
			MU.vessel(b, Vector3(0, 0.87, 0.03), Color(0.97, 0.97, 0.98), 0.44, 0.36, 0.15, 0.015, 0.13, 0.18, 0.75, 0.55)
			MU.cyl(b, 0.015, 0.3, Vector3(0, 1.02, -0.18), COL_METAL, -1.0, 10)
		"wc":
			MU.rbox(b, Vector3(0.42, 0.38, 0.17), Vector3(0, 0.6, -0.26), COL_WHITE, 0.04)
			MU.vessel(b, Vector3(0, 0, 0.06), Color(0.97, 0.97, 0.98), 0.38, 0.48, 0.4, 0.035, 0.3, 0.19, 0.55, 0.3)
			_lid(b, Vector3(0, 0.79, -0.35), Vector3(0.45, 0.04, 0.2), COL_WHITE, -1.4)
		"etabli":
			MU.rbox(b, Vector3(sz.x, 0.08, sz.z), Vector3(0, 0.88, 0), COL_LIGHT_WOOD, 0.015)
			for sx in [-sz.x * 0.5 + 0.08, sz.x * 0.5 - 0.08]:
				for sz2 in [-0.28, 0.28]:
					MU.rbox(b, Vector3(0.07, 0.84, 0.07), Vector3(sx, 0.42, sz2), COL_WOOD, 0.01)
			MU.rbox(b, Vector3(0.8, 0.3, 0.6), Vector3(0.4, 0.69, -0.02), COL_WOOD, 0.01)
			_drawer(b, Vector3(0.4, 0.69, 0.3), 0.8, 0.28, 0.55, COL_WOOD.darkened(0.06), 0.3)
			MU.rbox(b, Vector3(0.3, 0.12, 0.15), Vector3(-0.6, 0.98, 0.1), Color(0.85, 0.2, 0.2), 0.02)
		"piano":
			MU.rbox(b, Vector3(sz.x, 1.2, 0.45), Vector3(0, 0.6, -0.07), COL_BLACK, 0.03)
			MU.rbox(b, Vector3(sz.x - 0.1, 0.06, 0.25), Vector3(0, 0.72, 0.2), COL_WHITE, 0.005)
			for k in 14:
				MU.box(b, Vector3(0.03, 0.04, 0.14), Vector3(-0.6 + k * 0.095, 0.76, 0.16), COL_BLACK)
			_lid(b, Vector3(0, 0.78, 0.08), Vector3(sz.x - 0.1, 0.03, 0.22), COL_BLACK, -1.4)
		"meuble_tv":
			_cabinet(b, sz, COL_DARK_WOOD, 2)
			MU.rbox(b, Vector3(1.4, 0.8, 0.06), Vector3(0, 0.98, -0.05), Color(0.06, 0.06, 0.07), 0.02)
	if hide:
		if kind == "lit":
			b.set_hideable("lit", Vector3(0, 0.15, sz.z * 0.5 - 0.3), Vector3(0, 0, sz.z * 0.5 + 0.65))
		else:
			b.set_hideable("armoire", Vector3(0, 1.45, sz.z * 0.5 + 0.04), Vector3(0, 0, sz.z * 0.5 + 0.65))
		hide_spots.append(b)
	return b


func _furnish_upstairs() -> void:
	var y := FLOOR_H
	# Nord
	_put("lit", "le lit d'amis", "chambre d'amis", "N", 0.5, true)
	_put("chevet", "la table de chevet d'amis", "chambre d'amis", "N", 0.22)
	_put("armoire", "l'armoire d'amis", "chambre d'amis", "W", 0.5, true, Color(0.82, 0.74, 0.62))
	_put("commode", "la commode d'amis", "chambre d'amis", "E", 0.22)
	_put("armoire", "la penderie", "dressing", "W", 0.25, true)
	_put("commode", "le chiffonnier", "dressing", "N", 0.5, false, Color(0.9, 0.88, 0.84))
	_put("etagere", "l'étagère à chaussures", "dressing", "E", 0.85, false, COL_WHITE)
	_put("coffre", "le coffre à jeux", "salle de jeux", "N", 0.5, false, Color(0.3, 0.6, 0.9))
	_put("etagere", "l'étagère à jeux", "salle de jeux", "E", 0.25, false, COL_WHITE)
	_put("canape", "le pouf géant", "salle de jeux", "W", 0.8, false, Color(0.95, 0.5, 0.3))
	_put("etagere", "la grande bibliothèque", "bibliothèque", "W", 0.25)
	_put("etagere", "les étagères de livres", "bibliothèque", "W", 0.75)
	_put("fauteuil", "le fauteuil de lecture", "bibliothèque", "N", 0.5, false, Color(0.55, 0.25, 0.2))
	_put("plante", "la plante de la bibliothèque", "bibliothèque", "E", 0.85)
	_put("metal", "le casier de sport", "salle de sport", "E", 0.25, true)
	_put("coffre", "le coffre à haltères", "salle de sport", "N", 0.5, false, COL_BLACK)
	_put("meuble_tv", "le meuble du home cinéma", "home cinéma", "N", 0.5)
	_put("etagere", "l'étagère à DVD", "home cinéma", "W", 0.3, false, COL_DARK_WOOD)
	var cin := _spot("le canapé du home cinéma", Vector3(23.3, y, 3.4), Vector3(2.0, 0.9, 0.95), 1.3, PI)
	_vis_sofa(cin, 2.0, Color(0.25, 0.25, 0.3))
	_put("cartons", "les vieux cartons", "débarras", "N", 0.3)
	_put("cartons", "les cartons de Noël", "débarras", "N", 0.75)
	_put("metal", "l'armoire du débarras", "débarras", "E", 0.5, true, COL_WHITE)
	_put("etagere", "l'étagère du débarras", "débarras", "W", 0.85, false, COL_METAL)
	# Sud
	_put("lit", "le lit de la belle-mère", "chambre de la belle-mère", "S", 0.5, true, Color(0.55, 0.3, 0.45))
	_put("armoire", "l'armoire de la belle-mère", "chambre de la belle-mère", "W", 0.3, true, COL_DARK_WOOD)
	_put("commode", "la coiffeuse", "chambre de la belle-mère", "E", 0.85, false, Color(0.9, 0.85, 0.9))
	_put("baignoire", "la baignoire de l'étage", "salle de bain de l'étage", "S", 0.5)
	_put("vasque", "le lavabo de l'étage", "salle de bain de l'étage", "W", 0.2)
	_put("panier", "le panier de l'étage", "salle de bain de l'étage", "E", 0.85)
	_put("wc", "les toilettes de l'étage", "toilettes", "S", 0.3)
	_put("commode", "le meuble des toilettes", "toilettes", "E", 0.2, false, COL_WHITE)
	_put("etagere", "l'étagère à papier", "toilettes", "W", 0.2, false, COL_WHITE)
	_put("machine", "la deuxième machine", "lingerie", "S", 0.3)
	_put("machine", "la sécheuse", "lingerie", "S", 0.5)
	_put("armoire", "l'armoire à linge", "lingerie", "W", 0.2, true, COL_WHITE)
	_put("panier", "la corbeille de la lingerie", "lingerie", "E", 0.85)
	_put("etabli", "l'établi de l'atelier", "atelier", "S", 0.5)
	_put("metal", "l'armoire de l'atelier", "atelier", "W", 0.2, true)
	_put("coffre", "la caisse de l'atelier", "atelier", "E", 0.85, false, Color(0.85, 0.15, 0.12))
	_put("bureau", "le bureau de madame", "bureau de madame", "S", 0.5, false, Color(0.9, 0.85, 0.8))
	_put("etagere", "l'étagère de madame", "bureau de madame", "W", 0.2, false, COL_WHITE)
	_put("classeur", "le classeur de madame", "bureau de madame", "E", 0.2)
	_put("piano", "le piano", "salle de musique", "E", 0.5)
	_put("etagere", "l'étagère à partitions", "salle de musique", "W", 0.2, false, COL_DARK_WOOD)
	_put("coffre", "l'étui à instruments", "salle de musique", "S", 0.5, false, COL_BLACK)
	# Palier
	var console := _spot("la commode du palier", Vector3(12.0, y, 10.75), Vector3(1.2, 0.8, 0.38), 1.0, PI)
	_chest_of_drawers(console, Vector3(1.2, 0.8, 0.38), COL_WOOD, 2)
	var pl := _spot("la plante du palier", Vector3(0.45, y, 8.45), Vector3(0.5, 1.3, 0.5), 0.9)
	_vis_plant(pl, true)
	# Déco : tapis, appareils de sport, cadres
	_rug(Rect2(1.5, 1.5, 4.0, 3.0), Color(0.6, 0.3, 0.3), Color(0.85, 0.7, 0.5))
	_rug(Rect2(11.5, 3.0, 2.2, 2.5), Color(0.3, 0.5, 0.8), Color(0.95, 0.8, 0.3))
	_rug(Rect2(22.5, 2.5, 2.2, 2.0), Color(0.15, 0.15, 0.18), Color(0.35, 0.1, 0.12))
	_rug(Rect2(1.0, 12.5, 2.5, 2.5), Color(0.6, 0.45, 0.6), Color(0.85, 0.75, 0.85))
	var bench := _obstacle(Vector3(19.3, y, 6.4), Vector3(0.5, 0.5, 1.3))
	MU.rbox(bench, Vector3(0.35, 0.08, 1.2), Vector3(0, 0.45, 0), COL_BLACK, 0.03)
	MU.rbox(bench, Vector3(0.08, 0.42, 0.08), Vector3(0, 0.21, 0.45), COL_METAL, 0.01)
	MU.rbox(bench, Vector3(0.08, 0.42, 0.08), Vector3(0, 0.21, -0.45), COL_METAL, 0.01)
	var bag := _obstacle(Vector3(21.0, y, 6.6), Vector3(0.5, 1.6, 0.5))
	MU.cyl(bag, 0.22, 1.0, Vector3(0, 1.0, 0), Color(0.75, 0.12, 0.1), -1.0, 14)
	MU.cyl(bag, 0.01, 0.7, Vector3(0, 2.15, 0), COL_METAL, -1.0, 6)
	for fx in [3.0, 10.7, 14.4, 18.1]:
		_frame(Vector3(fx, y + 1.7, 8.12), 0.0, 0.6, 0.45, _clutter_col())


# ================================================================ AILE OUEST (grande maison)

const WING := 15.0
const WING_N := [["salle de billard", -15.0, -10.0], ["cellier", -10.0, -5.0], ["véranda", -5.0, 0.0]]
const WING_S := [["chambre des jumeaux", -15.0, -10.0], ["salle d'eau", -10.0, -5.0], ["atelier de couture", -5.0, 0.0]]
const UP_WING_N := [["grenier", -15.0, -10.0], ["salle de yoga", -10.0, -5.0], ["chambre de l'ado", -5.0, 0.0]]
const UP_WING_S := [["salle de repassage", -15.0, -10.0], ["chambre de bébé", -10.0, -5.0], ["salle de bain des invités", -5.0, 0.0]]

## Grande maison : 37 pièces, plus de pièces débloquées tôt (on est jusqu'à 4).
const UNLOCK_BIG := {
	"salon": 1, "couloir": 1, "salle à manger": 1, "chambre": 1, "salle de bain": 1, "véranda": 1, "atelier de couture": 1,
	"cuisine": 2, "cellier": 2,
	"chambre du petit": 3, "salle d'eau": 3,
	"garage": 4, "salle de billard": 4,
	"bureau": 5, "chambre des jumeaux": 5,
	"buanderie": 6,
	"cage d'escalier": 10, "palier": 10, "home cinéma": 10, "salle de musique": 10,
	"débarras": 11, "bureau de madame": 11,
	"salle de sport": 12, "atelier": 12,
	"bibliothèque": 13, "lingerie": 13,
	"salle de jeux": 14, "toilettes": 14,
	"dressing": 15, "salle de bain de l'étage": 15,
	"chambre d'amis": 16, "chambre de la belle-mère": 16, "chambre de l'ado": 16, "salle de bain des invités": 16,
	"salle de yoga": 17, "chambre de bébé": 17,
	"grenier": 18, "salle de repassage": 18,
}


func _build_wing() -> void:
	var e := T * 0.5
	var x0 := -WING
	for fl in [0, 1]:
		var y: float = fl * FLOOR_H
		_base_y = y
		_parent = upstairs_root if fl == 1 else null
		var north: Array = WING_N if fl == 0 else UP_WING_N
		var south: Array = WING_S if fl == 0 else UP_WING_S
		var hall := "couloir" if fl == 0 else "palier"
		var nx: Array = []
		var sx: Array = []
		for rr in north:
			rooms[rr[0]] = Rect2(rr[1], 0.0, rr[2] - rr[1], 8.0)
			room_floor[rr[0]] = fl
			node3[rr[0]] = Vector3((rr[1] + rr[2]) * 0.5, y, 4.6)
			nx.append((rr[1] + rr[2]) * 0.5)
			doors.append([Vector2((rr[1] + rr[2]) * 0.5, 8.0), true, rr[0], hall, fl])
		for rr in south:
			rooms[rr[0]] = Rect2(rr[1], HALL_Z1, rr[2] - rr[1], D - HALL_Z1)
			room_floor[rr[0]] = fl
			node3[rr[0]] = Vector3((rr[1] + rr[2]) * 0.5, y, 15.0)
			sx.append((rr[1] + rr[2]) * 0.5)
			doors.append([Vector2((rr[1] + rr[2]) * 0.5, HALL_Z1), true, rr[0], hall, fl])
		for i in range(1, north.size()):
			doors.append([Vector2(north[i][1], 4.0), false, north[i - 1][0], north[i][0], fl])
		for i in range(1, south.size()):
			doors.append([Vector2(south[i][1], 15.0), false, south[i - 1][0], south[i][0], fl])
		# murs
		_wall(true, 0.0, x0 - e, 0.0, [], y)
		_wall(true, D, x0 - e, 0.0, [], y)
		_wall(false, x0, -e, D + e, [], y)
		_wall(true, 8.0, x0, 0.0, nx, y)
		_wall(true, HALL_Z1, x0, 0.0, sx, y)
		for i in range(1, north.size()):
			_wall(false, north[i][1], 0.0, 8.0, [4.0], y)
		for i in range(1, south.size()):
			_wall(false, south[i][1], HALL_Z1, D, [15.0], y)
		# sols
		var mats: Array = [
			_flat_mat(Color(0.2, 0.45, 0.3)), _checker_mat(Color(0.75, 0.7, 0.62), Color(0.5, 0.45, 0.4), Vector2(5, 8), 0.5),
			_planks_mat(Color(0.75, 0.6, 0.42), Vector2(5, 8)), _flat_mat(Color(0.55, 0.65, 0.85)),
			_checker_mat(Color(0.95, 0.95, 0.95), Color(0.35, 0.6, 0.6), Vector2(5, 8), 0.3), _planks_mat(Color(0.65, 0.5, 0.38), Vector2(5, 8)),
		]
		var k := 0
		for rr in north + south:
			_floor_plane(rooms[rr[0]], mats[(k + fl * 2) % mats.size()], y)
			k += 1
		if fl == 1:
			_floor_plane(Rect2(x0, 8.0, WING, HALL_Z1 - 8.0), _planks_mat(Color(0.62, 0.44, 0.3), Vector2(WING, 3)), y)
		# plafond / dalle (sol de l'étage)
		var slab := StaticBody3D.new()
		_par().add_child(slab)
		var size := Vector3(WING + e, 0.1, D + T)
		var pos := Vector3(x0 + WING * 0.5 - e * 0.5, y + WALL_H + 0.05, D * 0.5)
		MU.box(slab, size, pos, Color(0.97, 0.96, 0.93))
		MU.collider_box(slab, size, pos)
		_occ_box(slab, size - Vector3(0.1, 0.04, 0.1), pos)
		# fenêtres + lumières
		for rr in north:
			_window(true, 0.0, (rr[1] + rr[2]) * 0.5, 1.0, y)
			_room_lights(rr[0], y)
		for rr in south:
			_window(true, D, (rr[1] + rr[2]) * 0.5, -1.0, y)
			_room_lights(rr[0], y)
	_parent = null
	_base_y = 0.0
	# porte d'entrée au bout de l'aile
	MU.rbox(self, Vector3(0.08, 2.1, 1.0), Vector3(x0 + 0.12, 1.05, 9.6), COL_DARK_WOOD, 0.01)
	MU.sphere(self, 0.04, Vector3(x0 + 0.19, 1.0, 9.95), Color(0.85, 0.7, 0.3), 10)
	_rug(Rect2(x0 + 1.0, 9.0, WING - 2.0, 1.1), Color(0.55, 0.2, 0.2), Color(0.8, 0.55, 0.35))
	_furnish_wing()
	set_layers(upstairs_root, 2)
	up_lights.clear()
	for nd in upstairs_root.find_children("*", "Light3D", true, false):
		up_lights.append(nd)


func _furnish_wing() -> void:
	_base_y = 0.0
	_parent = null
	_put("bureau", "le bar du billard", "salle de billard", "W", 0.3, false, COL_DARK_WOOD)
	_put("etagere", "le présentoir à queues", "salle de billard", "E", 0.3, false, COL_DARK_WOOD)
	_put("coffre", "le coffre à boules", "salle de billard", "N", 0.5, false, Color(0.2, 0.45, 0.3))
	_put("fauteuil", "le fauteuil club", "salle de billard", "E", 0.8, false, Color(0.45, 0.2, 0.15))
	_put("etagere", "l'étagère à conserves", "cellier", "W", 0.3)
	_put("etagere", "le casier à vin", "cellier", "E", 0.3, false, COL_DARK_WOOD)
	_put("cartons", "les cartons du cellier", "cellier", "N", 0.5)
	_put("metal", "le placard à balais", "cellier", "W", 0.8, true)
	_put("canape", "le canapé de la véranda", "véranda", "N", 0.5, false, Color(0.9, 0.8, 0.5))
	_put("plante", "la plante de la véranda", "véranda", "W", 0.15)
	_put("coffre", "le coffre de jardin", "véranda", "E", 0.75, false, COL_LIGHT_WOOD)
	_put("lit", "le lit superposé", "chambre des jumeaux", "S", 0.5, true, Color(0.5, 0.7, 0.9))
	_put("armoire", "l'armoire des jumeaux", "chambre des jumeaux", "W", 0.35, true, Color(0.85, 0.9, 1.0))
	_put("coffre", "le coffre à jouets des jumeaux", "chambre des jumeaux", "E", 0.8, false, Color(0.95, 0.6, 0.3))
	_put("baignoire", "la baignoire de la salle d'eau", "salle d'eau", "S", 0.5)
	_put("vasque", "le lavabo de la salle d'eau", "salle d'eau", "W", 0.3)
	_put("panier", "le panier à linge de la salle d'eau", "salle d'eau", "E", 0.75)
	_put("bureau", "la table à couture", "atelier de couture", "S", 0.5, false, COL_LIGHT_WOOD)
	_put("commode", "la commode à tissus", "atelier de couture", "W", 0.75)
	_put("armoire", "l'armoire à tissus", "atelier de couture", "E", 0.35, true)
	_base_y = FLOOR_H
	_parent = upstairs_root
	_put("cartons", "les vieux cartons du grenier", "grenier", "N", 0.3)
	_put("cartons", "les cartons de souvenirs", "grenier", "N", 0.75)
	_put("coffre", "la vieille malle", "grenier", "W", 0.4, false, COL_DARK_WOOD)
	_put("metal", "la vieille armoire du grenier", "grenier", "E", 0.75, true, COL_DARK_WOOD)
	_put("etagere", "l'étagère à tapis", "salle de yoga", "W", 0.25, false, COL_LIGHT_WOOD)
	_put("plante", "le bambou", "salle de yoga", "N", 0.15)
	_put("coffre", "le coffre à coussins", "salle de yoga", "E", 0.75, false, Color(0.6, 0.4, 0.7))
	_put("commode", "le meuble zen", "salle de yoga", "N", 0.65, false, COL_LIGHT_WOOD)
	_put("lit", "le lit de l'ado", "chambre de l'ado", "N", 0.5, true, Color(0.3, 0.3, 0.35))
	_put("bureau", "le bureau de l'ado", "chambre de l'ado", "W", 0.75, false, COL_BLACK)
	_put("armoire", "l'armoire de l'ado", "chambre de l'ado", "E", 0.75, true, Color(0.3, 0.3, 0.35))
	_put("machine", "le sèche-linge du haut", "salle de repassage", "S", 0.3)
	_put("armoire", "l'armoire à draps", "salle de repassage", "W", 0.3, true, COL_WHITE)
	_put("panier", "le panier de repassage", "salle de repassage", "E", 0.75)
	_put("commode", "la table à langer", "chambre de bébé", "W", 0.3, false, COL_WHITE)
	_put("armoire", "l'armoire de bébé", "chambre de bébé", "E", 0.3, true, Color(1.0, 0.85, 0.9))
	_put("coffre", "le coffre à peluches", "chambre de bébé", "S", 0.5, false, Color(0.6, 0.8, 1.0))
	_put("baignoire", "la baignoire des invités", "salle de bain des invités", "S", 0.5)
	_put("vasque", "le lavabo des invités", "salle de bain des invités", "W", 0.75)
	_put("wc", "les toilettes des invités", "salle de bain des invités", "E", 0.3)
	_base_y = 0.0
	_parent = null


# ================================================================ graphe IA (2 niveaux)

func _hall_key(fl: int, x: float) -> String:
	return ("couloir_%.1f" if fl == 0 else "palier_%.1f") % x


func _build_graph() -> void:
	var next_id := 0
	for key in nodes:
		var c: Vector2 = nodes[key]
		node3[key] = Vector3(c.x, 0, c.y)
	for key in node3:
		astar.add_point(next_id, node3[key])
		node_ids[key] = next_id
		next_id += 1
	# Chaînes de couloir (une par étage)
	var chains := {0: [mx(1.5, 10.0), mx(16.0, 10.0), CAGE_X - 0.7], 1: [0.6, 14.5, 28.6]}
	if big_map:
		chains[0].append(-WING + 1.0)
		chains[0].append(0.0)
		chains[1].append(-WING + 1.0)
		chains[1].append(0.0)
	for dd in doors:
		var fl: int = dd[4] if dd.size() > 4 else 0
		if str(dd[3]) == "couloir" or str(dd[3]) == "palier":
			var dp: Vector2 = dd[0]
			if not chains[fl].has(dp.x):
				chains[fl].append(dp.x)
	var chain_ids := {0: {}, 1: {}}
	for fl in [0, 1]:
		var xs: Array = chains[fl]
		xs.sort()
		var z := hall_z if fl == 0 else UP_HALL_Z
		var prev := -1
		for x in xs:
			astar.add_point(next_id, Vector3(x, fl * FLOOR_H, z))
			node_ids[_hall_key(fl, x)] = next_id
			chain_ids[fl][x] = next_id
			if prev >= 0:
				astar.connect_points(prev, next_id)
			prev = next_id
			next_id += 1
	node_ids["couloir"] = node_ids[_hall_key(0, mx(16.0, 10.0))]
	node_ids["palier"] = node_ids[_hall_key(1, 14.5)]
	node3["couloir"] = Vector3(W * 0.5, 0, hall_z)
	node3["palier"] = Vector3(14.5, FLOOR_H, UP_HALL_Z)
	# Escalier
	var bot := next_id
	astar.add_point(bot, Vector3(CAGE_X - 0.5, 0, CAGE_DOOR_Z))
	var top := next_id + 1
	astar.add_point(top, Vector3(28.6, FLOOR_H, STAIR_ZC))
	next_id += 2
	astar.connect_points(bot, int(chain_ids[0][CAGE_X - 0.7]))
	astar.connect_points(bot, top)
	astar.connect_points(top, int(chain_ids[1][28.6]))
	stair_ids = [bot, top]
	# Portes
	door_point_ids.clear()
	for dd in doors:
		var p: Vector2 = dd[0]
		var along_x: bool = dd[1]
		var ra: String = dd[2]
		var rb: String = dd[3]
		var fl: int = dd[4] if dd.size() > 4 else 0
		var y := fl * FLOOR_H
		var key_b: String = _hall_key(fl, p.x) if (rb == "couloir" or rb == "palier") else rb
		var normal := Vector2(0, 1) if along_x else Vector2(1, 0)
		var ca3: Vector3 = astar.get_point_position(int(node_ids[ra]))
		var ca := Vector2(ca3.x, ca3.z)
		var side_a := p + normal * 0.8
		var side_b := p - normal * 0.8
		if (ca - p).dot(normal) < 0.0:
			var tmp := side_a
			side_a = side_b
			side_b = tmp
		var ida := next_id
		astar.add_point(ida, Vector3(side_a.x, y, side_a.y))
		var idb := next_id + 1
		astar.add_point(idb, Vector3(side_b.x, y, side_b.y))
		next_id += 2
		astar.connect_points(ida, idb)
		astar.connect_points(int(node_ids[ra]), ida)
		astar.connect_points(int(node_ids[key_b]), idb)
		door_point_ids.append([ida, idb])


var _probe := SphereShape3D.new()


## Point du graphe (actif) le plus proche atteignable en ligne droite.
func nearest_point(pos: Vector3) -> int:
	var space := get_world_3d().direct_space_state
	_probe.radius = 0.26
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _probe
	params.collision_mask = 1
	var order: Array = []
	for id in astar.get_point_ids():
		if astar.is_point_disabled(id):
			continue
		var p := astar.get_point_position(id)
		var dy := absf(p.y - pos.y)
		if dy > 1.6:
			continue
		order.append([Vector2(p.x - pos.x, p.z - pos.z).length() + dy, id])
	order.sort_custom(func(a, b): return a[0] < b[0])
	var from := pos + Vector3(0, 0.5, 0)
	for i in mini(order.size(), 12):
		var id: int = order[i][1]
		var p := astar.get_point_position(id)
		if absf(p.y - pos.y) > 0.3:
			continue
		params.transform = Transform3D(Basis(), from)
		params.motion = Vector3(p.x, from.y, p.z) - from
		var r := space.cast_motion(params)
		if r.size() > 0 and r[0] >= 0.99:
			return id
	for i in mini(order.size(), 12):
		var id2: int = order[i][1]
		var p2 := astar.get_point_position(id2)
		var q := PhysicsRayQueryParameters3D.create(from, p2 + Vector3(0, 0.5, 0), 1)
		if space.intersect_ray(q).is_empty():
			return id2
	if not order.is_empty():
		return int(order[0][1])
	return astar.get_closest_point(pos)


func room_of(pos: Vector3) -> String:
	var fl := 1 if pos.y > 1.4 else 0
	for key in rooms:
		if int(room_floor.get(key, 0)) != fl:
			continue
		var r: Rect2 = rooms[key]
		if r.has_point(Vector2(pos.x, pos.z)):
			return key
	return "couloir" if fl == 0 else "palier"


func room_center(key: String) -> Vector3:
	if node3.has(key):
		return node3[key]
	return Vector3(W * 0.5, 0, hall_z)


func random_room(exclude: Array = []) -> String:
	var keys: Array = []
	for k in node3.keys():
		if not exclude.has(k) and unlocked.has(k):
			keys.append(k)
	if keys.is_empty():
		return "cuisine"
	return str(keys.pick_random())


func active_hide_spots() -> Array:
	var out: Array = []
	for s in hide_spots:
		if unlocked.has(s.room):
			out.append(s)
	return out


func available_spot_count() -> int:
	var n := 0
	for s in spots:
		if unlocked.has(s.room):
			n += 1
	return n


func set_layers(node: Node, mask: int) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = mask
	for c in node.get_children():
		set_layers(c, mask)


## Ombres seulement pour les lampes proches du joueur (perfs avec 25 pièces).
func _update_light_shadows(delta: float) -> void:
	_shadow_t -= delta
	if _shadow_t > 0.0 or player_ref == null:
		return
	_shadow_t = 0.4
	var pp := player_ref.global_position
	var order: Array = []
	for l in room_lights:
		var light: OmniLight3D = l
		if not light.is_visible_in_tree():
			light.shadow_enabled = false
			continue
		order.append([light.global_position.distance_to(pp), light])
	order.sort_custom(func(a, b): return a[0] < b[0])
	for i in order.size():
		order[i][1].shadow_enabled = i < max_shadow_lights and order[i][0] < 9.0


## Un point libre au sol dans une pièce (pas de meuble, loin des passages de l'IA). Vector3.INF si rien.
func find_free_point(room: String, clearance: float, graph_gap: float = 0.9) -> Vector3:
	if not rooms.has(room):
		return Vector3.INF
	var r: Rect2 = rooms[room]
	var y := FLOOR_H if int(room_floor.get(room, 0)) == 1 else 0.0
	var space := get_world_3d().direct_space_state
	var sh := SphereShape3D.new()
	sh.radius = clearance
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = 1
	var ids := astar.get_point_ids()
	for i in 80:
		var p := Vector3(randf_range(r.position.x + 0.6, r.end.x - 0.6), y, randf_range(r.position.y + 0.6, r.end.y - 0.6))
		var ok := true
		if graph_gap > 0.0:
			for id in ids:
				var ap := astar.get_point_position(id)
				if absf(ap.y - y) < 1.0 and Vector2(ap.x - p.x, ap.z - p.z).length() < graph_gap:
					ok = false
					break
		if not ok:
			continue
		q.transform = Transform3D(Basis(), p + Vector3(0, clearance + 0.06, 0))
		if not space.intersect_shape(q, 1).is_empty():
			continue
		var rq := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.4, 0), p + Vector3(0, -0.3, 0), 1)
		var hit := space.intersect_ray(rq)
		if hit.is_empty() or float(hit["position"].y) > y + 0.06:
			continue
		return p
	return Vector3.INF


func spot_in_room(room: String, name_part: String) -> HidingSpot:
	for sp in spots:
		if sp.room == room and sp.display_name.contains(name_part):
			return sp
	return null


# ================================================================ bières

func reset_spots() -> void:
	for s in spots:
		s.reset_spot()


func hide_beers(n: int, rng_seed: int = -1) -> void:
	var rng := RandomNumberGenerator.new()
	if rng_seed >= 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	var pool: Array = []
	var specials: Array = []
	for s in spots:
		if unlocked.has(s.room):
			pool.append(s)
			if s.special != "":
				specials.append(s)
	_shuffle(pool, rng)
	var placed := 0
	# une chance sur trois qu'une des bières soit dans une cachette spéciale (frigo, congélateur, chasse d'eau)
	if not specials.is_empty() and n >= 2 and rng.randf() < 0.35:
		specials[rng.randi() % specials.size()].has_beer = true
		placed += 1
	for sp in pool:
		if placed >= n:
			break
		if not sp.has_beer:
			sp.has_beer = true
			placed += 1


func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


## Round « bière en or » : une seule bière, dans une des cachettes les plus éloignées du canapé.
func hide_golden() -> void:
	var pool: Array = []
	for s in spots:
		if unlocked.has(s.room):
			pool.append(s)
	pool.sort_custom(func(a, b): return a.global_position.distance_to(couch_return_pos) > b.global_position.distance_to(couch_return_pos))
	if pool.is_empty():
		return
	var sp = pool[randi() % mini(4, pool.size())]
	sp.has_beer = true
	sp.golden = true


func _mark_special(sp: HidingSpot) -> void:
	var n := sp.display_name.to_lower()
	if n.contains("frigo") or n.contains("congélateur"):
		sp.special = "froid"
	elif n.contains("wc") or (n.contains("toilettes") and sp.size.y < 1.0):
		sp.special = "chasse"
		if n.contains("étage"):
			sp.display_name = "la chasse d'eau de l'étage"
		elif n.contains("invités"):
			sp.display_name = "la chasse d'eau des invités"
		else:
			sp.display_name = "la chasse d'eau"
	if sp.special != "":
		sp.search_time *= 1.6


## Meubles placés en partie au hasard : on échange des meubles d'encombrement proche
## (dans la même pièce, ou des rangements « passe-partout » entre pièces du même étage).
var current_layout := -1
var _orig_xf: Dictionary = {}
const GENERIC := ["armoire", "commode", "étagère", "etagere", "cartons", "carton", "coffre", "classeur", "placard", "bibliothèque", "meuble", "panier", "caisse", "malle", "buffet", "vaisselier"]


func shuffle_layout(layout_seed: int) -> void:
	if layout_seed == current_layout:
		return
	current_layout = layout_seed
	if _orig_xf.is_empty():
		for sp in spots:
			_orig_xf[sp] = sp.global_transform
	for sp in spots:
		sp.global_transform = _orig_xf[sp]
	if layout_seed > 0:
		var rng := RandomNumberGenerator.new()
		rng.seed = layout_seed
		var movable: Array = []
		for sp in spots:
			var n := sp.display_name.to_lower()
			if sp.special != "" or sp.size.x > 2.1 or n.contains("voiture") or n.contains("baignoire") or n.contains("lit") or n.contains("douche"):
				continue
			movable.append(sp)
		_shuffle(movable, rng)
		var used := {}
		for a in movable:
			if used.has(a):
				continue
			var cands: Array = []
			for b in movable:
				if b == a or used.has(b):
					continue
				if absf(a.size.x - b.size.x) > 0.25 or absf(a.size.z - b.size.z) > 0.22:
					continue
				if absf(_orig_xf[a].origin.y - _orig_xf[b].origin.y) > 0.5:
					continue
				if a.room == b.room or (_generic(a) and _generic(b)):
					cands.append(b)
			if cands.is_empty() or rng.randf() > 0.75:
				continue
			var b = cands[rng.randi() % cands.size()]
			var ta: Transform3D = a.global_transform
			a.global_transform = b.global_transform
			b.global_transform = ta
			used[a] = true
			used[b] = true
	for sp in spots:
		sp.room = room_of(sp.global_position)
	bake_nav()


func _generic(sp) -> bool:
	var n: String = sp.display_name.to_lower()
	for g in GENERIC:
		if n.contains(g):
			return true
	return false


## Position de la porte d'entrée (pour le livreur).
func front_door_pos() -> Vector3:
	var c = spot_in_room("couloir", "entrée")
	if c:
		return c.global_position
	return room_center("couloir")


## Coupure de courant : toutes les lampes s'éteignent (et la télé).
var power_on := true
var floor_lamp: OmniLight3D
var _lamp_mats: Array = []


func set_power(on: bool) -> void:
	power_on = on
	for l in room_lights:
		l.visible = on
	if on:
		for l in up_lights:
			l.visible = unlocked.has("palier")
	else:
		for l in up_lights:
			l.visible = false
	if tv_glow:
		tv_glow.visible = on
	if floor_lamp:
		floor_lamp.visible = on
	MU.mat(Color(1, 0.93, 0.75), 0.8, 1.0).emission_enabled = on
	var lamp_m: StandardMaterial3D = MU.mat(Color(1, 0.93, 0.78), 0.5, 0.9)
	lamp_m.emission_enabled = on



# ================================================================ NAVIGATION (navmesh)

func _init_nav() -> void:
	if nav_map.is_valid():
		return
	nav_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_up(nav_map, Vector3.UP)
	NavigationServer3D.map_set_cell_size(nav_map, 0.1)
	NavigationServer3D.map_set_cell_height(nav_map, 0.05)
	NavigationServer3D.map_set_active(nav_map, true)
	nav_region = NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(nav_region, nav_map)
	NavigationServer3D.region_set_transform(nav_region, Transform3D.IDENTITY)


## (Re)cuit le navmesh : à faire quand des portes se (dé)verrouillent.
func bake_nav() -> void:
	if not is_inside_tree():
		return
	_init_nav()
	if _nav_baking:
		_nav_pending = true
		return
	var nm := NavigationMesh.new()
	nm.cell_size = 0.1
	nm.cell_height = 0.05
	nm.agent_radius = 0.4
	nm.agent_height = 1.6
	nm.agent_max_climb = 0.3
	nm.agent_max_slope = 40.0
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.filter_baking_aabb = AABB(Vector3(-WING - 1.0, -0.5, -1.0), Vector3(W + WING + 2.0, 6.5, D + 2.0))
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, self)
	_nav_baking = true
	_nav_t0 = Time.get_ticks_msec()
	NavigationServer3D.bake_from_source_geometry_data_async(nm, src, _on_nav_baked.bind(nm))


func _on_nav_baked(nm: NavigationMesh) -> void:
	_nav_baking = false
	if not is_inside_tree():
		return
	NavigationServer3D.region_set_navigation_mesh(nav_region, nm)
	nav_ok = nm.get_polygon_count() > 0
	if _nav_pending:
		_nav_pending = false
		bake_nav()


## Chemin sur le navmesh (vide si indisponible).
func nav_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if not nav_ok or not nav_map.is_valid() or NavigationServer3D.map_get_iteration_id(nav_map) == 0:
		return PackedVector3Array()
	return NavigationServer3D.map_get_path(nav_map, from, to, true)


func _exit_tree() -> void:
	if nav_region.is_valid():
		NavigationServer3D.free_rid(nav_region)
	if nav_map.is_valid():
		NavigationServer3D.free_rid(nav_map)


# ================================================================ optimisation du rendu
# Le décor est fait de milliers de petites formes : chaque forme = un appel de dessin.
# On fusionne tout ce qui ne bouge jamais en quelques gros maillages (un par matériau et par zone),
# ce qui divise le travail du processeur par 10 à 20.

const MERGE_CELL := 6.5


func _occ_box(parent: Node3D, size: Vector3, pos: Vector3) -> void:
	var occ := OccluderInstance3D.new()
	var bo := BoxOccluder3D.new()
	bo.size = size
	occ.occluder = bo
	occ.position = pos
	parent.add_child(occ)


func optimize_static() -> void:
	if not is_inside_tree():
		return
	var skip := {}
	for l in door_leaves:
		skip[l] = true
	if stair_gate:
		skip[stair_gate] = true
	var groups := {}
	_collect_static(self, groups, skip)
	var merged_count := 0
	for sp in spots:
		merged_count += sp.merge_static()
	for k in groups:
		var g: Dictionary = groups[k]
		var items: Array = g["items"]
		if items.size() < 2:
			continue
		var root: Node3D = g["root"]
		var inv := root.global_transform.affine_inverse()
		var st := SurfaceTool.new()
		for mi in items:
			st.append_from(mi.mesh, 0, inv * mi.global_transform)
		var mesh := st.commit()
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.material_override = g["mat"]
		m.layers = g["layers"]
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if g["shadow"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m)
		for mi in items:
			mi.get_parent().remove_child(mi)
			mi.queue_free()
		merged_count += items.size()
	print("Décor fusionné : %d formes -> %d maillages" % [merged_count, groups.size()])


func _collect_static(n: Node, groups: Dictionary, skip: Dictionary) -> void:
	for c in n.get_children():
		if c is HidingSpot or skip.has(c) or c.has_meta("nomerge"):
			continue
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.get_child_count() == 0 and mi.mesh and mi.material_override and mi.visible and mi.mesh.get_surface_count() == 1:
				var root: Node3D = upstairs_root if upstairs_root and upstairs_root.is_ancestor_of(mi) else self
				var box: AABB = mi.global_transform * mi.get_aabb()
				var cc := box.get_center()
				var cell := Vector3i(floori(cc.x / MERGE_CELL), floori((cc.y + 0.2) / FLOOR_H), floori(cc.z / MERGE_CELL))
				var shadow := mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and box.get_longest_axis_size() > 0.4
				var kind := 1 if mi.mesh is PrimitiveMesh else 2
				var key := "%d|%d|%d|%s|%s|%d" % [root.get_instance_id(), mi.material_override.get_instance_id(), mi.layers, shadow, cell, kind]
				if not groups.has(key):
					groups[key] = {"root": root, "mat": mi.material_override, "layers": mi.layers, "shadow": shadow, "items": []}
				groups[key]["items"].append(mi)
				continue
		_collect_static(c, groups, skip)
