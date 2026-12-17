extends CanvasLayer

const Icons = preload("res://scripts/icons.gd")
## Menu principal, options (sensibilité, FOV, volume, touches) et menu pause.

signal play_pressed
signal resume_pressed
signal main_menu_pressed
signal retry_pressed
signal mp_launch_pressed
signal replay_pressed

var root: Control
var dim: ColorRect
var main_panel: Control
var options_panel: Control
var pause_panel: Control
var gameover_panel: Control
var _go_title: Label
var _go_cause: Label
var _go_stats: GridContainer
var _go_record: Label

var _from_pause := false
var _rebinding := ""
var _bind_buttons: Dictionary = {}
var _sens_label: Label
var _fov_label: Label
var _vol_label: Label
var _kls_label: Label
var _tps_label: Label
var _theme: Theme
# multijoueur
var multi_panel: Control
var _mp_name: LineEdit
var _mp_port: LineEdit
var _mp_code: LineEdit
var _mp_status: Label
var _mp_setup: Control
var _mp_lobby: Control
var _mp_players: Label
var _mp_plist: VBoxContainer
var _mp_info: Label
var _mp_name_row: Control
var _mp_invite: Label
var _mp_inv_row: Control
var _mp_lan: Label
var _mp_upnp: Label
var _mp_ip_row: Control
var _mp_ip: LineEdit
var _mp_launch: Button
var _mp_wife_btn: Button
## 0 = la femme est jouée par l'ordinateur, sinon id réseau du joueur qui l'incarne
var wife_choice := 0
var _mp_wait: Label
var _mp_leave: Button
var _go_retry: Button
var _go_replay: Button
var _notice: Label
var _pause_info: Label
var _fxl: Label
var _lang_btn: Button
var _vvl: Label
var _aml: Label
var _tsl: Label
var shop_panel: Control
var ach_panel: Control
var _shop_list: VBoxContainer
var _shop_caps: Label
var _shop_cat := "maillot"
var _shop_tabs: Dictionary = {}
var _preview_root: Node3D
var _preview_rig: Node3D
var _main_caps: Label
var _ach_list: VBoxContainer
var _ach_count: Label


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_theme = _make_theme()
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	# le conteneur ne doit pas « manger » la souris pendant le jeu (seuls les panneaux visibles la captent)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme
	add_child(root)
	dim = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.04, 0.03, 0.06, 0.55)
	root.add_child(dim)
	_build_main()
	_build_options()
	_build_pause()
	_build_gameover()
	_build_multi()
	_build_shop()
	_build_achievements()
	hide_all()
	Progress.capsules_changed.connect(func(_t): _refresh_caps())
	Lang.changed.connect(_refresh_caps)
	Lang.changed.connect(_refresh_lang_btn)
	Net.lobby_changed.connect(_refresh_lobby)
	Net.hosted.connect(_on_hosted)
	Net.upnp_finished.connect(_on_upnp_finished)
	Net.joined.connect(_on_joined)
	Net.join_failed.connect(_on_join_failed)


# ---------------------------------------------------------------- thème

func _sb(col: Color, border: Color, radius: int = 14, bw: int = 4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 6
	s.shadow_offset = Vector2(0, 4)
	return s


func _make_theme() -> Theme:
	var t := Theme.new()
	var dark := Color(0.15, 0.1, 0.06)
	t.set_stylebox("normal", "Button", _sb(Color(0.98, 0.78, 0.25), dark))
	t.set_stylebox("hover", "Button", _sb(Color(1.0, 0.87, 0.45), dark))
	t.set_stylebox("pressed", "Button", _sb(Color(0.9, 0.62, 0.15), dark))
	t.set_stylebox("focus", "Button", _sb(Color(1.0, 0.87, 0.45), Color(1, 1, 1), 14, 4))
	t.set_color("font_color", "Button", dark)
	t.set_color("font_hover_color", "Button", dark)
	t.set_color("font_pressed_color", "Button", dark)
	t.set_color("font_focus_color", "Button", dark)
	t.set_font_size("font_size", "Button", 28)
	t.set_stylebox("panel", "PanelContainer", _sb(Color(0.12, 0.1, 0.14, 0.92), Color(0.98, 0.78, 0.25), 20, 4))
	t.set_color("font_color", "Label", Color.WHITE)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.8))
	t.set_constant("outline_size", "Label", 4)
	t.set_font_size("font_size", "Label", 22)
	t.set_font_size("font_size", "CheckBox", 22)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		t.set_stylebox(st, "CheckBox", StyleBoxEmpty.new())
	var cf := StyleBoxFlat.new()
	cf.bg_color = Color(1, 1, 1, 0.08)
	cf.border_color = Color(1.0, 0.85, 0.4)
	cf.set_border_width_all(2)
	cf.set_corner_radius_all(8)
	t.set_stylebox("focus", "CheckBox", cf)
	t.set_stylebox("focus", "HSlider", cf)
	t.set_color("font_hover_color", "CheckBox", Color(1.0, 0.85, 0.4))
	t.set_color("font_pressed_color", "CheckBox", Color.WHITE)
	t.set_color("font_hover_pressed_color", "CheckBox", Color(1.0, 0.85, 0.4))
	t.set_color("font_color", "CheckBox", Color.WHITE)
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(0.98, 0.78, 0.25)
	grab.set_corner_radius_all(6)
	grab.content_margin_top = 6
	grab.content_margin_bottom = 6
	t.set_stylebox("slider", "HSlider", grab)
	var area := StyleBoxFlat.new()
	area.bg_color = Color(1.0, 0.9, 0.6)
	area.set_corner_radius_all(6)
	t.set_stylebox("grabber_area", "HSlider", area)
	t.set_stylebox("grabber_area_highlight", "HSlider", area)
	return t


func _title(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", maxi(6, int(size / 6.0)))
	return l


func _button(text: String, cb: Callable, min_w: float = 340.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 58)
	b.pressed.connect(cb)
	return b


func _center_box() -> VBoxContainer:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	c.add_child(v)
	return v


# ---------------------------------------------------------------- écrans

func _build_main() -> void:
	var v := _center_box()
	main_panel = v.get_parent()
	v.add_child(_title("LE DARON", 96, Color(1.0, 0.82, 0.25)))
	v.add_child(_title("À LA MI-TEMPS", 56, Color(0.45, 0.78, 1.0)))
	var sub := _title("Trouve les bières. Évite ta femme. Retourne au canapé.", 22, Color(0.95, 0.95, 0.95))
	v.add_child(sub)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 24)
	v.add_child(spacer)
	for b in [_button("JOUER (SOLO)", func(): play_pressed.emit()), _button("MULTIJOUEUR", func(): show_multi())]:
		var hb := CenterContainer.new()
		hb.add_child(b)
		v.add_child(hb)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.add_child(_button("BOUTIQUE", func(): show_shop(), 165.0))
	row.add_child(_button("SUCCÈS", func(): show_achievements(), 165.0))
	v.add_child(row)
	for b in [_button("OPTIONS", func(): show_options(false)), _button("QUITTER", func(): Reporter.clean_quit())]:
		var hb := CenterContainer.new()
		hb.add_child(b)
		v.add_child(hb)
	var lrow := CenterContainer.new()
	_lang_btn = _small_button("", _on_lang_pressed, 260.0)
	lrow.add_child(_lang_btn)
	v.add_child(lrow)
	_refresh_lang_btn()
	_main_caps = _title("", 22, Color(1.0, 0.85, 0.4))
	v.add_child(_main_caps)
	_refresh_caps()
	_notice = _title("", 22, Color(1.0, 0.6, 0.45))
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.custom_minimum_size = Vector2(700, 0)
	v.add_child(_notice)


func _build_pause() -> void:
	var v := _center_box()
	pause_panel = v.get_parent()
	v.add_child(_title("PAUSE", 80, Color(1.0, 0.82, 0.25)))
	var hint := _title("Ta femme t'attend. Le match aussi.", 22, Color(0.95, 0.95, 0.95))
	v.add_child(hint)
	for b in [_button("REPRENDRE", func(): resume_pressed.emit()), _button("OPTIONS", func(): show_options(true)), _button("MENU PRINCIPAL", func(): main_menu_pressed.emit()), _button("SIGNALER UN BUG", _on_report_bug), _button("QUITTER LE JEU", func(): Reporter.clean_quit())]:
		var hb := CenterContainer.new()
		hb.add_child(b)
		v.add_child(hb)
	_pause_info = _title("", 16, Color(0.7, 1.0, 0.7))
	_pause_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pause_info.custom_minimum_size = Vector2(700, 0)
	v.add_child(_pause_info)


func _build_gameover() -> void:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	gameover_panel = c
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720, 0)
	var sb := _sb(Color(0.1, 0.04, 0.05, 0.94), Color(0.9, 0.2, 0.15), 22, 5)
	sb.content_margin_left = 40
	sb.content_margin_right = 40
	sb.content_margin_top = 26
	sb.content_margin_bottom = 26
	panel.add_theme_stylebox_override("panel", sb)
	c.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	_go_title = _title("GRILLÉ !", 84, Color(1.0, 0.3, 0.22))
	v.add_child(_go_title)
	_go_cause = _title("", 24, Color(0.95, 0.92, 0.88))
	_go_cause.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_go_cause.custom_minimum_size = Vector2(640, 0)
	v.add_child(_go_cause)
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 10)
	v.add_child(sep)
	var cc := CenterContainer.new()
	v.add_child(cc)
	_go_stats = GridContainer.new()
	_go_stats.columns = 2
	_go_stats.add_theme_constant_override("h_separation", 40)
	_go_stats.add_theme_constant_override("v_separation", 8)
	cc.add_child(_go_stats)
	_go_record = _title("", 30, Color(1.0, 0.85, 0.3))
	v.add_child(_go_record)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	_go_replay = _button("REVOIR", func(): replay_pressed.emit(), 200.0)
	row.add_child(_go_replay)
	_go_retry = _button("REJOUER", func(): retry_pressed.emit(), 220.0)
	row.add_child(_go_retry)
	row.add_child(_button("MENU", func(): main_menu_pressed.emit(), 200.0))
	row.add_child(_button("QUITTER", func(): Reporter.clean_quit(), 200.0))
	v.add_child(row)


## stats : liste de paires [libellé, valeur].
func show_game_over(title: String, cause: String, stats: Array, record_text: String, can_replay: bool = false) -> void:
	hide_all()
	_go_replay.visible = can_replay
	dim.visible = true
	dim.color = Color(0.15, 0.0, 0.0, 0.6)
	gameover_panel.visible = true
	_go_title.text = Lang.t(title)
	_go_cause.text = Lang.t(cause)
	for ch in _go_stats.get_children():
		ch.queue_free()
	for pair in stats:
		var k := Label.new()
		k.text = Lang.t(str(pair[0]))
		k.add_theme_color_override("font_color", Color(0.8, 0.8, 0.85))
		k.add_theme_font_size_override("font_size", 24)
		_go_stats.add_child(k)
		var val := Label.new()
		val.text = str(pair[1])
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
		val.add_theme_font_size_override("font_size", 26)
		_go_stats.add_child(val)
	_go_record.text = Lang.t(record_text)
	_go_record.visible = record_text != ""


func _build_options() -> void:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	options_panel = c
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 640)
	c.add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	panel.add_child(outer)
	outer.add_child(_title("OPTIONS", 52, Color(1.0, 0.82, 0.25)))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(720, 470)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	scroll.add_child(v)

	v.add_child(_cycle_row("Langue", func() -> String: return Lang.lang_name(), func(): Lang.next_lang()))
	v.add_child(_section("Contrôles"))
	_sens_label = _slider_row(v, "Sensibilité souris", 0.2, 3.0, 0.05, Settings.sensitivity, func(val: float):
		Settings.sensitivity = val
		_sens_label.text = "%.2f" % val
		Settings.save_settings())
	_sens_label.text = "%.2f" % Settings.sensitivity
	_kls_label = _slider_row(v, "Caméra au clavier (flèches)", 0.3, 3.0, 0.05, Settings.key_look_speed, func(val: float):
		Settings.key_look_speed = val
		_kls_label.text = "%.2f" % val
		Settings.save_settings())
	_kls_label.text = "%.2f" % Settings.key_look_speed
	_tps_label = _slider_row(v, "Pavé tactile (2 doigts)", 0.2, 3.0, 0.05, Settings.touchpad_sens, func(val: float):
		Settings.touchpad_sens = val
		_tps_label.text = "%.2f" % val
		Settings.save_settings())
	_tps_label.text = "%.2f" % Settings.touchpad_sens
	var inv := CheckBox.new()
	inv.text = "Inverser l'axe vertical de la souris"
	inv.button_pressed = Settings.invert_y
	inv.toggled.connect(func(on: bool):
		Settings.invert_y = on
		Settings.save_settings())
	v.add_child(inv)

	v.add_child(_section("Affichage et son"))
	_fov_label = _slider_row(v, "Champ de vision", 60.0, 100.0, 1.0, Settings.fov, func(val: float):
		Settings.fov = val
		_fov_label.text = "%d°" % int(val)
		Settings.save_settings())
	_fov_label.text = "%d°" % int(Settings.fov)
	_vol_label = _slider_row(v, "Volume", 0.0, 1.0, 0.05, Settings.volume, func(val: float):
		Settings.volume = val
		Settings.apply_audio()
		_vol_label.text = "%d%%" % int(val * 100.0)
		Settings.save_settings())
	_vol_label.text = "%d%%" % int(Settings.volume * 100.0)
	v.add_child(_cycle_row("Images par seconde", func() -> String: return Settings.fps_limit_text(), func():
		var i: int = Settings.FPS_CHOICES.find(Settings.fps_limit)
		Settings.fps_limit = Settings.FPS_CHOICES[(i + 1) % Settings.FPS_CHOICES.size()]
		Settings.apply_video()
		Settings.save_settings()))
	v.add_child(_cycle_row("Qualité graphique", func() -> String: return Settings.QUALITY_NAMES[Settings.quality], func():
		Settings.quality = (Settings.quality + 1) % 3
		Settings.apply_video()
		Settings.save_settings()))
	_fxl = _slider_row(v, "Effets sonores", 0.0, 1.0, 0.05, Settings.sfx_volume, func(val: float):
		Settings.sfx_volume = val
		Settings.apply_audio()
		_fxl.text = "%d%%" % int(val * 100.0)
		Settings.save_settings())
	_fxl.text = "%d%%" % int(Settings.sfx_volume * 100.0)
	_aml = _slider_row(v, "Ambiance (match à la télé)", 0.0, 1.0, 0.05, Settings.ambience_volume, func(val: float):
		Settings.ambience_volume = val
		Settings.apply_audio()
		_aml.text = "%d%%" % int(val * 100.0)
		Settings.save_settings())
	_aml.text = "%d%%" % int(Settings.ambience_volume * 100.0)
	v.add_child(_cycle_row("Chat vocal (en ligne)", func() -> String: return Settings.VOICE_NAMES[Settings.voice_mode] + ("  [%s]" % Settings.key_name("talk") if Settings.voice_mode == 0 else ""), func():
		Settings.voice_mode = (Settings.voice_mode + 1) % 3
		Settings.save_settings()))
	_vvl = _slider_row(v, "Volume des voix", 0.0, 2.0, 0.05, Settings.voice_volume, func(val: float):
		Settings.voice_volume = val
		_vvl.text = "%d%%" % int(val * 100.0)
		Settings.save_settings())
	_vvl.text = "%d%%" % int(Settings.voice_volume * 100.0)
	var rfc := CheckBox.new()
	rfc.text = "Meubles placés au hasard à chaque partie"
	rfc.button_pressed = Settings.random_furniture
	rfc.toggled.connect(_on_access_toggle.bind("random_furniture"))
	v.add_child(rfc)
	var fpsc := CheckBox.new()
	fpsc.text = "Afficher le compteur d'images/s"
	fpsc.button_pressed = Settings.show_fps
	fpsc.toggled.connect(func(on: bool):
		Settings.show_fps = on
		Settings.save_settings())
	v.add_child(fpsc)

	v.add_child(_section("Accessibilité"))
	for opt in [["Désactiver les jumpscares (pas de cri ni de visage en gros plan)", "no_jumpscare"], ["Mode daltonien (couleurs d'alerte bleu / orange / violet)", "colorblind"], ["Sous-titres des répliques", "subtitles"]]:
		var cbx := CheckBox.new()
		cbx.text = opt[0]
		var key: String = opt[1]
		cbx.button_pressed = bool(Settings.get(key))
		cbx.toggled.connect(_on_access_toggle.bind(key))
		v.add_child(cbx)
	_tsl = _slider_row(v, "Taille des textes (bulles, sous-titres)", 0.8, 1.8, 0.1, Settings.text_scale, func(val: float):
		Settings.text_scale = val
		_tsl.text = "x%.1f" % val
		Settings.save_settings())
	_tsl.text = "x%.1f" % Settings.text_scale
	v.add_child(_small_label("Manette : stick gauche pour bouger, stick droit pour regarder, A fouiller, X se cacher, B s'accroupir, gâchette gauche courir, gâchette droite lancer, Y atout, croix haut lampe, croix bas photo, Start pause.", 17, Color(0.75, 0.8, 0.9), 680.0))

	v.add_child(_section("Touches  (clique puis appuie sur une touche)"))
	for a in Settings.ACTIONS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var l := Label.new()
		l.text = Settings.LABELS[a]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var b := Button.new()
		b.custom_minimum_size = Vector2(220, 44)
		b.add_theme_font_size_override("font_size", 22)
		b.pressed.connect(_start_rebind.bind(a))
		row.add_child(b)
		_bind_buttons[a] = b
		v.add_child(row)
	var reset := _button("Réinitialiser les touches", _on_reset_keys, 300.0)
	reset.add_theme_font_size_override("font_size", 20)
	v.add_child(reset)

	var back := _button("RETOUR", _close_options)
	var hb := CenterContainer.new()
	hb.add_child(back)
	outer.add_child(hb)
	_refresh_bindings()


func _on_access_toggle(on: bool, key: String) -> void:
	Settings.set(key, on)
	Settings.save_settings()


func _on_reset_keys() -> void:
	Settings.reset_keys()
	_refresh_bindings()


func _section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_color", Color(0.45, 0.78, 1.0))
	return l


## Ligne « réglage : [valeur] » : un clic passe à la valeur suivante.
func _cycle_row(label: String, get_text: Callable, next: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var b := Button.new()
	b.custom_minimum_size = Vector2(240, 44)
	b.add_theme_font_size_override("font_size", 22)
	b.text = Lang.t(get_text.call())
	b.pressed.connect(func():
		next.call()
		b.text = Lang.t(get_text.call()))
	row.add_child(b)
	return row


func _slider_row(parent: VBoxContainer, label: String, mn: float, mx: float, step: float, value: float, cb: Callable) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(240, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(300, 32)
	s.value_changed.connect(cb)
	row.add_child(s)
	var vl := Label.new()
	vl.custom_minimum_size = Vector2(80, 0)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(vl)
	parent.add_child(row)
	return vl


func _refresh_bindings() -> void:
	for a in _bind_buttons:
		var b: Button = _bind_buttons[a]
		b.text = Settings.key_name(a)


func _start_rebind(action: String) -> void:
	_rebinding = action
	var b: Button = _bind_buttons[action]
	b.text = "... appuie"


func _input(event: InputEvent) -> void:
	if _rebinding != "":
		var k := event as InputEventKey
		if k and k.pressed and not k.echo:
			var code := int(k.physical_keycode)
			if code == 0:
				code = int(k.keycode)
			Settings.set_binding(_rebinding, code)
			_rebinding = ""
			_refresh_bindings()
			get_viewport().set_input_as_handled()
		return
	# Manette : le premier bouton prend le focus, B = retour
	var joy := event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5)
	if joy and is_open():
		if get_viewport().gui_get_focus_owner() == null:
			var pnl := _active_panel()
			if pnl:
				_focus_first(pnl)
				get_viewport().set_input_as_handled()
				return
		var jb := event as InputEventJoypadButton
		if jb and jb.pressed and jb.button_index == JOY_BUTTON_B:
			if options_panel.visible:
				_close_options()
			elif shop_panel.visible or ach_panel.visible or multi_panel.visible:
				show_main()
			elif pause_panel.visible:
				resume_pressed.emit()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("pause"):
		if options_panel.visible:
			_close_options()
			get_viewport().set_input_as_handled()
		elif pause_panel.visible:
			resume_pressed.emit()
			get_viewport().set_input_as_handled()


func _active_panel() -> Control:
	for p in [options_panel, shop_panel, ach_panel, multi_panel, pause_panel, gameover_panel, main_panel]:
		if p and p.visible:
			return p
	return null


func _focus_first(n: Node) -> bool:
	for c in n.get_children():
		if c is BaseButton and c.is_visible_in_tree() and not c.disabled and c.focus_mode != Control.FOCUS_NONE:
			c.grab_focus()
			return true
		if _focus_first(c):
			return true
	return false


## Une manette est-elle branchée ? (on donne alors le focus au premier bouton de chaque écran)
func _pad() -> bool:
	return not Input.get_connected_joypads().is_empty()


# ---------------------------------------------------------------- API

func hide_all() -> void:
	if shop_panel:
		shop_panel.visible = false
		ach_panel.visible = false
		_preview_root.visible = false
	main_panel.visible = false
	multi_panel.visible = false
	options_panel.visible = false
	pause_panel.visible = false
	gameover_panel.visible = false
	dim.visible = false
	_rebinding = ""


func is_open() -> bool:
	return main_panel.visible or options_panel.visible or pause_panel.visible or multi_panel.visible or shop_panel.visible or ach_panel.visible


func show_main() -> void:
	hide_all()
	dim.visible = true
	dim.color = Color(0.04, 0.03, 0.06, 0.45)
	main_panel.visible = true
	if _pad():
		_focus_first.call_deferred(main_panel)


func show_pause() -> void:
	hide_all()
	dim.visible = true
	dim.color = Color(0.04, 0.03, 0.06, 0.65)
	pause_panel.visible = true
	if _pad():
		_focus_first.call_deferred(pause_panel)


func show_options(from_pause: bool) -> void:
	_from_pause = from_pause
	hide_all()
	dim.visible = true
	dim.color = Color(0.04, 0.03, 0.06, 0.7)
	options_panel.visible = true
	_refresh_bindings()


func _close_options() -> void:
	if _from_pause:
		show_pause()
	else:
		show_main()



# ---------------------------------------------------------------- multijoueur

func _small_button(text: String, cb: Callable, w: float = 260.0) -> Button:
	var b := _button(text, cb, w)
	b.custom_minimum_size = Vector2(w, 48)
	b.add_theme_font_size_override("font_size", 21)
	return b


func _line(placeholder: String, w: float) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(w, 48)
	e.add_theme_font_size_override("font_size", 21)
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.07, 0.06, 0.09)
	n.set_corner_radius_all(10)
	n.set_border_width_all(2)
	n.border_color = Color(1, 1, 1, 0.18)
	n.content_margin_left = 14
	n.content_margin_right = 14
	var f := n.duplicate() as StyleBoxFlat
	f.border_color = Color(0.98, 0.78, 0.25)
	e.add_theme_stylebox_override("normal", n)
	e.add_theme_stylebox_override("focus", f)
	e.add_theme_stylebox_override("read_only", n)
	e.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.35))
	e.add_theme_color_override("caret_color", Color(0.98, 0.78, 0.25))
	return e


## Texte simple ; wrap_w > 0 = retour à la ligne dans cette largeur (sinon une seule ligne).
func _small_label(text: String, size: int = 19, col: Color = Color(0.92, 0.92, 0.95), wrap_w: float = 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if wrap_w > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(wrap_w, 0)
	return l


func _icon_rect(name: String, px: int) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Icons.get_icon(name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return t


## Carte (fond un peu plus clair) avec un en-tête icône + titre.
func _card(parent: Control, icon: String, title: String, w: float) -> VBoxContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.05)
	sb.set_corner_radius_all(16)
	sb.set_border_width_all(1)
	sb.border_color = Color(1, 1, 1, 0.1)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 20
	pc.add_theme_stylebox_override("panel", sb)
	pc.custom_minimum_size = Vector2(w, 0)
	parent.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pc.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.add_child(_icon_rect(icon, 40))
	head.add_child(_small_label(title, 26, Color(1.0, 0.82, 0.25)))
	v.add_child(head)
	return v


func _build_multi() -> void:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	multi_panel = c
	var panel := PanelContainer.new()
	var psb := _sb(Color(0.1, 0.085, 0.12, 0.96), Color(0.98, 0.78, 0.25), 22, 4)
	psb.content_margin_left = 34
	psb.content_margin_right = 34
	psb.content_margin_top = 24
	psb.content_margin_bottom = 26
	panel.add_theme_stylebox_override("panel", psb)
	c.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	panel.add_child(v)

	v.add_child(_title("MULTIJOUEUR", 48, Color(1.0, 0.82, 0.25)))
	_mp_info = _small_label("Jusqu'à 4 darons en ligne. Celui qui crée la partie l'héberge sur son PC, ses amis le rejoignent avec son code.", 18, Color(0.8, 0.8, 0.86), 900)
	_mp_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_mp_info)
	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	name_row.add_theme_constant_override("separation", 14)
	name_row.add_child(_small_label("Ton pseudo", 22, Color.WHITE))
	_mp_name = _line("Daron", 320)
	_mp_name.max_length = 16
	_mp_name.text = Settings.player_name
	name_row.add_child(_mp_name)
	v.add_child(name_row)
	_mp_name_row = name_row

	var setup := HBoxContainer.new()
	setup.alignment = BoxContainer.ALIGNMENT_CENTER
	setup.add_theme_constant_override("separation", 24)
	_mp_setup = setup
	v.add_child(setup)
	var host_card := _card(setup, "house", "CRÉER UNE PARTIE", 440)
	host_card.add_child(_small_label("Tu héberges la partie sur ton PC, gratuitement.", 17, Color(0.78, 0.78, 0.84), 390))
	var port_row := HBoxContainer.new()
	port_row.add_theme_constant_override("separation", 12)
	port_row.add_child(_small_label("Port UDP", 19))
	_mp_port = _line("7777", 120)
	_mp_port.text = str(Settings.host_port)
	port_row.add_child(_mp_port)
	host_card.add_child(port_row)
	host_card.add_child(_small_button("CRÉER LA PARTIE", _on_host_pressed, 390))
	var join_card := _card(setup, "team", "REJOINDRE UN AMI", 440)
	join_card.add_child(_small_label("Colle le code d'invitation que ton ami t'a envoyé.", 17, Color(0.78, 0.78, 0.84), 390))
	_mp_code = _line("DARON-XXXXXXXX  ou  ip:port", 390)
	_mp_code.text = Settings.last_code
	join_card.add_child(_mp_code)
	var jrow := HBoxContainer.new()
	jrow.add_theme_constant_override("separation", 12)
	jrow.add_child(_small_button("COLLER", _paste_code, 130))
	jrow.add_child(_small_button("REJOINDRE", _on_join_pressed, 248))
	join_card.add_child(jrow)

	var lobby := HBoxContainer.new()
	lobby.alignment = BoxContainer.ALIGNMENT_CENTER
	lobby.add_theme_constant_override("separation", 24)
	_mp_lobby = lobby
	v.add_child(lobby)
	var pcard := _card(lobby, "team", "DANS LE SALON", 360)
	_mp_plist = VBoxContainer.new()
	_mp_plist.add_theme_constant_override("separation", 8)
	pcard.add_child(_mp_plist)
	_mp_wait = _small_label("En attente que l'hôte lance la partie...", 17, Color(0.75, 0.95, 1.0), 310)
	pcard.add_child(_mp_wait)
	pcard.add_child(_small_label("Qui joue la femme ?", 17, Color(1.0, 0.82, 0.25)))
	_mp_wife_btn = _small_button("L'ordinateur", _cycle_wife, 310)
	pcard.add_child(_mp_wife_btn)
	var icard := _card(lobby, "key", "CODE D'INVITATION", 520)
	_mp_inv_row = icard.get_parent()
	var code_box := PanelContainer.new()
	var cbx := StyleBoxFlat.new()
	cbx.bg_color = Color(0.05, 0.045, 0.07)
	cbx.set_corner_radius_all(12)
	cbx.set_border_width_all(2)
	cbx.border_color = Color(0.98, 0.78, 0.25, 0.6)
	cbx.content_margin_top = 8
	cbx.content_margin_bottom = 8
	code_box.add_theme_stylebox_override("panel", cbx)
	icard.add_child(code_box)
	_mp_invite = _title("", 34, Color(1.0, 0.85, 0.3))
	code_box.add_child(_mp_invite)
	icard.add_child(_small_button("COPIER LE CODE", _copy_code, 470))
	_mp_lan = _small_label("", 15, Color(0.7, 0.7, 0.76), 470)
	icard.add_child(_mp_lan)
	_mp_upnp = _small_label("", 15, Color(0.7, 1.0, 0.7), 470)
	icard.add_child(_mp_upnp)
	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 10)
	_mp_ip = _line("Ton IP publique", 300)
	ip_row.add_child(_mp_ip)
	ip_row.add_child(_small_button("VALIDER", _validate_ip, 160))
	_mp_ip_row = ip_row
	icard.add_child(ip_row)
	_mp_players = _small_label("", 1)
	_mp_players.visible = false

	_mp_status = _small_label("", 18, Color(1.0, 0.75, 0.4), 900)
	_mp_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_mp_status)
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 18)
	_mp_launch = _small_button("LANCER LA PARTIE", func(): mp_launch_pressed.emit(), 300)
	btn_row.add_child(_mp_launch)
	_mp_leave = _small_button("QUITTER LE SALON", _on_leave_pressed, 300)
	btn_row.add_child(_mp_leave)
	btn_row.add_child(_small_button("RETOUR", func(): show_main(), 200))
	v.add_child(btn_row)


func show_multi() -> void:
	hide_all()
	dim.visible = true
	dim.color = Color(0.04, 0.03, 0.06, 0.7)
	multi_panel.visible = true
	_refresh_lobby()


func show_notice(text: String) -> void:
	show_main()
	_notice.text = Lang.t(text)


## En ligne, seul l'hôte peut relancer une partie.
func set_online_client(is_client: bool) -> void:
	_go_retry.visible = not is_client


func _save_name() -> String:
	var n := _mp_name.text.strip_edges()
	if n == "":
		n = "Daron"
	Settings.player_name = n
	return n


func _on_host_pressed() -> void:
	var n := _save_name()
	var p := int(_mp_port.text) if _mp_port.text.is_valid_int() else 7777
	Settings.host_port = p
	Settings.save_settings()
	_mp_status.text = Lang.t("Création de la partie...")
	Net.host(n, p)


func _on_hosted(ok: bool, message: String) -> void:
	_mp_status.text = Lang.t("Partie créée ! Envoie ton code à tes amis." if ok else message)
	_refresh_lobby()


func _on_join_pressed() -> void:
	var n := _save_name()
	Settings.last_code = _mp_code.text.strip_edges()
	Settings.save_settings()
	_mp_status.text = Lang.t("Connexion à l'hôte...")
	Net.join(_mp_code.text, n)


func _on_joined() -> void:
	_mp_status.text = Lang.t("Connecté ! Tu es dans le salon.")
	_refresh_lobby()


func _on_join_failed(reason: String) -> void:
	_mp_status.text = Lang.t(reason)
	_refresh_lobby()


func _on_leave_pressed() -> void:
	var was_host := Net.is_host()
	Net.close()
	_mp_status.text = Lang.t("Partie fermée." if was_host else "Tu as quitté le salon.")
	_refresh_lobby()


func _cycle_wife() -> void:
	var ids: Array = [0]
	for id in Net.player_ids():
		ids.append(id)
	var i := ids.find(wife_choice)
	wife_choice = ids[(i + 1) % ids.size()]
	_refresh_wife_btn()


func _refresh_wife_btn() -> void:
	if not Net.players.has(wife_choice):
		wife_choice = 0
	_mp_wife_btn.text = Lang.t("L'ordinateur") if wife_choice == 0 else Lang.t("%s (contre les darons)" % Net.player_name(wife_choice))


func _refresh_lobby() -> void:
	if multi_panel == null:
		return
	var online := Net.is_online() and not Net.players.is_empty()
	var host := online and Net.is_host()
	_mp_setup.visible = not online
	_mp_name.editable = not online
	_mp_info.visible = not online
	_mp_name_row.visible = not online
	_mp_lobby.visible = online
	_mp_launch.visible = host
	_mp_leave.visible = online
	_mp_leave.text = "FERMER LA PARTIE" if host else "QUITTER LE SALON"
	_mp_wait.visible = online and not host
	_mp_wife_btn.visible = host and Net.players.size() >= 2
	if _mp_wife_btn.visible:
		_refresh_wife_btn()
	if not online:
		return
	for ch in _mp_plist.get_children():
		ch.queue_free()
	var cols: Array[Color] = [Color(0.2, 0.45, 0.85), Color(0.85, 0.3, 0.25), Color(0.3, 0.7, 0.4), Color(0.9, 0.7, 0.2)]
	for id in Net.player_ids():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var dot := ColorRect.new()
		dot.color = cols[int(id) % cols.size()]
		dot.custom_minimum_size = Vector2(14, 14)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dot)
		row.add_child(_small_label(Net.player_name(id), 21, Color.WHITE))
		if id == 1:
			row.add_child(_small_label("hôte", 15, Color(1.0, 0.82, 0.25)))
		if id == Net.my_id():
			row.add_child(_small_label("(toi)", 15, Color(0.7, 0.7, 0.76)))
		_mp_plist.add_child(row)
	for i in range(Net.players.size(), 4):
		_mp_plist.add_child(_small_label("— place libre —", 17, Color(1, 1, 1, 0.3)))
	_mp_inv_row.visible = host
	_mp_lan.visible = host and Net.invite_code != Net.lan_code
	_mp_upnp.visible = host
	if host:
		_mp_invite.text = Net.invite_code
		_mp_lan.text = "Même box / Wi-Fi : %s   ·   port UDP %d" % [Net.lan_code, Net.port]
		_mp_upnp.text = Net.upnp_message
		_mp_upnp.add_theme_color_override("font_color", Color(0.7, 1.0, 0.7) if Net.upnp_ok else Color(1.0, 0.8, 0.5))
		_mp_ip_row.visible = not Net.upnp_ok and not Net.upnp_running
	else:
		_mp_ip_row.visible = false


func _copy_code() -> void:
	DisplayServer.clipboard_set(Net.invite_code)
	_mp_status.text = Lang.t("Code copié ! Envoie-le à tes amis (Discord, SMS...).")


func _paste_code() -> void:
	_mp_code.text = DisplayServer.clipboard_get().strip_edges()


func _validate_ip() -> void:
	if Net.set_public_ip(_mp_ip.text):
		_mp_status.text = Lang.t("Code mis à jour avec ton IP publique.")
	else:
		_mp_status.text = Lang.t("Adresse IPv4 invalide.")


func _on_upnp_finished(_ok: bool, _msg: String) -> void:
	_refresh_lobby()


func _on_report_bug() -> void:
	var path := Reporter.report_bug("Signalé depuis le menu pause")
	DisplayServer.clipboard_set(ProjectSettings.globalize_path(path))
	Reporter.open_folder()
	if _pause_info:
		_pause_info.text = "Rapport créé (chemin copié) : %s" % ProjectSettings.globalize_path(path)


# ---------------------------------------------------------------- boutique

func _on_lang_pressed() -> void:
	Lang.next_lang()
	_refresh_lang_btn()


func _refresh_lang_btn() -> void:
	if _lang_btn:
		_lang_btn.text = ("Language : " if Lang.lang == "en" else "Langue : ") + Lang.lang_name()


func _refresh_caps() -> void:
	var t := "Capsules : %d" % Progress.capsules
	if _main_caps:
		_main_caps.text = Lang.t(t + "   ·   Succès : %d / %d" % [Progress.unlocked.size(), Progress.ACHIEVEMENTS.size()])
	if _shop_caps:
		_shop_caps.text = Lang.t(t)


func _panel_box(w: float, h: float, title: String, col: Color) -> VBoxContainer:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(w, h)
	c.add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	panel.add_child(outer)
	outer.add_child(_title(title, 50, col))
	outer.set_meta("center", c)
	return outer


func _build_shop() -> void:
	var outer := _panel_box(1060, 680, "BOUTIQUE", Color(1.0, 0.82, 0.25))
	shop_panel = outer.get_meta("center")
	_shop_caps = _title("", 24, Color(1.0, 0.85, 0.4))
	outer.add_child(_shop_caps)
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 8)
	outer.add_child(tabs)
	for cat in Progress.CATEGORIES:
		var cid: String = cat[0]
		var b := _small_button(cat[1], _on_shop_tab.bind(cid), 190.0)
		tabs.add_child(b)
		_shop_tabs[cat[0]] = b
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	outer.add_child(body)
	# aperçu du daron qui tourne
	var svc := SubViewportContainer.new()
	svc.custom_minimum_size = Vector2(300, 440)
	svc.stretch = true
	body.add_child(svc)
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.msaa_3d = Viewport.MSAA_4X
	svc.add_child(sv)
	_preview_root = Node3D.new()
	sv.add_child(_preview_root)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.0, 3.5)
	cam.rotation.x = -0.03
	cam.fov = 38.0
	_preview_root.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	sun.light_energy = 1.2
	_preview_root.add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-1.5, 1.5, 2.0)
	fill.light_energy = 0.6
	_preview_root.add_child(fill)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.72, 0.8)
	env.ambient_light_energy = 0.6
	we.environment = env
	_preview_root.add_child(we)
	_rebuild_preview()
	Progress.outfit_changed.connect(_rebuild_preview)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(700, 440)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_shop_list = VBoxContainer.new()
	_shop_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_shop_list)
	var back := _button("RETOUR", func(): show_main())
	var hb := CenterContainer.new()
	hb.add_child(back)
	outer.add_child(hb)


func _rebuild_preview() -> void:
	if _preview_rig and is_instance_valid(_preview_rig):
		_preview_rig.queue_free()
	var Rig = load("res://scripts/character_rig.gd")
	_preview_rig = Rig.new()
	_preview_root.add_child(_preview_rig)
	_preview_rig.setup(Rig.K.DARON, Color(0.3, 0.6, 0.85), false, Progress.outfit())
	_preview_rig.mode = "idle"


func _process(delta: float) -> void:
	if shop_panel and shop_panel.visible and _preview_rig and is_instance_valid(_preview_rig):
		_preview_rig.rotation.y += delta * 0.7
		_preview_rig.animate(delta)


func _on_shop_tab(cid: String) -> void:
	_shop_cat = cid
	_refresh_shop()


func _on_shop_equip(id: String) -> void:
	Progress.equip(id)
	_refresh_shop()


func _on_shop_buy(id: String) -> void:
	if Progress.buy(id):
		_refresh_shop()


func show_shop() -> void:
	hide_all()
	dim.visible = true
	dim.color = Color(0.04, 0.03, 0.06, 0.75)
	shop_panel.visible = true
	_preview_root.visible = true
	_refresh_shop()


func _refresh_shop() -> void:
	_refresh_caps()
	for k in _shop_tabs:
		_shop_tabs[k].modulate = Color(1, 1, 1) if k == _shop_cat else Color(0.65, 0.65, 0.7)
	for c in _shop_list.get_children():
		c.queue_free()
	for id in Progress.SHOP:
		var it: Dictionary = Progress.SHOP[id]
		if it["cat"] != _shop_cat:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		if it.has("color"):
			var sw := ColorRect.new()
			sw.color = it["color"]
			sw.custom_minimum_size = Vector2(34, 34)
			sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(sw)
		else:
			row.add_child(_icon_rect("star" if it["cat"] == "atout" else ("house" if it["cat"] == "carte" else "team"), 34))
		var name_l := _small_label(str(it["name"]), 22)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_l)
		var owned: bool = Progress.owned.has(id)
		var equipped: bool = Progress.equipped.get(it["cat"], "") == id
		var b: Button
		if equipped:
			b = _small_button("Équipé", func(): pass, 200.0)
			b.disabled = true
		elif owned:
			b = _small_button("Équiper", _on_shop_equip.bind(id), 200.0)
		else:
			var price := int(it["price"])
			b = _small_button(Lang.t("Acheter  %d" % price), _on_shop_buy.bind(id), 200.0)
			b.disabled = Progress.capsules < price
		row.add_child(b)
		_shop_list.add_child(row)
	var hint := ""
	match _shop_cat:
		"atout":
			hint = "L'atout de départ est disponible dès le round 1 de chaque partie solo."
		"carte":
			hint = "La carte choisie sert pour les parties solo (la grande maison est faite pour le multijoueur)."
		_:
			hint = "Ta tenue est visible quand tu regardes vers le bas, et par les autres joueurs en ligne."
	_shop_list.add_child(_small_label(hint, 18, Color(0.75, 0.8, 0.9), 680.0))
	_shop_list.add_child(_small_label("Gagne des capsules en finissant des rounds (+ bières trouvées, bonus, succès).", 18, Color(0.75, 0.8, 0.9), 680.0))


# ---------------------------------------------------------------- succès

func _build_achievements() -> void:
	var outer := _panel_box(900, 680, "SUCCÈS", Color(1.0, 0.82, 0.25))
	ach_panel = outer.get_meta("center")
	_ach_count = _title("", 22, Color(0.85, 0.9, 1.0))
	outer.add_child(_ach_count)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(860, 470)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	_ach_list = VBoxContainer.new()
	_ach_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ach_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_ach_list)
	var back := _button("RETOUR", func(): show_main())
	var hb := CenterContainer.new()
	hb.add_child(back)
	outer.add_child(hb)


func show_achievements() -> void:
	hide_all()
	dim.visible = true
	dim.color = Color(0.04, 0.03, 0.06, 0.75)
	ach_panel.visible = true
	for c in _ach_list.get_children():
		c.queue_free()
	_ach_count.text = Lang.t("%d / %d débloqués" % [Progress.unlocked.size(), Progress.ACHIEVEMENTS.size()])
	for id in Progress.ACHIEVEMENTS:
		var a: Array = Progress.ACHIEVEMENTS[id]
		var got: bool = Progress.unlocked.has(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		var ic := _icon_rect("star", 36)
		ic.modulate = Color(1, 1, 1) if got else Color(0.25, 0.25, 0.3, 0.6)
		row.add_child(ic)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 0)
		col.add_child(_small_label(str(a[0]), 22, Color(1.0, 0.85, 0.35) if got else Color(0.75, 0.75, 0.8)))
		col.add_child(_small_label(str(a[1]), 17, Color(0.85, 0.85, 0.9) if got else Color(0.55, 0.55, 0.6)))
		row.add_child(col)
		row.add_child(_small_label(Lang.t(("✔  +%d" if got else "+%d capsules") % int(a[2])), 19, Color(0.5, 1, 0.5) if got else Color(0.6, 0.6, 0.65)))
		_ach_list.add_child(row)
