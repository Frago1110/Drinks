extends RefCounted
## Petits utilitaires pour construire des formes low-poly colorées.

static var _mats: Dictionary = {}
static var _styles: Dictionary = {}
static var _tex_cache: Dictionary = {}


## Associe une couleur à un style de matière (plaster, wood, fabric, metal).
## Toute boîte créée ensuite avec cette couleur reçoit la texture correspondante.
static func register_style(color: Color, style: String) -> void:
	_styles[color.to_html()] = style


static func noise_tex(kind: String, normal: bool) -> NoiseTexture2D:
	var key := kind + ("_n" if normal else "_a")
	if _tex_cache.has(key):
		return _tex_cache[key]
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = 7
	var lo := 0.82
	var bump := 2.0
	match kind:
		"plaster":
			n.frequency = 0.14
			n.fractal_octaves = 3
			lo = 0.95
			bump = 1.0
		"wood":
			n.frequency = 0.01
			n.fractal_octaves = 3
			n.domain_warp_enabled = true
			n.domain_warp_amplitude = 40.0
			lo = 0.72
			bump = 1.2
		"fabric":
			n.noise_type = FastNoiseLite.TYPE_CELLULAR
			n.frequency = 0.18
			lo = 0.85
			bump = 3.5
		"metal":
			n.frequency = 0.08
			lo = 0.93
			bump = 0.6
		_:
			n.frequency = 0.05
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.noise = n
	if normal:
		t.as_normal_map = true
		t.bump_strength = bump
	else:
		var g := Gradient.new()
		g.set_color(0, Color(lo, lo, lo))
		g.set_color(1, Color(1, 1, 1))
		t.color_ramp = g
	_tex_cache[key] = t
	return t


static func _apply_style(m: StandardMaterial3D, style: String) -> void:
	m.albedo_texture = noise_tex(style, false)
	m.normal_enabled = true
	m.normal_texture = noise_tex(style, true)
	m.uv1_triplanar = true
	match style:
		"plaster":
			m.uv1_scale = Vector3(0.5, 0.5, 0.5)
			m.normal_scale = 0.25
			m.roughness = 0.95
		"wood":
			m.uv1_scale = Vector3(0.25, 2.5, 0.25)
			m.normal_scale = 0.35
			m.roughness = 0.7
		"fabric":
			m.uv1_scale = Vector3(1.5, 1.5, 1.5)
			m.normal_scale = 0.6
			m.roughness = 1.0
		"metal":
			m.uv1_scale = Vector3(1, 1, 1)
			m.normal_scale = 0.2
			m.roughness = 0.35
			m.metallic = 0.6


static func mat(color: Color, rough: float = 0.85, emission: float = 0.0) -> StandardMaterial3D:
	var key: String = "%s|%.2f|%.2f" % [color.to_html(), rough, emission]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	var style: String = _styles.get(color.to_html(), "")
	if style != "" and emission <= 0.0:
		_apply_style(m, style)
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	_mats[key] = m
	return m


static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rough: float = 0.85) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _add(parent, bm, pos, mat(color, rough))


static var _rbox_cache: Dictionary = {}


## Boîte aux arêtes arrondies (look "jouet" à la Schedule I).
static func rounded_box_mesh(size: Vector3, radius: float, seg: int = 3) -> ArrayMesh:
	var r := minf(radius, minf(size.x, minf(size.y, size.z)) * 0.5 - 0.0005)
	var key := "%.3f|%.3f|%.3f|%.3f|%d" % [size.x, size.y, size.z, r, seg]
	if _rbox_cache.has(key):
		return _rbox_cache[key]
	var a := size * 0.5 - Vector3(r, r, r)
	var lats: Array[float] = []
	var ys: Array[float] = []
	for j in seg + 1:
		lats.append(PI * 0.5 - PI * 0.5 * j / seg)
		ys.append(1.0)
	for j in seg + 1:
		lats.append(-PI * 0.5 * j / seg)
		ys.append(-1.0)
	var lons: Array[float] = []
	var xs: Array[float] = []
	var zs: Array[float] = []
	var qx: Array[float] = [1.0, -1.0, -1.0, 1.0]
	var qz: Array[float] = [1.0, 1.0, -1.0, -1.0]
	for q in 4:
		for i in seg + 1:
			lons.append(q * PI * 0.5 + PI * 0.5 * i / seg)
			xs.append(qx[q])
			zs.append(qz[q])
	var rows := lats.size()
	var cols := lons.size()
	var pts: Array[Vector3] = []
	var nrm: Array[Vector3] = []
	for li in rows:
		for k in cols:
			var la := lats[li]
			var lo := lons[k]
			var n := Vector3(cos(la) * cos(lo), sin(la), cos(la) * sin(lo))
			pts.append(n * r + Vector3(xs[k] * a.x, ys[li] * a.y, zs[k] * a.z))
			nrm.append(n)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for li in rows - 1:
		for k in cols:
			var k2 := (k + 1) % cols
			var i00 := li * cols + k
			var i01 := li * cols + k2
			var i10 := (li + 1) * cols + k
			var i11 := (li + 1) * cols + k2
			for idx in [i00, i11, i01, i00, i10, i11]:
				st.set_normal(nrm[idx])
				st.add_vertex(pts[idx])
	var s1 := seg + 1
	var top: Array[int] = [0, s1, 2 * s1, 3 * s1]
	for idx in [top[0], top[1], top[2], top[0], top[2], top[3]]:
		st.set_normal(Vector3.UP)
		st.add_vertex(pts[idx])
	var base := (rows - 1) * cols
	for idx in [base + top[0], base + top[2], base + top[1], base + top[0], base + top[3], base + top[2]]:
		st.set_normal(Vector3.DOWN)
		st.add_vertex(pts[idx])
	var mesh := st.commit()
	_rbox_cache[key] = mesh
	return mesh


static var _vessel_cache: Dictionary = {}


static func _rrect(hx: float, hz: float, r: float, seg: int) -> PackedVector2Array:
	var rr := minf(r, minf(hx, hz))
	var pts := PackedVector2Array()
	var centers: Array[Vector2] = [Vector2(hx - rr, hz - rr), Vector2(-hx + rr, hz - rr), Vector2(-hx + rr, -hz + rr), Vector2(hx - rr, -hz + rr)]
	for q in 4:
		for i in seg + 1:
			var a := q * PI * 0.5 + PI * 0.5 * i / seg
			pts.append(centers[q] + Vector2(cos(a), sin(a)) * rr)
	return pts


static func _ring(profile: PackedVector2Array, scale: float, y: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p in profile:
		out.append(Vector3(p.x * scale, y, p.y * scale))
	return out


static func _ring_normals(ring: Array[Vector3], inward: bool, up: float) -> Array[Vector3]:
	var n := ring.size()
	var out: Array[Vector3] = []
	for i in n:
		var t := ring[(i + 1) % n] - ring[(i - 1 + n) % n]
		var nn := Vector3(t.z, 0, -t.x)
		if nn.length() < 0.00001:
			nn = Vector3(ring[i].x, 0, ring[i].z)
		nn = nn.normalized()
		if nn.dot(Vector3(ring[i].x, 0, ring[i].z)) < 0.0:
			nn = -nn
		if inward:
			nn = -nn
		out.append((nn + Vector3(0, up, 0)).normalized())
	return out


static func _tri(st: SurfaceTool, a: Vector3, an: Vector3, b: Vector3, bn: Vector3, c: Vector3, cn: Vector3, ref: Vector3) -> void:
	# Godot : faces avant dans le sens horaire -> cross(b-a, c-a) doit être opposé à la normale
	if (b - a).cross(c - a).dot(ref) > 0.0:
		var tp := b
		b = c
		c = tp
		var tn := bn
		bn = cn
		cn = tn
	st.set_normal(an)
	st.add_vertex(a)
	st.set_normal(bn)
	st.add_vertex(b)
	st.set_normal(cn)
	st.add_vertex(c)


static func _strip(st: SurfaceTool, a: Array[Vector3], an: Array[Vector3], b: Array[Vector3], bn: Array[Vector3]) -> void:
	var n := a.size()
	for i in n:
		var j := (i + 1) % n
		var ref := an[i] + bn[j]
		_tri(st, a[i], an[i], b[i], bn[i], b[j], bn[j], ref)
		_tri(st, a[i], an[i], b[j], bn[j], a[j], an[j], ref)


static func _fan(st: SurfaceTool, ring: Array[Vector3], center: Vector3, n: Vector3) -> void:
	var k := ring.size()
	for i in k:
		_tri(st, center, n, ring[i], n, ring[(i + 1) % k], n, n)


## Récipient creux arrondi (baignoire, cuvette, vasque, évier).
## sx/sz = taille extérieure en haut, h = hauteur, wall = épaisseur du bord,
## depth = profondeur intérieure, r = rayon des coins (r >= moitié = ovale).
static func vessel_mesh(sx: float, sz: float, h: float, wall: float, depth: float, r: float, outer_bottom: float = 1.0, inner_bottom: float = 0.8, seg: int = 8) -> ArrayMesh:
	var key := "%.3f|%.3f|%.3f|%.3f|%.3f|%.3f|%.2f|%.2f" % [sx, sz, h, wall, depth, r, outer_bottom, inner_bottom]
	if _vessel_cache.has(key):
		return _vessel_cache[key]
	var outer := _rrect(sx * 0.5, sz * 0.5, r, seg)
	var inner := _rrect(sx * 0.5 - wall, sz * 0.5 - wall, maxf(0.005, r - wall), seg)
	var yf := h - depth
	var ob := _ring(outer, outer_bottom, 0.0)
	var ot := _ring(outer, 1.0, h)
	var lip := _ring(outer, 1.0, h - 0.015)
	var it := _ring(inner, 1.0, h)
	var im := _ring(inner, lerpf(1.0, inner_bottom, 0.45), yf + depth * 0.35)
	var ib := _ring(inner, lerpf(1.0, inner_bottom, 0.85), yf + depth * 0.06)
	var iff := _ring(inner, inner_bottom, yf)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_strip(st, ob, _ring_normals(ob, false, 0.15), lip, _ring_normals(lip, false, 0.0))
	_strip(st, lip, _ring_normals(lip, false, 0.6), ot, _ring_normals(ot, false, 1.5))
	var up_n: Array[Vector3] = []
	for i in ot.size():
		up_n.append(Vector3.UP)
	_strip(st, ot, up_n, it, up_n)
	_strip(st, it, _ring_normals(it, true, 0.1), im, _ring_normals(im, true, 0.35))
	_strip(st, im, _ring_normals(im, true, 0.35), ib, _ring_normals(ib, true, 1.2))
	_strip(st, ib, _ring_normals(ib, true, 1.2), iff, _ring_normals(iff, true, 4.0))
	_fan(st, iff, Vector3(0, yf, 0), Vector3.UP)
	_fan(st, ob, Vector3.ZERO, Vector3.DOWN)
	var mesh := st.commit()
	_vessel_cache[key] = mesh
	return mesh


static func vessel(parent: Node3D, pos: Vector3, color: Color, sx: float, sz: float, h: float, wall: float, depth: float, r: float, outer_bottom: float = 1.0, inner_bottom: float = 0.8) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.18
	m.metallic_specular = 0.7
	return _add(parent, vessel_mesh(sx, sz, h, wall, depth, r, outer_bottom, inner_bottom), pos, m)


## Boîte arrondie (rayon automatique si radius < 0).
static func rbox(parent: Node3D, size: Vector3, pos: Vector3, color: Color, radius: float = -1.0) -> MeshInstance3D:
	var mn := minf(size.x, minf(size.y, size.z))
	var r := radius if radius >= 0.0 else clampf(mn * 0.2, 0.004, 0.04)
	if mn < 0.012 or r <= 0.002:
		return box(parent, size, pos, color)
	return _add(parent, rounded_box_mesh(size, r), pos, mat(color))


static func cyl(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color, top_radius: float = -1.0, sides: int = 10) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius if top_radius < 0.0 else top_radius
	cm.height = height
	cm.radial_segments = sides
	cm.rings = 1
	return _add(parent, cm, pos, mat(color))


static func sphere(parent: Node3D, radius: float, pos: Vector3, color: Color, segs: int = 10) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = segs
	sm.rings = maxi(3, int(segs / 2.0))
	return _add(parent, sm, pos, mat(color))


static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


static func collider_box(body: CollisionObject3D, size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	body.add_child(cs)
