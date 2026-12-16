extends StaticBody3D
## Un meuble que le daron peut fouiller pour trouver une bière.
## Gère aussi les animations de fouille (tremblement, objets qui volent,
## bière qui jaillit, nuage de poussière).

const MU = preload("res://scripts/mesh_util.gd")
const FX = preload("res://scripts/fx.gd")

var room := ""
var display_name: String = "le meuble"
var search_time: float = 1.2
var has_beer: bool = false
var searched: bool = false
## Cachette spéciale : "froid" (frigo, congélateur) ou "chasse" (chasse d'eau)
var special := ""
## La bière en or du round « bière unique »
var golden := false
var size: Vector3 = Vector3.ONE

var vis: Node3D
var _anim_t := 0.0
var _search_timer := 0.0
var _rummage: CPUParticles3D
var _check_mark: MeshInstance3D
var _parts: Array = []  # [{node, prop, closed, open}]

# Cachette où le daron peut se planquer (armoire, placard, sous le lit)
var can_hide := false
var hide_kind := ""
var hide_cam_local := Vector3.ZERO
var hide_exit_local := Vector3.ZERO


func set_hideable(kind: String, cam_local: Vector3, exit_local: Vector3) -> void:
	can_hide = true
	hide_kind = kind
	hide_cam_local = cam_local
	hide_exit_local = exit_local


func hide_label() -> String:
	return "sous " + display_name if hide_kind == "lit" else "dans " + display_name


## Ouvre les portes un instant (le daron entre / sort).
func peek_open(duration: float = 0.55) -> void:
	if hide_kind == "lit" or _parts.is_empty():
		return
	_open_target = 1.0
	get_tree().create_timer(duration).timeout.connect(close_doors)


func open_doors() -> void:
	if hide_kind != "lit":
		_open_target = 1.0


func close_doors() -> void:
	if not searched:
		_open_target = 0.0


func exit_position() -> Vector3:
	return global_transform * hide_exit_local
var _open_t := 0.0
var _open_target := 0.0


## Déclare une partie mobile (porte, tiroir, couvercle...) qui s'ouvre pendant la fouille.
func add_part(node: Node3D, prop: String, open_value: float) -> void:
	_parts.append({"node": node, "prop": prop, "closed": float(node.get_indexed(prop)), "open": open_value})


func _apply_open(t: float) -> void:
	var e := ease(clampf(t, 0.0, 1.0), -2.0)
	for p in _parts:
		var n: Node3D = p["node"]
		n.set_indexed(p["prop"], lerpf(p["closed"], p["open"], e))


func reset_spot() -> void:
	has_beer = false
	golden = false
	searched = false
	_open_t = 0.0
	_open_target = 0.0
	_apply_open(0.0)
	if _check_mark:
		_check_mark.visible = false


func search() -> bool:
	searched = true
	_open_target = 1.0
	var found := has_beer
	has_beer = false
	return found


## Fusionne les formes du meuble : un maillage par matériau pour le corps du meuble,
## et pareil à l'intérieur de chaque porte / tiroir (qui restent mobiles).
func merge_static() -> int:
	var exclude := {}
	for p in _parts:
		exclude[p["node"]] = true
	if _check_mark:
		exclude[_check_mark] = true
	var n := _merge_children(self, exclude)
	for p in _parts:
		var pn: Node3D = p["node"]
		if not (pn is MeshInstance3D):
			n += _merge_children(pn, {})
	return n


static func _merge_children(owner_node: Node3D, exclude: Dictionary) -> int:
	var groups := {}
	for c in owner_node.get_children():
		if not (c is MeshInstance3D) or exclude.has(c):
			continue
		var mi := c as MeshInstance3D
		if mi.get_child_count() > 0 or mi.mesh == null or mi.material_override == null or mi.mesh.get_surface_count() != 1:
			continue
		var key := "%d|%d|%d|%d" % [mi.material_override.get_instance_id(), mi.layers, mi.cast_shadow, 1 if mi.mesh is PrimitiveMesh else 2]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(mi)
	var n := 0
	for key in groups:
		var items: Array = groups[key]
		if items.size() < 2:
			continue
		var st := SurfaceTool.new()
		for mi in items:
			st.append_from(mi.mesh, 0, mi.transform)
		var m := MeshInstance3D.new()
		m.mesh = st.commit()
		m.material_override = items[0].material_override
		m.layers = items[0].layers
		m.cast_shadow = items[0].cast_shadow
		owner_node.add_child(m)
		for mi in items:
			owner_node.remove_child(mi)
			mi.queue_free()
		n += items.size()
	return n


# ---------------------------------------------------------------- animation pendant la fouille

func _ensure_vis() -> void:
	if vis != null:
		return
	vis = Node3D.new()
	var kids := get_children()
	add_child(vis)
	for c in kids:
		if c is CollisionShape3D:
			continue
		remove_child(c)
		vis.add_child(c)


func search_tick(delta: float, progress: float = 0.5) -> void:
	_ensure_vis()
	_search_timer = 0.15
	_anim_t += delta
	_open_target = clampf(progress * 3.0, 0.0, 1.0)
	var k := (0.5 if not _parts.is_empty() else 1.0) / maxf(0.5, size.y)
	vis.rotation.z = sin(_anim_t * 37.0) * 0.035 * k
	vis.rotation.x = cos(_anim_t * 29.0) * 0.025 * k
	vis.position.y = absf(sin(_anim_t * 18.0)) * 0.03
	var sq := sin(_anim_t * 18.0) * 0.025
	vis.scale = Vector3(1.0 + sq, 1.0 - sq, 1.0 + sq)
	if _rummage == null:
		_rummage = _make_rummage_particles()
	if not _rummage.emitting:
		# le meuble secoué recrache sa poussière
		FX.dust_cloud(get_tree().current_scene, global_transform * Vector3(0, size.y * 0.5, size.z * 0.4), clampf(size.x, 0.5, 1.2))
	_rummage.emitting = true


func _process(delta: float) -> void:
	if not _parts.is_empty() and absf(_open_t - _open_target) > 0.001:
		_open_t = move_toward(_open_t, _open_target, delta * 3.0)
		_apply_open(_open_t)
	if vis == null or _search_timer <= 0.0:
		return
	_search_timer -= delta
	if _search_timer <= 0.0:
		if not searched:
			_open_target = 0.0
		if _rummage:
			_rummage.emitting = false
		var tw := create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(vis, "rotation", Vector3.ZERO, 0.5)
		tw.parallel().tween_property(vis, "position", Vector3.ZERO, 0.5)
		tw.parallel().tween_property(vis, "scale", Vector3.ONE, 0.5)


func _make_rummage_particles() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = Vector3(0, size.y + 0.05, size.z * 0.3)
	p.amount = 14
	p.lifetime = 0.7
	p.emitting = false
	p.direction = Vector3(0, 1, 0.4)
	p.spread = 55.0
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 2.8
	p.gravity = Vector3(0, -9.0, 0)
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.015, 0.05)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	bm.material = m
	p.mesh = bm
	var g := Gradient.new()
	g.set_color(0, Color(0.95, 0.95, 0.9))
	g.set_color(1, Color(0.3, 0.45, 0.85))
	g.add_point(0.35, Color(0.9, 0.3, 0.25))
	g.add_point(0.7, Color(0.95, 0.8, 0.3))
	p.color_initial_ramp = g
	add_child(p)
	return p


# ---------------------------------------------------------------- résultats

func play_empty_fx() -> void:
	_ensure_vis()
	var p := CPUParticles3D.new()
	p.position = Vector3(0, size.y * 0.6, size.z * 0.5)
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 18
	p.lifetime = 1.1
	p.direction = Vector3(0, 0.6, 1)
	p.spread = 70.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.2
	p.gravity = Vector3(0, 0.3, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = curve
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	sm.radial_segments = 6
	sm.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.52, 0.48, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = m
	p.mesh = sm
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.6).timeout.connect(p.queue_free)
	# petit "bof" du meuble
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	vis.scale = Vector3(1.04, 0.94, 1.04)
	tw.tween_property(vis, "scale", Vector3.ONE, 0.35)
	_show_check()


func play_found_fx(target: Node3D) -> void:
	_ensure_vis()
	# Le meuble "s'ouvre" d'un coup
	var tw0 := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	vis.scale = Vector3(1.08, 0.9, 1.08)
	tw0.tween_property(vis, "scale", Vector3.ONE, 0.4)

	# La canette jaillit, tourne, brille, puis file dans la main
	var can := Node3D.new()
	get_tree().current_scene.add_child(can)
	var start := global_transform * Vector3(0, size.y * 0.6, size.z * 0.5 + 0.15)
	can.global_position = start
	can.scale = Vector3.ONE * 1.6
	var body_col := Color(1.0, 0.82, 0.2) if golden else (Color(0.75, 0.9, 1.0) if special == "froid" else Color(0.9, 0.7, 0.15))
	var band_col := Color(1.0, 0.95, 0.6) if golden else Color(0.75, 0.12, 0.1)
	var cm := MU.cyl(can, 0.033, 0.12, Vector3.ZERO, body_col, -1.0, 12)
	if golden:
		cm.material_override = MU.mat(body_col, 0.25, 1.2)
	MU.cyl(can, 0.034, 0.045, Vector3.ZERO, band_col, -1.0, 12)
	MU.cyl(can, 0.026, 0.012, Vector3(0, 0.065, 0), Color(0.8, 0.8, 0.82), -1.0, 12)
	if special == "froid":
		FX.frost_burst(can)
	elif special == "chasse":
		FX.splash(get_tree().current_scene, start)
	# mousse qui déborde + jet de mousse à l'ouverture (« pschitt »)
	FX.foam_cap(can, 0.07, 0.034)
	FX.beer_foam(can, Vector3(0, 0.08, 0), 30)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.8, 0.3)
	glow.light_energy = 6.0 if golden else 2.5
	glow.omni_range = 1.5
	can.add_child(glow)
	var sparkle := _sparkles()
	can.add_child(sparkle)
	sparkle.emitting = true

	var peak := start + Vector3(0, 0.7, 0)
	var tw := create_tween()
	tw.tween_property(can, "global_position", peak, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(can, "rotation:y", TAU * 1.5, 0.7)
	tw.tween_callback(func(): FX.beer_foam(can, Vector3(0, 0.08, 0), 18))
	tw.tween_interval(0.25)
	var end_pos := target.global_position if is_instance_valid(target) else peak
	tw.tween_property(can, "global_position", end_pos, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(can, "scale", Vector3.ONE * 0.6, 0.3)
	tw.tween_callback(can.queue_free)
	_show_check()


func _sparkles() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 20
	p.lifetime = 0.6
	p.local_coords = false
	p.spread = 180.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.0
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 0.025
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.85, 0.3)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.8, 0.2)
	m.emission_energy_multiplier = 3.0
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = m
	p.mesh = bm
	return p


func _show_check() -> void:
	# Petite pastille au-dessus du meuble : "déjà fouillé"
	if _check_mark == null:
		_check_mark = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.045
		sm.height = 0.09
		sm.radial_segments = 8
		sm.rings = 4
		_check_mark.mesh = sm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.4, 1.0, 0.5)
		m.emission_enabled = true
		m.emission = Color(0.3, 0.9, 0.4)
		m.emission_energy_multiplier = 1.5
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_check_mark.material_override = m
		_check_mark.position = Vector3(0, size.y + 0.15, 0)
		add_child(_check_mark)
	_check_mark.visible = true
