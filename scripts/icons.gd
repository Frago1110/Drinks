extends RefCounted
## Icônes de l'interface dessinées par code (aucun fichier image) : bière, chrono, œil, bruit...
## Dessinées en 4x puis réduites pour avoir des bords lisses. Mises en cache.

const S := 192          # taille de travail
const OUT := 48         # taille finale

static var _cache: Dictionary = {}


static func get_icon(name: String) -> Texture2D:
	if _cache.has(name):
		return _cache[name]
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	match name:
		"beer": _beer(img)
		"clock": _clock(img)
		"eye": _eye(img)
		"noise": _speaker(img)
		"alert": _alert(img)
		"wind": _wind(img)
		"star": _star(img, Color(1.0, 0.85, 0.25))
		"target": _target(img)
		"reveil": _reveil(img)
		"petard": _petard(img)
		"radio": _radio(img)
		"wife": _wife(img)
		"key": _key(img)
		"house": _house(img)
		"team": _team(img)
		_: _circle(img, 96, 96, 60, Color.WHITE)
	img.resize(OUT, OUT, Image.INTERPOLATE_LANCZOS)
	var tex := ImageTexture.create_from_image(img)
	_cache[name] = tex
	return tex


# ---------------------------------------------------------------- primitives

static func _blend(img: Image, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= S or y >= S:
		return
	if c.a >= 0.999:
		img.set_pixel(x, y, c)
	else:
		img.set_pixel(x, y, img.get_pixel(x, y).blend(c))


static func _rect(img: Image, x0: float, y0: float, x1: float, y1: float, c: Color) -> void:
	if c.a >= 0.999:
		img.fill_rect(Rect2i(int(x0), int(y0), int(x1 - x0), int(y1 - y0)), c)
		return
	for y in range(int(y0), int(y1)):
		for x in range(int(x0), int(x1)):
			_blend(img, x, y, c)


static func _rrect(img: Image, x0: float, y0: float, x1: float, y1: float, r: float, c: Color) -> void:
	for y in range(int(y0), int(y1)):
		for x in range(int(x0), int(x1)):
			var dx := maxf(maxf(x0 + r - x, x - (x1 - r)), 0.0)
			var dy := maxf(maxf(y0 + r - y, y - (y1 - r)), 0.0)
			if dx * dx + dy * dy <= r * r:
				_blend(img, x, y, c)


static func _circle(img: Image, cx: float, cy: float, r: float, c: Color) -> void:
	for y in range(int(cy - r) - 1, int(cy + r) + 2):
		for x in range(int(cx - r) - 1, int(cx + r) + 2):
			if (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r:
				_blend(img, x, y, c)


static func _ring(img: Image, cx: float, cy: float, r: float, w: float, c: Color, a0: float = -PI, a1: float = PI) -> void:
	for y in range(int(cy - r - w), int(cy + r + w) + 1):
		for x in range(int(cx - r - w), int(cx + r + w) + 1):
			var d := sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy))
			if absf(d - r) <= w * 0.5:
				var a := atan2(y - cy, x - cx)
				if a >= a0 and a <= a1:
					_blend(img, x, y, c)


static func _line(img: Image, ax: float, ay: float, bx: float, by: float, w: float, c: Color) -> void:
	var a := Vector2(ax, ay)
	var b := Vector2(bx, by)
	var x0 := int(minf(ax, bx) - w)
	var x1 := int(maxf(ax, bx) + w)
	var y0 := int(minf(ay, by) - w)
	var y1 := int(maxf(ay, by) + w)
	var ab := b - a
	var l2 := maxf(ab.length_squared(), 0.0001)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2(x, y)
			var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
			if p.distance_to(a + ab * t) <= w * 0.5:
				_blend(img, x, y, c)


static func _poly(img: Image, pts: PackedVector2Array, c: Color) -> void:
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	for y in range(int(r.position.y), int(r.end.y) + 1):
		for x in range(int(r.position.x), int(r.end.x) + 1):
			if Geometry2D.is_point_in_polygon(Vector2(x, y), pts):
				_blend(img, x, y, c)


# ---------------------------------------------------------------- icônes

const OUTLINE := Color(0.08, 0.06, 0.05)


static func _beer(img: Image) -> void:
	_rrect(img, 50, 30, 142, 172, 22, OUTLINE)
	_rrect(img, 60, 40, 132, 162, 16, Color(1.0, 0.78, 0.15))
	_rect(img, 60, 78, 132, 118, Color(0.85, 0.15, 0.12))
	_rrect(img, 66, 30, 126, 46, 6, Color(0.82, 0.84, 0.88))
	_rect(img, 74, 52, 84, 150, Color(1, 1, 1, 0.35))


static func _clock(img: Image) -> void:
	_circle(img, 96, 100, 74, OUTLINE)
	_circle(img, 96, 100, 62, Color(0.97, 0.97, 0.95))
	_line(img, 96, 100, 96, 58, 12, OUTLINE)
	_line(img, 96, 100, 128, 118, 10, Color(0.85, 0.2, 0.15))
	_circle(img, 96, 100, 9, OUTLINE)
	_rrect(img, 80, 12, 112, 30, 6, OUTLINE)


static func _eye(img: Image) -> void:
	var pts := PackedVector2Array()
	for i in 33:
		var t := i / 32.0
		pts.append(Vector2(14 + 164 * t, 96 - sin(t * PI) * 62))
	for i in range(31, 0, -1):
		var t := i / 32.0
		pts.append(Vector2(14 + 164 * t, 96 + sin(t * PI) * 62))
	_poly(img, pts, OUTLINE)
	var inner := PackedVector2Array()
	for p in pts:
		inner.append(Vector2(96, 96) + (p - Vector2(96, 96)) * 0.86)
	_poly(img, inner, Color(0.97, 0.97, 0.95))
	_circle(img, 96, 96, 38, Color(0.55, 0.3, 0.15))
	_circle(img, 96, 96, 18, OUTLINE)
	_circle(img, 108, 84, 8, Color.WHITE)


static func _speaker(img: Image) -> void:
	_rrect(img, 24, 70, 70, 122, 8, Color.WHITE)
	_poly(img, PackedVector2Array([Vector2(62, 74), Vector2(112, 34), Vector2(112, 158), Vector2(62, 118)]), Color.WHITE)
	_ring(img, 112, 96, 34, 12, Color.WHITE, -0.9, 0.9)
	_ring(img, 112, 96, 62, 12, Color.WHITE, -0.9, 0.9)


static func _alert(img: Image) -> void:
	_circle(img, 96, 96, 84, Color(0.95, 0.2, 0.15))
	_rrect(img, 84, 36, 108, 118, 10, Color.WHITE)
	_circle(img, 96, 146, 14, Color.WHITE)


static func _wind(img: Image) -> void:
	var c := Color.WHITE
	_line(img, 20, 70, 130, 70, 16, c)
	_ring(img, 130, 50, 20, 16, c, -PI, PI * 0.5)
	_line(img, 20, 108, 160, 108, 16, c)
	_line(img, 20, 146, 110, 146, 16, c)
	_ring(img, 110, 166, 20, 16, c, -PI * 0.5, PI)


static func _star(img: Image, c: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + i * PI / 5.0
		var r := 88.0 if i % 2 == 0 else 38.0
		pts.append(Vector2(96 + cos(a) * r, 102 + sin(a) * r))
	_poly(img, pts, c)


static func _target(img: Image) -> void:
	_circle(img, 96, 96, 82, Color(0.9, 0.2, 0.2))
	_circle(img, 96, 96, 60, Color.WHITE)
	_circle(img, 96, 96, 40, Color(0.9, 0.2, 0.2))
	_circle(img, 96, 96, 18, Color.WHITE)


static func _reveil(img: Image) -> void:
	_circle(img, 58, 42, 24, Color(0.95, 0.78, 0.3))
	_circle(img, 134, 42, 24, Color(0.95, 0.78, 0.3))
	_line(img, 60, 160, 44, 182, 12, OUTLINE)
	_line(img, 132, 160, 148, 182, 12, OUTLINE)
	_circle(img, 96, 106, 70, Color(0.85, 0.15, 0.15))
	_circle(img, 96, 106, 54, Color(0.97, 0.97, 0.92))
	_line(img, 96, 106, 96, 70, 10, OUTLINE)
	_line(img, 96, 106, 122, 120, 9, OUTLINE)


static func _petard(img: Image) -> void:
	for i in 3:
		_rrect(img, 46 + i * 34, 60, 76 + i * 34, 178, 10, Color(0.88, 0.12, 0.1))
	_rect(img, 46, 100, 144, 122, Color(0.95, 0.85, 0.2))
	_line(img, 96, 60, 110, 20, 8, OUTLINE)
	_circle(img, 112, 16, 12, Color(1.0, 0.6, 0.1))


static func _radio(img: Image) -> void:
	_line(img, 136, 62, 170, 10, 8, Color(0.8, 0.8, 0.82))
	_rrect(img, 16, 58, 176, 170, 18, Color(0.25, 0.45, 0.78))
	_circle(img, 66, 114, 36, Color(0.8, 0.8, 0.82))
	_circle(img, 66, 114, 16, Color(0.3, 0.3, 0.32))
	_rrect(img, 112, 84, 160, 112, 6, Color(0.95, 0.88, 0.5))
	_circle(img, 136, 140, 12, Color(0.9, 0.9, 0.9))


static func _wife(img: Image) -> void:
	_circle(img, 96, 52, 30, Color(0.98, 0.8, 0.65))
	_circle(img, 96, 40, 32, Color(0.35, 0.2, 0.12))
	_circle(img, 96, 58, 26, Color(0.98, 0.8, 0.65))
	_poly(img, PackedVector2Array([Vector2(96, 86), Vector2(150, 180), Vector2(42, 180)]), Color(0.85, 0.15, 0.2))
	_line(img, 150, 100, 180, 60, 12, Color(0.75, 0.55, 0.3))


static func _key(img: Image) -> void:
	var c := Color(1.0, 0.82, 0.3)
	_ring(img, 58, 96, 34, 22, c)
	_line(img, 90, 96, 176, 96, 22, c)
	_line(img, 150, 96, 150, 132, 18, c)
	_line(img, 172, 96, 172, 124, 18, c)


static func _house(img: Image) -> void:
	_poly(img, PackedVector2Array([Vector2(96, 18), Vector2(182, 92), Vector2(10, 92)]), Color(0.85, 0.3, 0.2))
	_rect(img, 34, 90, 158, 176, Color(0.97, 0.92, 0.8))
	_rect(img, 80, 120, 112, 176, Color(0.5, 0.32, 0.2))


static func _team(img: Image) -> void:
	for i in 3:
		var x := 44.0 + i * 52.0
		var col: Color = [Color(0.3, 0.55, 0.95), Color(0.9, 0.35, 0.3), Color(0.35, 0.8, 0.45)][i]
		_circle(img, x, 70, 24, Color(0.98, 0.8, 0.65))
		_rrect(img, x - 30, 100, x + 30, 176, 20, col)
