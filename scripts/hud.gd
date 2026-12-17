extends CanvasLayer

const Icons = preload("res://scripts/icons.gd")
## Interface : chrono, bières, vies, invites, sous-titres et écrans.

var root: Control
var gameplay: Control
var lbl_round: Label
var lbl_lives: Label
var lbl_timer: Label
var lbl_alert: Label
var lbl_beers: Label
var lbl_prompt: Label
var lbl_msg: Label
var lbl_sub: Label
var bar_search: ProgressBar
var bar_stamina: ProgressBar
var bar_noise: ProgressBar
var noise_fill: StyleBoxFlat
var lbl_noise: Label
var lbl_heard: Label
var _heard_t := 0.0
var crosshair: ColorRect
var overlay: ColorRect
var ov_title: Label
var ov_body: Label
var ov_hint: Label

var post_mat: ShaderMaterial
var hide_layer: Control
var hide_rects: Array[ColorRect] = []
var flash: ColorRect
var lbl_obj: Label
var lbl_inv: Label
var lbl_perk: Label
var bar_perk: ProgressBar
var tint: ColorRect
var alert_row: HBoxContainer
var alert_icon: TextureRect
var bar_alert: ProgressBar
var obj_row: HBoxContainer
var obj_icon: TextureRect
var heard_icon: TextureRect
var inv_box: VBoxContainer
var ov_box: VBoxContainer
var ov_chips: HBoxContainer
var ov_lines: VBoxContainer
var ov_keys: Label
var _inv_sig := ""
var tuto_panel: PanelContainer
var tuto_icon: TextureRect
var tuto_step: Label
var tuto_text: Label
var tuto_skip: Label
var _tuto_flash := 0.0
var _msg_timer := 0.0
var _sub_timer := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Vignettage + léger étalonnage chaud, sous toute l'interface
	var post := ColorRect.new()
	post.set_anchors_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float strength = 0.45;
uniform float danger = 0.0;
uniform float pulse = 0.0;
void fragment() {
	vec2 uv = UV - 0.5;
	float d = length(uv * vec2(1.25, 1.0));
	float v = smoothstep(0.35, 0.85, d);
	float r = smoothstep(0.42 - danger * 0.12, 0.95, d) * danger * (0.45 + 0.55 * pulse) * 0.75;
	vec3 col = mix(vec3(0.06, 0.03, 0.0), vec3(0.45, 0.0, 0.0), clamp(r * 2.5, 0.0, 1.0));
	COLOR = vec4(col, clamp(v * strength + r, 0.0, 0.7));
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	post.material = smat
	post_mat = smat
	root.add_child(post)

	# Calque "caché" : on ne voit qu'à travers la fente de la porte / sous le lit
	hide_layer = Control.new()
	hide_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	hide_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide_layer.visible = false
	root.add_child(hide_layer)
	for i in 4:
		var r := ColorRect.new()
		r.color = Color(0.03, 0.02, 0.02, 0.97)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hide_layer.add_child(r)
		hide_rects.append(r)

	gameplay = Control.new()
	gameplay.set_anchors_preset(Control.PRESET_FULL_RECT)
	gameplay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(gameplay)

	# --- haut gauche : round + score (+ équipe en ligne)
	var tl := VBoxContainer.new()
	tl.add_theme_constant_override("separation", 4)
	gameplay.add_child(tl)
	var round_chip := _chip(tl, "house")
	lbl_round = _label(round_chip, 22, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_lives = _label(tl, 16, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_lives.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	tl.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 16)

	# --- haut centre : chrono, puis alerte (œil + jauge)
	var tc := VBoxContainer.new()
	tc.alignment = BoxContainer.ALIGNMENT_BEGIN
	tc.add_theme_constant_override("separation", 6)
	gameplay.add_child(tc)
	var tchip := _chip(tc, "clock")
	tchip.get_parent().size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lbl_timer = _label(tchip, 32, HORIZONTAL_ALIGNMENT_CENTER)
	alert_row = HBoxContainer.new()
	alert_row.alignment = BoxContainer.ALIGNMENT_CENTER
	alert_row.add_theme_constant_override("separation", 8)
	alert_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tc.add_child(alert_row)
	alert_icon = _icon(alert_row, "eye", 30)
	bar_alert = _bar(alert_row, Color(1, 0.8, 0.2))
	bar_alert.custom_minimum_size = Vector2(150, 12)
	bar_alert.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl_alert = _label(alert_row, 20, HORIZONTAL_ALIGNMENT_LEFT)
	alert_row.visible = false
	tc.anchor_left = 0.5
	tc.anchor_right = 0.5
	tc.offset_left = -260
	tc.offset_right = 260
	tc.offset_top = 10

	# --- haut droite : bières, puis objectif bonus
	var tr := VBoxContainer.new()
	tr.add_theme_constant_override("separation", 6)
	tr.alignment = BoxContainer.ALIGNMENT_BEGIN
	gameplay.add_child(tr)
	var bchip := _chip(tr, "beer")
	bchip.get_parent().size_flags_horizontal = Control.SIZE_SHRINK_END
	lbl_beers = _label(bchip, 30, HORIZONTAL_ALIGNMENT_RIGHT)
	obj_row = HBoxContainer.new()
	obj_row.alignment = BoxContainer.ALIGNMENT_END
	obj_row.add_theme_constant_override("separation", 6)
	obj_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.add_child(obj_row)
	obj_icon = _icon(obj_row, "target", 24)
	lbl_obj = _label(obj_row, 17, HORIZONTAL_ALIGNMENT_RIGHT)
	lbl_obj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_obj.custom_minimum_size = Vector2(330, 0)
	tr.anchor_left = 1.0
	tr.anchor_right = 1.0
	tr.offset_left = -420
	tr.offset_right = -16
	tr.offset_top = 10

	crosshair = ColorRect.new()
	crosshair.color = Color(1, 1, 1, 0.85)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gameplay.add_child(crosshair)
	_place(crosshair, 0.5, 0.5, 0.5, 0.5, -3, -3, 3, 3)

	lbl_prompt = _label(gameplay, 22, HORIZONTAL_ALIGNMENT_CENTER)
	_place(lbl_prompt, 0.5, 0.5, 0.5, 0.5, -400, 26, 400, 58)
	bar_search = _bar(gameplay, Color(1.0, 0.8, 0.2))
	_place(bar_search, 0.5, 0.5, 0.5, 0.5, -130, 64, 130, 76)
	bar_search.visible = false

	lbl_msg = _label(gameplay, 26, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(lbl_msg, 0.5, 0.5, 0.5, 0.5, -460, -150, 460, -86)
	lbl_msg.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	# sous-titres : bande centrale, la colonne de gauche (bruit) et de droite (objets) restent libres
	lbl_sub = _label(gameplay, 22, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_sub.add_theme_color_override("font_color", Color(1, 0.92, 0.55))
	_place(lbl_sub, 0.5, 1, 0.5, 1, -330, -120, 330, -60)
	lbl_sub.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

	# --- bas gauche : bruit (haut-parleur + jauge + « entendue ») et souffle
	var bl := VBoxContainer.new()
	bl.add_theme_constant_override("separation", 6)
	gameplay.add_child(bl)
	var nrow := HBoxContainer.new()
	nrow.add_theme_constant_override("separation", 8)
	nrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.add_child(nrow)
	_icon(nrow, "noise", 30)
	var nbox := Control.new()
	nbox.custom_minimum_size = Vector2(220, 18)
	nbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nrow.add_child(nbox)
	bar_noise = _bar(nbox, Color(0.4, 0.9, 0.4))
	bar_noise.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	noise_fill = bar_noise.get_theme_stylebox("fill") as StyleBoxFlat
	for frac in [0.1, 0.38, 0.9]:
		var tick := ColorRect.new()
		tick.color = Color(1, 1, 1, 0.6)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nbox.add_child(tick)
		_place(tick, frac, 0, frac, 1, -1, -2, 1, 2)
	heard_icon = _icon(nrow, "alert", 28)
	heard_icon.modulate.a = 0.0
	lbl_noise = _label(bl, 15, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_noise.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 8)
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.add_child(srow)
	_icon(srow, "wind", 26)
	bar_stamina = _bar(srow, Color(0.4, 0.85, 1.0))
	bar_stamina.custom_minimum_size = Vector2(170, 12)
	bar_stamina.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 18)
	lbl_heard = lbl_noise

	# --- bas droite : objets [G] et atouts [R] sous forme d'icônes
	inv_box = VBoxContainer.new()
	inv_box.alignment = BoxContainer.ALIGNMENT_END
	inv_box.add_theme_constant_override("separation", 6)
	inv_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gameplay.add_child(inv_box)
	inv_box.anchor_left = 1.0
	inv_box.anchor_right = 1.0
	inv_box.anchor_top = 1.0
	inv_box.anchor_bottom = 1.0
	inv_box.offset_left = -420
	inv_box.offset_right = -18
	inv_box.offset_top = -150
	inv_box.offset_bottom = -18
	lbl_inv = _label(inv_box, 1, HORIZONTAL_ALIGNMENT_RIGHT)
	lbl_inv.visible = false

	# --- didacticiel (round 1) : encart sous le chrono
	tuto_panel = PanelContainer.new()
	tuto_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.06, 0.05, 0.09, 0.86)
	tsb.set_corner_radius_all(16)
	tsb.set_border_width_all(3)
	tsb.border_color = Color(0.98, 0.78, 0.25)
	tsb.content_margin_left = 18
	tsb.content_margin_right = 20
	tsb.content_margin_top = 12
	tsb.content_margin_bottom = 12
	tuto_panel.add_theme_stylebox_override("panel", tsb)
	gameplay.add_child(tuto_panel)
	tuto_panel.anchor_left = 0.5
	tuto_panel.anchor_right = 0.5
	tuto_panel.offset_left = -360
	tuto_panel.offset_right = 360
	tuto_panel.offset_top = 100
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 16)
	th.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tuto_panel.add_child(th)
	tuto_icon = _icon(th, "star", 52)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	th.add_child(tv)
	tuto_step = _label(tv, 16, HORIZONTAL_ALIGNMENT_LEFT)
	tuto_step.add_theme_color_override("font_color", Color(1.0, 0.82, 0.25))
	tuto_text = _label(tv, 22, HORIZONTAL_ALIGNMENT_LEFT)
	tuto_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tuto_text.custom_minimum_size = Vector2(600, 0)
	tuto_skip = _label(tv, 14, HORIZONTAL_ALIGNMENT_LEFT)
	tuto_skip.add_theme_color_override("font_color", Color(0.7, 0.7, 0.76))
	tuto_panel.visible = false

	# --- atout actif (au-dessus des sous-titres)
	lbl_perk = _label(gameplay, 20, HORIZONTAL_ALIGNMENT_CENTER)
	_place(lbl_perk, 0.5, 1, 0.5, 1, -300, -176, 300, -150)
	bar_perk = _bar(gameplay, Color(0.55, 0.75, 1.0))
	_place(bar_perk, 0.5, 1, 0.5, 1, -150, -146, 150, -136)
	bar_perk.visible = false
	tint = ColorRect.new()
	tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.color = Color(0.4, 0.6, 1.0, 0.0)
	root.add_child(tint)
	root.move_child(tint, 1)

	# --- écrans (intro, victoire...) : titre, pastilles, lignes avec icônes, touches
	overlay = ColorRect.new()
	overlay.color = Color(0.05, 0.04, 0.08, 0.78)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(overlay)
	var oc := CenterContainer.new()
	oc.set_anchors_preset(Control.PRESET_FULL_RECT)
	oc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(oc)
	ov_box = VBoxContainer.new()
	ov_box.add_theme_constant_override("separation", 14)
	ov_box.custom_minimum_size = Vector2(980, 0)
	ov_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oc.add_child(ov_box)
	ov_title = _label(ov_box, 60, HORIZONTAL_ALIGNMENT_CENTER)
	ov_title.add_theme_color_override("font_color", Color(1, 0.82, 0.25))
	ov_chips = HBoxContainer.new()
	ov_chips.alignment = BoxContainer.ALIGNMENT_CENTER
	ov_chips.add_theme_constant_override("separation", 18)
	ov_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov_box.add_child(ov_chips)
	ov_lines = VBoxContainer.new()
	ov_lines.add_theme_constant_override("separation", 8)
	ov_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov_box.add_child(ov_lines)
	ov_body = _label(ov_box, 20, HORIZONTAL_ALIGNMENT_CENTER)
	ov_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ov_keys = _label(ov_box, 15, HORIZONTAL_ALIGNMENT_CENTER)
	ov_keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ov_keys.add_theme_color_override("font_color", Color(0.75, 0.75, 0.8))
	ov_hint = _label(ov_box, 24, HORIZONTAL_ALIGNMENT_CENTER)
	ov_hint.add_theme_color_override("font_color", Color(0.75, 0.95, 1.0))

	flash = ColorRect.new()
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.color = Color(0.8, 0.0, 0.0, 0.0)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash)

	set_gameplay_visible(false)


func _label(parent: Control, size: int, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", maxi(4, int(size / 5.0)))
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## Pastille arrondie (fond sombre) contenant une icône ; renvoie le conteneur où mettre le texte.
func _chip(parent: Control, icon: String) -> HBoxContainer:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.04, 0.07, 0.62)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 12
	sb.content_margin_right = 16
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	pc.add_theme_stylebox_override("panel", sb)
	parent.add_child(pc)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(h)
	if icon != "":
		_icon(h, icon, 34)
	return h


func _icon(parent: Control, name: String, px: int) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Icons.get_icon(name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t


func _bar(parent: Control, fill: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.min_value = 0.0
	b.max_value = 1.0
	b.step = 0.001
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.02, 0.03, 0.6)
	bg.set_corner_radius_all(4)
	bg.set_border_width_all(1)
	bg.border_color = Color(1, 1, 1, 0.25)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	fg.set_corner_radius_all(4)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	return b


func _place(c: Control, al: float, at: float, ar: float, ab: float, l: float, t: float, r: float, b: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b


var _talk_label: Label


func set_talking(on: bool) -> void:
	if _talk_label == null:
		if not on:
			return
		_talk_label = Label.new()
		_talk_label.text = "● MICRO"
		_talk_label.add_theme_font_size_override("font_size", 18)
		_talk_label.add_theme_color_override("font_color", Color(0.5, 1.0, 0.6))
		_talk_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		_talk_label.add_theme_constant_override("outline_size", 5)
		_talk_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		_talk_label.offset_left = 20
		_talk_label.offset_top = -150
		_talk_label.offset_bottom = -126
		_talk_label.offset_right = 200
		root.add_child(_talk_label)
	_talk_label.visible = on


var _fps_label: Label
var _fps_acc := 0.0
var _fps_frames := 0
var _fps_worst := 0.0


func _update_fps(delta: float) -> void:
	if not Settings.show_fps:
		if _fps_label:
			_fps_label.visible = false
		return
	if _fps_label == null:
		_fps_label = Label.new()
		_fps_label.add_theme_font_size_override("font_size", 16)
		_fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		_fps_label.add_theme_constant_override("outline_size", 5)
		_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fps_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_fps_label.offset_left = -190
		_fps_label.offset_top = -28
		_fps_label.offset_right = -10
		_fps_label.offset_bottom = -6
		_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		root.add_child(_fps_label)
	_fps_label.visible = true
	_fps_acc += delta
	_fps_frames += 1
	_fps_worst = maxf(_fps_worst, delta)
	if _fps_acc >= 0.5:
		var fps := _fps_frames / _fps_acc
		var low := 1.0 / maxf(_fps_worst, 0.0001)
		_fps_label.text = "%d FPS  (min %d)" % [roundi(fps), roundi(low)]
		_fps_label.add_theme_color_override("font_color", Color(0.5, 1, 0.5) if low >= 170.0 else (Color(1, 0.85, 0.3) if low >= 100.0 else Color(1, 0.4, 0.35)))
		_fps_acc = 0.0
		_fps_frames = 0
		_fps_worst = 0.0


func _process(delta: float) -> void:
	_update_fps(delta)
	if _heard_t > 0.0:
		_heard_t -= delta
		heard_icon.modulate.a = 0.4 + 0.6 * absf(sin(_heard_t * 10.0))
	else:
		heard_icon.modulate.a = 0.0
	if _msg_timer > 0.0:
		_msg_timer -= delta
		lbl_msg.modulate.a = clampf(_msg_timer, 0.0, 1.0)
	if _sub_timer > 0.0:
		_sub_timer -= delta
		lbl_sub.modulate.a = clampf(_sub_timer * 2.0, 0.0, 1.0)


# ---------------------------------------------------------------- API

func set_gameplay_visible(v: bool) -> void:
	gameplay.visible = v


func set_danger(level: float, pulse: float) -> void:
	post_mat.set_shader_parameter("danger", clampf(level, 0.0, 1.0))
	post_mat.set_shader_parameter("pulse", clampf(pulse, 0.0, 1.0))


## kind : "" (rien), "armoire" (fente verticale) ou "lit" (vue rasante sous le lit).
func set_hide_overlay(kind: String) -> void:
	hide_layer.visible = kind != ""
	if kind == "armoire":
		_place(hide_rects[0], 0, 0, 0.44, 1, 0, 0, 0, 0)
		_place(hide_rects[1], 0.56, 0, 1, 1, 0, 0, 0, 0)
		_place(hide_rects[2], 0.44, 0, 0.56, 0.06, 0, 0, 0, 0)
		_place(hide_rects[3], 0.44, 0.94, 0.56, 1, 0, 0, 0, 0)
	elif kind == "lit":
		_place(hide_rects[0], 0, 0, 1, 0.42, 0, 0, 0, 0)
		_place(hide_rects[1], 0, 0.42, 0.06, 1, 0, 0, 0, 0)
		_place(hide_rects[2], 0.94, 0.42, 1, 1, 0, 0, 0, 0)
		_place(hide_rects[3], 0, 0.97, 1, 1, 0, 0, 0, 0)


func red_flash() -> void:
	flash.color.a = 0.75
	var tw := create_tween()
	tw.tween_property(flash, "color:a", 0.0, 1.2)


func set_round(r: int, score: int) -> void:
	lbl_round.text = Lang.t("Round %d   ·   %d pts" % [r, score])


func set_lives(_n: int) -> void:
	lbl_lives.text = ""


## v : 0..1 (part du bruit max) ; heard : une femme est à portée d'oreille.
func set_noise(v: float, heard: bool) -> void:
	bar_noise.value = v
	var col := Color(0.4, 0.9, 0.4).lerp(Color(1.0, 0.85, 0.2), clampf(v * 2.5, 0.0, 1.0))
	if v > 0.45:
		col = col.lerp(Color(1.0, 0.25, 0.2), clampf((v - 0.45) * 2.0, 0.0, 1.0))
	noise_fill.bg_color = col
	var txt := "Silencieux"
	if v > 0.7:
		txt = "TRÈS BRUYANT"
	elif v > 0.3:
		txt = "Bruyant"
	elif v > 0.05:
		txt = "Discret"
	if heard:
		_heard_t = 1.2
	lbl_noise.text = ("Bruit : %s   —   ELLE T'A ENTENDU !" % txt) if _heard_t > 0.0 else ("Bruit : " + txt)
	lbl_noise.add_theme_color_override("font_color", Color(1, 0.45, 0.4) if _heard_t > 0.0 else Color(0.85, 0.85, 0.85))


func set_timer(sec: float) -> void:
	var t := maxi(0, int(ceil(sec)))
	lbl_timer.text = "%d:%02d" % [int(t / 60.0), t % 60]
	lbl_timer.add_theme_color_override("font_color", Color(1, 0.35, 0.3) if sec < 20.0 else Color.WHITE)


func set_beers(found: int, total: int) -> void:
	if found >= total:
		lbl_beers.text = "%d/%d  AU CANAPÉ !" % [found, total]
		lbl_beers.add_theme_color_override("font_color", Color(0.5, 1, 0.5))
	else:
		lbl_beers.text = "%d / %d" % [found, total]
		lbl_beers.add_theme_color_override("font_color", Color(1, 0.85, 0.3))


func set_prompt(text: String, progress: float) -> void:
	text = Lang.t(text)
	lbl_prompt.text = text
	bar_search.visible = progress > 0.0
	bar_search.value = progress


func set_stamina(v: float, exhausted: bool) -> void:
	bar_stamina.value = v
	bar_stamina.modulate = Color(1, 0.5, 0.5) if exhausted else Color.WHITE


func set_alert(suspicion: float, chasing: bool) -> void:
	alert_row.visible = chasing or suspicion > 0.05
	var cb := Settings.colorblind
	if chasing:
		lbl_alert.text = "COURS !"
		bar_alert.value = 1.0
		var cc := Color(0.95, 0.3, 1.0) if cb else Color(1, 0.25, 0.2)
		bar_alert.modulate = cc
		lbl_alert.add_theme_color_override("font_color", cc)
		alert_icon.modulate = cc
	else:
		lbl_alert.text = "Elle se doute..." if suspicion > 0.5 else "Hmm ?"
		bar_alert.value = suspicion
		var c := (Color(0.45, 0.8, 1.0).lerp(Color(1, 0.65, 0.1), suspicion)) if cb else Color(1, 1, 0.4).lerp(Color(1, 0.55, 0.1), suspicion)
		bar_alert.modulate = c
		lbl_alert.add_theme_color_override("font_color", c)
		alert_icon.modulate = Color.WHITE


func flash_msg(text: String, color: Color = Color.WHITE, duration: float = 2.5) -> void:
	text = Lang.t(text)
	lbl_msg.text = text
	lbl_msg.add_theme_color_override("font_color", color)
	lbl_msg.modulate.a = 1.0
	_msg_timer = duration


func subtitle(text: String) -> void:
	if not Settings.subtitles:
		return
	lbl_sub.add_theme_font_size_override("font_size", int(22 * Settings.text_scale))
	lbl_sub.text = Lang.t(text)
	lbl_sub.modulate.a = 1.0
	_sub_timer = 3.0


func show_overlay(title: String, body: String, hint: String) -> void:
	show_screen(title, [], [], body, "", hint)


## Écran structuré : pastilles [icône, texte], lignes [icône, texte, couleur], texte libre, touches, consigne.
func show_screen(title: String, chips: Array, lines: Array, body: String, keys: String, hint: String) -> void:
	overlay.visible = true
	ov_title.text = Lang.t(title)
	for c in ov_chips.get_children():
		c.queue_free()
	for c in ov_lines.get_children():
		c.queue_free()
	for ch in chips:
		var h := _chip(ov_chips, str(ch[0]))
		_label(h, 24, HORIZONTAL_ALIGNMENT_LEFT).text = Lang.t(str(ch[1]))
	ov_chips.visible = not chips.is_empty()
	for ln in lines:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ov_lines.add_child(row)
		_icon(row, str(ln[0]), 30)
		var l := _label(row, 20, HORIZONTAL_ALIGNMENT_LEFT)
		l.text = Lang.t(str(ln[1]))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if ln.size() > 2:
			l.add_theme_color_override("font_color", ln[2])
	ov_lines.visible = not lines.is_empty()
	ov_body.text = Lang.t(body)
	ov_body.visible = body != ""
	ov_keys.text = Lang.t(keys)
	ov_keys.visible = keys != ""
	ov_hint.text = Lang.t(hint)


func hide_overlay() -> void:
	overlay.visible = false



func set_objective(text: String, done: bool) -> void:
	obj_row.visible = text != ""
	lbl_obj.text = Lang.t(text)
	lbl_obj.add_theme_color_override("font_color", Color(0.55, 1.0, 0.6) if done else Color(0.85, 0.9, 1.0))


func set_inventory(text: String) -> void:
	lbl_inv.text = text


## Objets (réveil, pétard, radio) et atouts sous forme d'icônes, avec la touche à utiliser.
func set_items(items: Array, perks: Array, item_key: String, perk_key: String, perk_secs: int) -> void:
	var sig := "%s|%s|%s|%s|%d" % [items, perks, item_key, perk_key, perk_secs]
	if sig == _inv_sig:
		return
	_inv_sig = sig
	for c in inv_box.get_children():
		if c != lbl_inv:
			c.queue_free()
	if not items.is_empty():
		var h := _chip(inv_box, "")
		h.get_parent().size_flags_horizontal = Control.SIZE_SHRINK_END
		_label(h, 18, HORIZONTAL_ALIGNMENT_LEFT).text = "[%s]" % item_key
		for k in items:
			_icon(h, str(k), 30)
	if not perks.is_empty():
		var h2 := _chip(inv_box, "")
		h2.get_parent().size_flags_horizontal = Control.SIZE_SHRINK_END
		_label(h2, 18, HORIZONTAL_ALIGNMENT_LEFT).text = "[%s]" % perk_key
		for p in perks:
			var st := _icon(h2, "star", 26)
			st.modulate = p[1]
			_label(h2, 16, HORIZONTAL_ALIGNMENT_LEFT).text = str(p[0])
		_label(h2, 14, HORIZONTAL_ALIGNMENT_LEFT).text = "(%d s)" % perk_secs


## Atout actif : nom + temps restant (frac 0..1). name vide = aucun.
func set_perk(name: String, frac: float, color: Color) -> void:
	lbl_perk.text = name
	lbl_perk.add_theme_color_override("font_color", color)
	bar_perk.visible = name != ""
	bar_perk.value = clampf(frac, 0.0, 1.0)
	bar_perk.modulate = color
	tint.color = Color(color.r, color.g, color.b, 0.09 if name != "" else 0.0)



## Didacticiel : affiche une étape (icône, n° d'étape, consigne).
func show_tutorial(icon: String, step: int, total: int, text: String, skip_hint: String) -> void:
	tuto_panel.visible = true
	tuto_icon.texture = Icons.get_icon(icon)
	tuto_step.text = Lang.t("DIDACTICIEL — étape %d / %d" % [step, total])
	tuto_text.text = Lang.t(text)
	tuto_skip.text = Lang.t(skip_hint)
	tuto_panel.modulate = Color(1.4, 1.4, 1.2)
	var tw := create_tween()
	tw.tween_property(tuto_panel, "modulate", Color.WHITE, 0.5)


func hide_tutorial() -> void:
	tuto_panel.visible = false


# ---------------------------------------------------------------- notifications (succès, capsules)

var _toasts: Array = []


func toast(icon: String, title: String, text: String) -> void:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.07, 0.12, 0.92)
	sb.set_corner_radius_all(14)
	sb.set_border_width_all(2)
	sb.border_color = Color(1.0, 0.8, 0.3)
	sb.content_margin_left = 14
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	pc.add_child(hb)
	_icon(hb, icon, 42)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	hb.add_child(v)
	var t := Label.new()
	t.text = Lang.t(title)
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	v.add_child(t)
	var d := Label.new()
	d.text = Lang.t(text)
	d.add_theme_font_size_override("font_size", 16)
	d.add_theme_color_override("font_color", Color(0.9, 0.9, 0.95))
	v.add_child(d)
	root.add_child(pc)
	pc.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pc.position = Vector2(get_viewport().get_visible_rect().size.x + 20, 150 + _toasts.size() * 82)
	_toasts.append(pc)
	var target_x := get_viewport().get_visible_rect().size.x - 430
	var tw := pc.create_tween()
	tw.tween_property(pc, "position:x", target_x, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(3.5)
	tw.tween_property(pc, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func():
		_toasts.erase(pc)
		pc.queue_free())
