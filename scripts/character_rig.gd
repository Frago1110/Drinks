extends Node3D
## Personnage low-poly à facettes (style Schedule I) avec squelette de pivots
## et animations procédurales : repos, marche, course, accroupi, assis, fouille,
## poursuite, consoler (bébé), jumpscare.
## Utilisé par la femme, la belle-mère et les autres darons en multijoueur.

signal footstep(pos: Vector3, strength: float)

const HidingSpot = preload("res://scripts/hiding_spot.gd")

enum K { DARON, WIFE, MIL, TEEN }

var kind: int = K.DARON
var main_color := Color(0.2, 0.45, 0.85)

## Mode d'animation demandé par le propriétaire.
## "idle" / "move" (marche ou course selon la vitesse) / "crouch" / "sit" / "search"
## "chase" / "comfort" / "scare"
var mode := "move"
var speed := 0.0
## 0 = marche, 1 = course (forcé si >= 0 ; sinon déduit de la vitesse)
var run_override := -1.0
## Inclinaison vers l'avant en mode "comfort" (bébé : plus penché)
var bend := 0.15

# articulations
var hips: Node3D
var spine: Node3D
var neck: Node3D
var head: Node3D
var thigh := [null, null]
var shin := [null, null]
var foot := [null, null]
var upper := [null, null]
var fore := [null, null]
var hand := [null, null]

# visage
var pupils: Array[MeshInstance3D] = []
var eye_whites: Array[Node3D] = []
var brows: Array[Node3D] = []
var mouth: MeshInstance3D
var teeth: MeshInstance3D
var head_mesh: MeshInstance3D
var _glows: Array[MeshInstance3D] = []
var _face_light: OmniLight3D
var _skin_mat: StandardMaterial3D
var _skin_angry: StandardMaterial3D
var _pupil_mat: StandardMaterial3D
var _pupil_angry: StandardMaterial3D
var angry := false

var _hip_h := 0.92
var _phase := 0.0
var _t := 0.0
var _last_s := 0.0
var _blink_t := 3.0
var _pose: Dictionary = {}
var _hips_y := 0.92

static var _mesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}


## Vue à la 1re personne : pas de haut du torse (la caméra est juste au-dessus)
var first_person := false
## Tenue du daron (boutique) : {"shirt": Color, "mustache": int, "slippers": Color, "bunny": bool}
var outfit: Dictionary = {}


func setup(k: int, color: Color, fp: bool = false, out: Dictionary = {}) -> void:
	first_person = fp
	outfit = out
	if out.has("shirt"):
		color = out["shirt"]
	kind = k
	main_color = color
	_build()


# ================================================================ maillage low-poly à facettes

static func _flat(m: Mesh) -> Mesh:
	var st := SurfaceTool.new()
	st.create_from(m, 0)
	st.deindex()
	st.generate_normals()
	return st.commit()


static func _lp(kind_: String, a: float, b: float, c: float, segs: int) -> Mesh:
	var key := "%s_%.3f_%.3f_%.3f_%d" % [kind_, a, b, c, segs]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var m: PrimitiveMesh
	match kind_:
		"cyl":
			var cm := CylinderMesh.new()
			cm.bottom_radius = a
			cm.top_radius = b
			cm.height = c
			cm.radial_segments = segs
			cm.rings = 1
			m = cm
		"sph":
			var sm := SphereMesh.new()
			sm.radius = a
			sm.height = a * 2.0
			sm.radial_segments = segs
			sm.rings = maxi(3, segs / 2)
			m = sm
		_:
			var bm := BoxMesh.new()
			bm.size = Vector3(a, b, c)
			m = bm
	var res := _flat(m)
	_mesh_cache[key] = res
	return res


static func lp_mat(col: Color) -> StandardMaterial3D:
	var key := col.to_html()
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.82
	m.rim_enabled = true
	m.rim = 0.18
	m.rim_tint = 0.6
	_mat_cache[key] = m
	return m


func _put(parent: Node3D, mesh: Mesh, pos: Vector3, col: Color, scl := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	# les petits détails (yeux, nez, boutons...) ne projettent pas d'ombre
	if mesh.get_aabb().get_longest_axis_size() * maxf(scl.x, maxf(scl.y, scl.z)) < 0.16:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = lp_mat(col)
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _cyl(p: Node3D, r0: float, r1: float, h: float, pos: Vector3, col: Color, segs := 7, scl := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	return _put(p, _lp("cyl", r0, r1, h, segs), pos, col, scl, rot)


func _sph(p: Node3D, r: float, pos: Vector3, col: Color, segs := 8, scl := Vector3.ONE) -> MeshInstance3D:
	return _put(p, _lp("sph", r, 0, 0, segs), pos, col, scl)


func _box(p: Node3D, size: Vector3, pos: Vector3, col: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	return _put(p, _lp("box", size.x, size.y, size.z, 0), pos, col, Vector3.ONE, rot)


func _joint(parent: Node3D, pos: Vector3, nm: String) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.position = pos
	parent.add_child(n)
	return n


# ================================================================ construction

func _build() -> void:
	var skin := Color(0.96, 0.76, 0.6)
	var mil := kind == K.MIL
	var wife := kind == K.WIFE
	var daron := kind == K.DARON
	var teen := kind == K.TEEN
	var top := main_color
	var legs_col := Color(0.24, 0.3, 0.48) if daron else (Color(0.3, 0.38, 0.6) if teen else skin)
	var shoe := Color(0.28, 0.2, 0.16) if daron else (Color(0.95, 0.6, 0.75) if wife else (Color(0.97, 0.97, 0.97) if teen else Color(0.4, 0.3, 0.35)))
	if daron and outfit.has("slippers"):
		shoe = outfit["slippers"]
	var hair := Color(0.3, 0.17, 0.1) if wife else (Color(0.86, 0.86, 0.9) if mil else (Color(0.55, 0.32, 0.15) if teen else Color(0.25, 0.17, 0.12)))

	_hip_h = 0.92 if daron else 0.9
	var thigh_l := 0.42 if daron else 0.41
	var shin_l := 0.42 if daron else 0.41
	var hip_x := 0.115 if daron else 0.1
	var leg_r := 0.085 if daron else 0.062

	hips = _joint(self, Vector3(0, _hip_h, 0), "hips")
	_hips_y = _hip_h
	# bassin
	if daron:
		_cyl(hips, 0.2, 0.22, 0.2, Vector3(0, 0.0, 0), legs_col, 8, Vector3(1.05, 1, 0.85))
	# jambes
	for i in 2:
		var sx := -hip_x if i == 0 else hip_x
		thigh[i] = _joint(hips, Vector3(sx, -0.04, 0), "thigh%d" % i)
		_cyl(thigh[i], leg_r * 0.85, leg_r, thigh_l, Vector3(0, -thigh_l * 0.5, 0), legs_col, 7)
		shin[i] = _joint(thigh[i], Vector3(0, -thigh_l, 0), "shin%d" % i)
		_sph(shin[i], leg_r * 0.95, Vector3.ZERO, legs_col, 6)
		_cyl(shin[i], leg_r * 0.7, leg_r * 0.88, shin_l, Vector3(0, -shin_l * 0.5, 0), legs_col, 7)
		foot[i] = _joint(shin[i], Vector3(0, -shin_l, 0), "foot%d" % i)
		_box(foot[i], Vector3(0.13 if daron else 0.11, 0.08, 0.25), Vector3(0, -0.04, -0.05), shoe)
		if daron and outfit.get("bunny", false):
			# oreilles de lapin sur les pantoufles
			for ex in [-0.035, 0.035]:
				_box(foot[i], Vector3(0.025, 0.09, 0.02), Vector3(ex, 0.03, -0.14), shoe, Vector3(0.3, 0, ex * 4.0))
			_sph(foot[i], 0.025, Vector3(0, 0.0, -0.18), Color(0.95, 0.4, 0.5), 5)
		if daron:
			# chaussettes blanches dans les claquettes
			_cyl(shin[i], leg_r * 0.75, leg_r * 0.75, 0.08, Vector3(0, -shin_l + 0.04, 0), Color(0.95, 0.95, 0.93), 7)

	# jupe / robe (attachée au bassin)
	if teen:
		_cyl(hips, 0.17, 0.19, 0.18, Vector3(0, -0.02, 0), legs_col, 8, Vector3(1.05, 1, 0.85))
	elif not daron:
		_cyl(hips, 0.3 if wife else 0.29, 0.18, 0.5, Vector3(0, -0.12, 0), top, 9)
		if wife:
			_box(hips, Vector3(0.3, 0.44, 0.02), Vector3(0, -0.1, -0.26), Color(0.97, 0.95, 0.9), Vector3(0.12, 0, 0))

	spine = _joint(hips, Vector3(0, 0.06, 0), "spine")
	var chest_y := 0.3
	if daron:
		# gros ventre + maillot de foot
		_sph(spine, 0.3, Vector3(0, 0.12, -0.05), top, 9 if not first_person else 12, Vector3(0.88, 0.9, 0.8) if first_person else Vector3(1.0, 0.95, 0.92))
		if not first_person:
			_cyl(spine, 0.27, 0.25, 0.32, Vector3(0, 0.38, 0), top, 8, Vector3(1.05, 1, 0.82))
			_box(spine, Vector3(0.16, 0.12, 0.02), Vector3(0, 0.38, -0.22), Color(1, 1, 1))  # numéro
			_box(spine, Vector3(0.04, 0.1, 0.022), Vector3(0, 0.38, -0.225), top.darkened(0.4))
		_cyl(spine, 0.24, 0.24, 0.05, Vector3(0, -0.04, 0), Color(0.25, 0.18, 0.12), 8, Vector3(1.05, 1, 0.9))  # ceinture
		chest_y = 0.55
	else:
		_cyl(spine, 0.18, 0.22, 0.28, Vector3(0, 0.12, 0), top.lightened(0.06), 8, Vector3(1.0, 1, 0.75))
		_cyl(spine, 0.22, 0.2, 0.2, Vector3(0, 0.34, 0), top.lightened(0.06), 8, Vector3(1.05, 1, 0.78))
		if wife:
			_box(spine, Vector3(0.24, 0.2, 0.02), Vector3(0, 0.3, -0.16), Color(0.97, 0.95, 0.9))
		elif teen:
			# sweat à capuche : poche ventrale + capuche dans le dos
			_box(spine, Vector3(0.22, 0.1, 0.02), Vector3(0, 0.1, -0.17), top.darkened(0.15))
			_sph(spine, 0.14, Vector3(0, 0.42, 0.13), top.darkened(0.1), 7, Vector3(1.1, 0.7, 0.8))
		else:
			# gilet + collier de perles
			for j in 7:
				var a := -1.1 + j * 0.37
				_sph(spine, 0.018, Vector3(sin(a) * 0.12, 0.43 - cos(a) * 0.05, -0.12 + absf(sin(a)) * 0.02), Color(0.97, 0.95, 0.9), 5)
		chest_y = 0.45

	neck = _joint(spine, Vector3(0, chest_y, 0), "neck")
	_cyl(neck, 0.06, 0.055, 0.1, Vector3(0, 0.04, 0), skin, 6)
	head = _joint(neck, Vector3(0, 0.1, 0), "head")
	var hr := 0.19 if daron else 0.17
	_skin_mat = lp_mat(skin)
	_skin_angry = lp_mat(Color(0.98, 0.55, 0.45))
	head_mesh = _sph(head, hr, Vector3(0, hr * 0.9, 0), skin, 10, Vector3(1.0, 1.05, 1.0))
	var hc := hr * 0.9
	# nez
	_sph(head, hr * 0.24, Vector3(0, hc - 0.02, -hr * 0.98), skin.darkened(0.06), 6)
	# oreilles
	for sx in [-1.0, 1.0]:
		_sph(head, hr * 0.2, Vector3(sx * hr * 0.98, hc, 0.0), skin.darkened(0.04), 5, Vector3(0.5, 1, 0.8))
	# yeux
	_pupil_mat = lp_mat(Color(0.08, 0.07, 0.08))
	_pupil_angry = StandardMaterial3D.new()
	_pupil_angry.albedo_color = Color(1.0, 0.12, 0.05)
	_pupil_angry.emission_enabled = true
	_pupil_angry.emission = Color(1.0, 0.05, 0.0)
	_pupil_angry.emission_energy_multiplier = 7.0
	_pupil_angry.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for sx in [-1.0, 1.0]:
		var ex: float = sx * hr * 0.38
		var white := _sph(head, hr * 0.22, Vector3(ex, hc + 0.03, -hr * 0.82), Color(0.98, 0.98, 0.97), 7, Vector3(1, 1.1, 0.6))
		eye_whites.append(white)
		var pup := _sph(head, hr * 0.11, Vector3(ex, hc + 0.03, -hr * 0.93), Color(0.08, 0.07, 0.08), 6, Vector3(1, 1.1, 0.5))
		pup.material_override = _pupil_mat
		pupils.append(pup)
		var brow := Node3D.new()
		brow.position = Vector3(ex, hc + 0.1, -hr * 0.88)
		head.add_child(brow)
		_box(brow, Vector3(hr * 0.42, 0.022, 0.03), Vector3.ZERO, hair.darkened(0.35))
		brow.rotation.z = -sx * 0.15
		brows.append(brow)
		# halo rouge (regard menaçant)
		var g := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.16, 0.16)
		g.mesh = q
		g.material_override = _glow_mat()
		g.position = Vector3(ex, hc + 0.03, -hr * 1.0)
		g.visible = false
		head.add_child(g)
		_glows.append(g)
	mouth = _box(head, Vector3(hr * 0.5, 0.025, 0.03), Vector3(0, hc - 0.09, -hr * 0.9), Color(0.35, 0.06, 0.06))
	teeth = _box(head, Vector3(hr * 0.42, 0.018, 0.032), Vector3(0, hc - 0.083, -hr * 0.92), Color(0.98, 0.97, 0.92))
	teeth.visible = false

	if daron:
		# moustache + casquette de supporter
		_mustache(hr, hc, int(outfit.get("mustache", 0)))
		var capc := top.darkened(0.25)
		_sph(head, hr * 1.08, Vector3(0, hc + 0.075, 0.01), capc, 9, Vector3(1.0, 0.72, 1.0))
		_box(head, Vector3(hr * 1.2, 0.025, hr * 0.85), Vector3(0, hc + 0.07, -hr * 1.1), capc, Vector3(0.12, 0, 0))
		_sph(head, 0.025, Vector3(0, hc + 0.075 + hr * 0.76, 0.01), Color(1, 1, 1), 5)
	elif teen:
		# queue de cheval + mèche
		_sph(head, hr * 1.07, Vector3(0, hc + 0.035, 0.035), hair, 9, Vector3(1.0, 0.95, 1.0))
		_sph(head, hr * 0.38, Vector3(0, hc + 0.02, hr * 1.1), hair, 6, Vector3(0.8, 1.6, 0.8))
		_box(head, Vector3(hr * 1.5, 0.06, 0.05), Vector3(-hr * 0.15, hc + hr * 0.6, -hr * 0.85), hair, Vector3(0.3, 0, 0.25))
	else:
		# cheveux + chignon
		_sph(head, hr * 1.07, Vector3(0, hc + 0.035, 0.035), hair, 9, Vector3(1.0, 0.95, 1.0))
		_sph(head, hr * 0.6, Vector3(0, hc + hr * 0.95, 0.09), hair, 7)
		_box(head, Vector3(hr * 1.6, 0.06, 0.05), Vector3(0, hc + hr * 0.62, -hr * 0.83), hair, Vector3(0.3, 0, 0))
		if wife:
			# boucles d'oreilles + rouge à lèvres
			for sx in [-1.0, 1.0]:
				_sph(head, 0.02, Vector3(sx * hr * 1.0, hc - 0.07, -0.01), Color(0.95, 0.8, 0.3), 5)
			mouth.material_override = lp_mat(Color(0.75, 0.12, 0.2))
		else:
			# lunettes
			for sx in [-1.0, 1.0]:
				var lens := MeshInstance3D.new()
				var tor := TorusMesh.new()
				tor.inner_radius = hr * 0.2
				tor.outer_radius = hr * 0.26
				tor.rings = 8
				tor.ring_segments = 4
				lens.mesh = tor
				lens.material_override = lp_mat(Color(0.2, 0.2, 0.22))
				lens.rotation.x = PI * 0.5
				lens.position = Vector3(sx * hr * 0.38, hc + 0.03, -hr * 0.97)
				head.add_child(lens)

	# bras
	var sh_x := 0.3 if daron else 0.23
	var arm_r := 0.07 if daron else 0.052
	var up_l := 0.3 if daron else 0.27
	var fo_l := 0.27 if daron else 0.25
	var sleeve := top if daron else top.lightened(0.06)
	for i in 2:
		var sx := -sh_x if i == 0 else sh_x
		upper[i] = _joint(spine, Vector3(sx, chest_y - 0.05, 0), "upper%d" % i)
		_sph(upper[i], arm_r * 1.25, Vector3.ZERO, sleeve, 6)
		_cyl(upper[i], arm_r * 0.85, arm_r, up_l, Vector3(0, -up_l * 0.5, 0), skin if daron else sleeve, 6)
		if daron:
			_cyl(upper[i], arm_r * 1.15, arm_r * 1.25, up_l * 0.4, Vector3(0, -up_l * 0.18, 0), sleeve, 6)
		fore[i] = _joint(upper[i], Vector3(0, -up_l, 0), "fore%d" % i)
		_cyl(fore[i], arm_r * 0.7, arm_r * 0.85, fo_l, Vector3(0, -fo_l * 0.5, 0), skin, 6)
		hand[i] = _joint(fore[i], Vector3(0, -fo_l, 0), "hand%d" % i)
		_sph(hand[i], arm_r * 1.05, Vector3(0, -0.04, 0), skin, 6, Vector3(0.9, 1.2, 0.8))
	# accessoire dans la main droite
	if daron:
		var can := _joint(hand[1], Vector3(0, -0.06, -0.06), "can")
		_cyl(can, 0.034, 0.034, 0.12, Vector3.ZERO, Color(0.9, 0.7, 0.15), 8)
		_cyl(can, 0.035, 0.035, 0.045, Vector3.ZERO, Color(0.75, 0.12, 0.1), 8)
	elif wife:
		var pin := _joint(hand[1], Vector3(0, -0.05, 0), "pin")
		_cyl(pin, 0.04, 0.04, 0.38, Vector3.ZERO, Color(0.82, 0.62, 0.38), 8, Vector3.ONE, Vector3(PI * 0.5, 0, 0))
		for sz in [-0.24, 0.24]:
			_cyl(pin, 0.018, 0.018, 0.1, Vector3(0, 0, sz), Color(0.7, 0.5, 0.3), 6, Vector3.ONE, Vector3(PI * 0.5, 0, 0))
	elif teen:
		# smartphone, écran allumé
		var ph := _joint(hand[1], Vector3(0, -0.07, -0.04), "phone")
		_box(ph, Vector3(0.075, 0.15, 0.012), Vector3.ZERO, Color(0.1, 0.1, 0.12), Vector3(-0.6, 0, 0))
		var scr := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.065, 0.13)
		scr.mesh = q
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.6, 0.85, 1.0)
		sm.emission_enabled = true
		sm.emission = Color(0.5, 0.8, 1.0)
		sm.emission_energy_multiplier = 1.5
		scr.material_override = sm
		scr.rotation = Vector3(-0.6 + PI, 0, 0)
		scr.position = Vector3(0, 0, -0.008)
		ph.add_child(scr)
	else:
		var bag := _joint(hand[1], Vector3(0, -0.12, 0), "bag")
		_box(bag, Vector3(0.24, 0.18, 0.08), Vector3(0, -0.04, 0), Color(0.28, 0.16, 0.1))
		_box(bag, Vector3(0.05, 0.03, 0.085), Vector3(0, 0.0, 0), Color(0.9, 0.75, 0.3))

	_face_light = OmniLight3D.new()
	_face_light.light_color = Color(1.0, 0.15, 0.05)
	_face_light.light_energy = 0.0
	_face_light.omni_range = 2.4
	_face_light.position = Vector3(0, hc + 0.03, -hr * 1.6)
	_face_light.shadow_enabled = false
	head.add_child(_face_light)
	if mil:
		spine.rotation.x = -0.12
	_merge_joints()


## Fusionne les formes fixes de chaque articulation (un maillage par couleur) : moins d'appels de dessin.
func _merge_joints() -> void:
	var keep := {}
	for n in pupils:
		keep[n] = true
	for n in eye_whites:
		keep[n] = true
	for n in _glows:
		keep[n] = true
	keep[mouth] = true
	keep[teeth] = true
	keep[head_mesh] = true
	var joints: Array = [hips, spine, neck, head]
	for arr in [thigh, shin, foot, upper, fore, hand]:
		joints.append_array(arr)
	for j in joints:
		for c in j.get_children():
			if c is Node3D and not (c is MeshInstance3D) and not (c is Light3D) and c.get_child_count() > 0 and not joints.has(c) and not brows.has(c):
				HidingSpot._merge_children(c, keep)
		HidingSpot._merge_children(j, keep)


func _mustache(hr: float, hc: float, style: int) -> void:
	var mc := Color(0.28, 0.18, 0.1)
	var y := hc - 0.055
	var z := -hr * 0.93
	match style:
		4:
			return  # rasé de près
		1:
			# guidon : pointes relevées
			_box(head, Vector3(hr * 0.7, 0.035, 0.05), Vector3(0, y, z), mc)
			for sx in [-1.0, 1.0]:
				_box(head, Vector3(hr * 0.3, 0.025, 0.04), Vector3(sx * hr * 0.45, y + 0.025, z + 0.01), mc, Vector3(0, 0, sx * 0.9))
		2:
			# fer à cheval : descend de chaque côté de la bouche
			_box(head, Vector3(hr * 0.75, 0.04, 0.05), Vector3(0, y, z), mc)
			for sx in [-1.0, 1.0]:
				_box(head, Vector3(0.035, 0.1, 0.045), Vector3(sx * hr * 0.36, y - 0.05, z + 0.015), mc)
		3:
			# barbe de supporter
			_box(head, Vector3(hr * 0.75, 0.04, 0.05), Vector3(0, y, z), mc)
			_sph(head, hr * 0.62, Vector3(0, hc - 0.13, -hr * 0.55), mc, 7, Vector3(1.15, 0.8, 0.85))
		_:
			_box(head, Vector3(hr * 0.75, 0.04, 0.05), Vector3(0, y, z), mc)


static var _glow_m: StandardMaterial3D
static func _glow_mat() -> StandardMaterial3D:
	if _glow_m:
		return _glow_m
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.35, 0.2, 1.0))
	g.set_color(1, Color(1.0, 0.0, 0.0, 0.0))
	gt.gradient = g
	var m := StandardMaterial3D.new()
	m.albedo_texture = gt
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.no_depth_test = false
	_glow_m = m
	return m


# ================================================================ expressions

func set_angry(on: bool) -> void:
	if on == angry:
		return
	angry = on
	for p in pupils:
		p.material_override = _pupil_angry if on else _pupil_mat
		p.scale = Vector3(1.5, 1.6, 0.5) if on else Vector3(1, 1.1, 0.5)
	for g in _glows:
		g.visible = on
	head_mesh.material_override = _skin_angry if on else _skin_mat
	teeth.visible = on
	for i in brows.size():
		var sx := -1.0 if i == 0 else 1.0
		brows[i].rotation.z = -sx * (-0.55 if on else 0.15)
		brows[i].position.y += -0.02 if on else 0.02


func head_global() -> Vector3:
	return head.global_position + head.global_transform.basis.y * 0.16


# ================================================================ animation

func _pz(n: Node3D, key: String, rot: Vector3) -> void:
	_pose[key] = [n, rot]


func animate(delta: float) -> void:
	_t += delta
	var hs := speed
	var crouch := mode == "crouch"
	var run := run_override if run_override >= 0.0 else clampf((hs - 2.2) / 1.6, 0.0, 1.0)
	if crouch:
		run = 0.0
	var amp := clampf(hs / 1.3, 0.0, 1.0)
	var step_len := lerpf(0.62, 1.1, run) * (0.7 if crouch else 1.0)
	if hs > 0.05:
		_phase += delta * hs / step_len * PI
	else:
		amp = 0.0
	var s := sin(_phase)
	var c := cos(_phase)
	_pose.clear()

	# --- jambes
	var leg_a := (0.42 + 0.38 * run) * amp
	var knee_k := (0.65 + 0.75 * run) * amp
	for i in 2:
		var sg := 1.0 if i == 0 else -1.0
		var sw := s * sg
		var cw := c * sg
		var th := sw * leg_a
		var kn := -(maxf(0.0, cw) * knee_k + 0.06 * amp)
		if run > 0.3 and sw < 0.0:
			kn -= -sw * 0.5 * run  # talon qui remonte derrière en course
		_pz(thigh[i], "th%d" % i, Vector3(th, 0, 0))
		_pz(shin[i], "sh%d" % i, Vector3(kn, 0, 0))
		_pz(foot[i], "ft%d" % i, Vector3(-(th + kn) * 0.7, 0, 0))

	var hip_y := _hip_h - 0.025 * amp * absf(s) - 0.05 * run * amp + absf(c) * 0.03 * run * amp
	var lean := -(0.04 + 0.28 * run) * amp
	var spine_rot := Vector3(lean + sin(_t * 1.8) * 0.015, -s * 0.16 * amp, 0)
	var hips_rot := Vector3(0, s * 0.12 * amp, s * 0.04 * amp)
	var head_rot := Vector3(-lean * 0.6, s * 0.08 * amp, 0)

	# --- bras
	var arm_a := (0.45 + 0.4 * run) * amp
	var elbow := 0.2 + 0.25 * amp + 1.0 * run * amp
	var up_rot := [Vector3(-s * arm_a, 0, -0.1), Vector3(s * arm_a, 0, 0.1)]
	var fo_rot := [Vector3(elbow + maxf(0.0, -s) * 0.3 * amp, 0, 0), Vector3(elbow + maxf(0.0, s) * 0.3 * amp, 0, 0)]
	if amp < 0.05:
		# respiration / balancement au repos
		var br := sin(_t * 1.8)
		up_rot = [Vector3(br * 0.03, 0, -0.12 - br * 0.02), Vector3(-br * 0.03, 0, 0.12 + br * 0.02)]
		fo_rot = [Vector3(0.18, 0, 0), Vector3(0.18, 0, 0)]
		head_rot = Vector3(sin(_t * 0.7) * 0.04, sin(_t * 0.45) * 0.25, 0)

	match mode:
		"crouch":
			hip_y = _hip_h - 0.38
			for i in 2:
				var sg := 1.0 if i == 0 else -1.0
				_pz(thigh[i], "th%d" % i, Vector3(1.15 + s * sg * 0.35 * amp, 0, -sg * 0.12))
				_pz(shin[i], "sh%d" % i, Vector3(-1.9 + maxf(0.0, c * sg) * -0.3 * amp, 0, 0))
				_pz(foot[i], "ft%d" % i, Vector3(0.75, 0, 0))
			spine_rot.x = -0.45
			head_rot.x = 0.3
			up_rot = [Vector3(0.6 - s * 0.2 * amp, 0, -0.15), Vector3(0.6 + s * 0.2 * amp, 0, 0.15)]
			fo_rot = [Vector3(0.9, 0, 0), Vector3(0.9, 0, 0)]
		"sit":
			hip_y = 0.5
			for i in 2:
				var sg := 1.0 if i == 0 else -1.0
				_pz(thigh[i], "th%d" % i, Vector3(1.5, 0, -sg * 0.08))
				_pz(shin[i], "sh%d" % i, Vector3(-1.45, 0, 0))
				_pz(foot[i], "ft%d" % i, Vector3(0, 0, 0))
			spine_rot = Vector3(0.12 + sin(_t * 1.5) * 0.015, 0, 0)
			up_rot = [Vector3(0.5, 0, -0.2), Vector3(0.9 + sin(_t * 0.8) * 0.05, 0, 0.15)]
			fo_rot = [Vector3(0.6, 0, 0), Vector3(1.2, 0, 0)]
		"search":
			var tt := _t * 11.0
			spine_rot.x = -0.42 + sin(tt * 0.5) * 0.04
			spine_rot.y = sin(_t * 2.0) * 0.15
			head_rot = Vector3(0.35, sin(_t * 2.6) * 0.2, 0)
			up_rot = [Vector3(1.25 + sin(tt) * 0.35, 0, -0.2), Vector3(1.25 - sin(tt) * 0.35, 0, 0.2)]
			fo_rot = [Vector3(0.35 + cos(tt) * 0.3, 0, 0), Vector3(0.35 - cos(tt) * 0.3, 0, 0)]
			if amp < 0.1:
				hip_y = _hip_h - 0.08
				for i in 2:
					_pz(thigh[i], "th%d" % i, Vector3(0.35, 0, 0))
					_pz(shin[i], "sh%d" % i, Vector3(-0.55, 0, 0))
					_pz(foot[i], "ft%d" % i, Vector3(0.2, 0, 0))
		"chase":
			var sh := sin(_t * 15.0)
			up_rot[1] = Vector3(2.7 + sh * 0.35, 0, 0.25)
			fo_rot[1] = Vector3(0.5 + sh * 0.3, 0, 0)
			up_rot[0] = Vector3(1.45 + s * 0.15, 0, -0.1)
			fo_rot[0] = Vector3(0.2, 0, 0)
			spine_rot.x -= 0.1
			head_rot.x = 0.15
		"comfort":
			var tt := _t * 2.4
			spine_rot = Vector3(-bend * 1.4, 0, sin(tt) * 0.05)
			head_rot = Vector3(bend * 0.8, 0, sin(tt) * 0.08)
			up_rot = [Vector3(1.0 + sin(tt) * 0.2, 0, -0.25), Vector3(1.0 - sin(tt) * 0.2, 0, 0.25)]
			fo_rot = [Vector3(0.9, -0.6, 0), Vector3(0.9, 0.6, 0)]
		"phone":
			# ado scotchée à son téléphone (les jambes marchent normalement)
			up_rot = [Vector3(0.55, 0, -0.15), Vector3(0.75, 0, 0.1)]
			fo_rot = [Vector3(1.35, -0.5, 0), Vector3(1.25, 0.3, 0)]
			head_rot.x = 0.4
		"yell":
			# elle crie pour dénoncer
			up_rot = [Vector3(0.3, 0, -0.5), Vector3(2.4 + sin(_t * 14.0) * 0.3, 0, 0.3)]
			fo_rot = [Vector3(0.4, 0, 0), Vector3(0.3, 0, 0)]
			head_rot.x = -0.25
		"scare":
			var j := sin(_t * 40.0) * 0.04
			spine_rot = Vector3(-0.3 + j, 0, j)
			head_rot = Vector3(0.12, j * 2.0, j)
			up_rot = [Vector3(2.6, 0, -0.55), Vector3(2.6, 0, 0.55)]
			fo_rot = [Vector3(0.6, 0, 0), Vector3(0.6, 0, 0)]

	_pz(spine, "sp", spine_rot)
	_pz(hips, "hp", hips_rot)
	_pz(head, "hd", head_rot)
	for i in 2:
		_pz(upper[i], "up%d" % i, up_rot[i])
		_pz(fore[i], "fo%d" % i, fo_rot[i])

	# --- application lissée
	var k := 1.0 - exp(-delta * (22.0 if mode == "scare" else 14.0))
	for key in _pose:
		var n: Node3D = _pose[key][0]
		var r: Vector3 = _pose[key][1]
		n.rotation = n.rotation.lerp(r, k)
	_hips_y = lerpf(_hips_y, hip_y, k)
	hips.position.y = _hips_y

	# bouche
	var mo := 1.0
	if mode == "scare":
		mo = 6.0
	elif mode == "chase" or mode == "yell":
		mo = 3.2 + sin(_t * 12.0) * 0.6
	elif angry:
		mo = 2.0
	mouth.scale.y = lerpf(mouth.scale.y, mo, k)
	if _face_light:
		var target_e := (1.1 + sin(_t * 9.0) * 0.25) if angry else 0.0
		_face_light.light_energy = lerpf(_face_light.light_energy, target_e, k)
	for g in _glows:
		if g.visible:
			var gs := 1.0 + sin(_t * 9.0) * 0.18
			g.scale = Vector3.ONE * gs

	# clignement des yeux
	_blink_t -= delta
	var open := 1.0
	if _blink_t < 0.12:
		open = 0.12
		if _blink_t <= 0.0:
			_blink_t = randf_range(2.5, 5.0)
	if angry or mode == "scare":
		open = 1.0
	for w in eye_whites:
		w.scale.y = 1.1 * open
	for p in pupils:
		p.visible = open > 0.5

	# pas (son + poussière)
	if amp > 0.3 and mode != "sit":
		if signf(s) != signf(_last_s) and _last_s != 0.0:
			var fi := 0 if s > 0.0 else 1
			footstep.emit(foot[fi].global_position, amp * (1.0 + run))
	_last_s = s
