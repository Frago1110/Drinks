extends RefCounted
## Petits effets visuels : poussière de pas, mousse de bière, poussière en suspension.

static var _dust_mat: StandardMaterial3D
static var _foam_mat: StandardMaterial3D
static var _mote_mat: StandardMaterial3D
static var _puff_mesh: Mesh
static var _fade: Curve
static var _grow: Curve


static func _sphere(r: float, segs: int) -> Mesh:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = segs
	sm.rings = maxi(2, segs / 2)
	return sm


static func _init_mats() -> void:
	if _dust_mat:
		return
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.vertex_color_use_as_albedo = true
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_foam_mat = StandardMaterial3D.new()
	_foam_mat.vertex_color_use_as_albedo = true
	_foam_mat.roughness = 0.35
	_foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mote_mat = StandardMaterial3D.new()
	_mote_mat.vertex_color_use_as_albedo = true
	_mote_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mote_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mote_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_puff_mesh = _sphere(0.07, 6)
	_grow = Curve.new()
	_grow.add_point(Vector2(0, 0.35))
	_grow.add_point(Vector2(0.35, 1.0))
	_grow.add_point(Vector2(1, 1.3))
	_fade = Curve.new()
	_fade.add_point(Vector2(0, 1.0))
	_fade.add_point(Vector2(0.7, 0.8))
	_fade.add_point(Vector2(1, 0.0))


static func _ramp(a: Color, b: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	return g


static func _one_shot(parent: Node, p: CPUParticles3D, pos: Vector3, life: float) -> void:
	parent.add_child(p)
	p.global_position = pos
	p.one_shot = true
	p.emitting = true
	p.finished.connect(p.queue_free)


## Petit nuage de poussière au sol (pas de course, arrivée brutale...).
static func dust_puff(parent: Node, pos: Vector3, strength: float = 1.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	_init_mats()
	var p := CPUParticles3D.new()
	p.amount = int(clampf(5.0 * strength, 3.0, 12.0))
	p.lifetime = 0.75
	p.explosiveness = 0.95
	p.local_coords = false
	p.direction = Vector3(0, 0.3, 0)
	p.spread = 180.0
	p.flatness = 0.7
	p.initial_velocity_min = 0.25 * strength
	p.initial_velocity_max = 0.6 * strength
	p.gravity = Vector3(0, 0.15, 0)
	p.damping_min = 1.5
	p.damping_max = 2.5
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.1 + strength * 0.3
	p.scale_amount_curve = _grow
	p.mesh = _puff_mesh
	p.material_override = _dust_mat
	p.color_ramp = _ramp(Color(0.78, 0.72, 0.62, 0.45), Color(0.7, 0.66, 0.6, 0.0))
	_one_shot(parent, p, pos + Vector3(0, 0.05, 0), p.lifetime)


## Grosse bouffée de poussière (meuble secoué, porte claquée).
static func dust_cloud(parent: Node, pos: Vector3, size: float = 1.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	_init_mats()
	var p := CPUParticles3D.new()
	p.amount = 16
	p.lifetime = 1.4
	p.explosiveness = 0.8
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.4, 0.2, 0.3) * size
	p.direction = Vector3(0, 1, 0)
	p.spread = 80.0
	p.initial_velocity_min = 0.15
	p.initial_velocity_max = 0.5
	p.gravity = Vector3(0, 0.08, 0)
	p.damping_min = 0.6
	p.damping_max = 1.2
	p.scale_amount_min = 0.8 * size
	p.scale_amount_max = 1.8 * size
	p.scale_amount_curve = _grow
	p.mesh = _puff_mesh
	p.material_override = _dust_mat
	p.color_ramp = _ramp(Color(0.75, 0.7, 0.62, 0.35), Color(0.7, 0.66, 0.6, 0.0))
	_one_shot(parent, p, pos, p.lifetime)


## Mousse de bière qui jaillit (canette ouverte / bière trouvée).
static func beer_foam(parent: Node3D, local_pos: Vector3 = Vector3.ZERO, amount: int = 26) -> CPUParticles3D:
	_init_mats()
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.9
	p.explosiveness = 0.55
	p.local_coords = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 22.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.6
	p.gravity = Vector3(0, -6.5, 0)
	p.scale_amount_min = 0.35
	p.scale_amount_max = 0.9
	p.scale_amount_curve = _fade
	p.mesh = _sphere(0.035, 6)
	p.material_override = _foam_mat
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.98, 0.92, 0.95))
	g.set_color(1, Color(1.0, 0.95, 0.85, 0.0))
	p.color_ramp = g
	var gi := Gradient.new()
	gi.set_color(0, Color(1, 1, 1))
	gi.set_color(1, Color(1.0, 0.8, 0.35))
	gi.add_point(0.75, Color(1.0, 0.97, 0.9))
	p.color_initial_ramp = gi
	p.position = local_pos
	parent.add_child(p)
	p.one_shot = true
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


## Chapeau de mousse qui déborde sur une canette (visuel permanent).
static func foam_cap(parent: Node3D, top_y: float, r: float) -> Node3D:
	var n := Node3D.new()
	n.position.y = top_y
	parent.add_child(n)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.98, 0.92)
	m.roughness = 0.4
	for i in 5:
		var a := TAU * i / 5.0
		var mi := MeshInstance3D.new()
		mi.mesh = _sphere(r * (0.5 + 0.15 * (i % 2)), 6)
		mi.material_override = m
		mi.position = Vector3(cos(a) * r * 0.45, r * 0.15, sin(a) * r * 0.45)
		n.add_child(mi)
	var top := MeshInstance3D.new()
	top.mesh = _sphere(r * 0.6, 6)
	top.material_override = m
	top.position.y = r * 0.4
	n.add_child(top)
	return n


## Poussière en suspension qui flotte doucement dans une pièce (simulée par la carte graphique).
static var _mote_pm: ParticleProcessMaterial
static var _mote_mesh: QuadMesh

static func ambient_motes(parent: Node3D, rect: Rect2, base_y: float, height: float) -> GPUParticles3D:
	_init_mats()
	if _mote_pm == null:
		_mote_pm = ParticleProcessMaterial.new()
		_mote_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		_mote_pm.direction = Vector3(0, 1, 0)
		_mote_pm.spread = 180.0
		_mote_pm.initial_velocity_min = 0.01
		_mote_pm.initial_velocity_max = 0.06
		_mote_pm.gravity = Vector3(0, -0.004, 0)
		_mote_pm.scale_min = 0.5
		_mote_pm.scale_max = 1.2
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.9, 0.7, 0.0))
		g.set_color(1, Color(1.0, 0.9, 0.7, 0.0))
		g.add_point(0.3, Color(1.0, 0.88, 0.65, 0.35))
		g.add_point(0.7, Color(1.0, 0.88, 0.65, 0.3))
		var gt := GradientTexture1D.new()
		gt.gradient = g
		_mote_pm.color_ramp = gt
		_mote_mesh = QuadMesh.new()
		_mote_mesh.size = Vector2(0.018, 0.018)
		_mote_mesh.material = _mote_mat
	var p := GPUParticles3D.new()
	var pm := _mote_pm.duplicate() as ParticleProcessMaterial
	pm.emission_box_extents = Vector3(rect.size.x * 0.45, height * 0.4, rect.size.y * 0.45)
	p.process_material = pm
	p.draw_pass_1 = _mote_mesh
	p.amount = int(clampf(rect.size.x * rect.size.y * 0.9, 12.0, 60.0))
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-rect.size.x * 0.5, -height * 0.5, -rect.size.y * 0.5), Vector3(rect.size.x, height, rect.size.y))
	p.position = Vector3(rect.get_center().x, base_y + height * 0.5, rect.get_center().y)
	parent.add_child(p)
	p.emitting = true
	return p


static func _burst(parent: Node3D, pos: Vector3, amount: int, col_a: Color, col_b: Color, vel: Vector2, grav: float, size: float, life: float, local := true) -> CPUParticles3D:
	_init_mats()
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.85
	p.local_coords = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 70.0
	p.initial_velocity_min = vel.x
	p.initial_velocity_max = vel.y
	p.gravity = Vector3(0, grav, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	p.scale_amount_curve = _fade
	p.mesh = _sphere(size, 5)
	p.material_override = _foam_mat
	var g := Gradient.new()
	g.set_color(0, col_a)
	g.set_color(1, col_b)
	p.color_ramp = g
	parent.add_child(p)
	if local:
		p.position = pos
	else:
		p.global_position = pos
	p.one_shot = true
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


## Givre et éclats de glace (bière glacée).
static func frost_burst(can: Node3D) -> void:
	_burst(can, Vector3.ZERO, 28, Color(0.85, 0.95, 1.0, 0.95), Color(0.6, 0.85, 1.0, 0.0), Vector2(0.6, 1.6), -2.0, 0.02, 0.9)


## Éclaboussures d'eau (chasse d'eau).
static func splash(parent: Node, pos: Vector3) -> void:
	if parent == null:
		return
	_burst(parent, pos, 30, Color(0.55, 0.8, 1.0, 0.85), Color(0.4, 0.7, 1.0, 0.0), Vector2(1.2, 2.4), -9.0, 0.025, 0.8, false)
