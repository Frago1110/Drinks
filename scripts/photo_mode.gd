extends Node
## Mode photo : fige la partie, caméra libre autour du daron, interface cachée,
## capture d'écran enregistrée dans Images/Le Daron a la Mi-Temps.

var main
var active := false
var cam: Camera3D
var _prev_cam: Camera3D
var _yaw := 0.0
var _pitch := 0.0
var _origin := Vector3.ZERO
var _help: Label
var _layer: CanvasLayer
var _flash: ColorRect
var _hud_was := true
var left_frame := -1
var _stand_in: Node3D

const MAX_DIST := 7.0


func setup(m) -> void:
	main = m
	process_mode = Node.PROCESS_MODE_ALWAYS
	cam = Camera3D.new()
	cam.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(cam)
	_layer = CanvasLayer.new()
	_layer.layer = 20
	_layer.visible = false
	add_child(_layer)
	_help = Label.new()
	_help.add_theme_font_size_override("font_size", 18)
	_help.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_help.add_theme_constant_override("outline_size", 6)
	_help.position = Vector2(20, 16)
	_layer.add_child(_help)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_flash)


func enter() -> void:
	if active:
		return
	active = true
	var pc: Camera3D = main.player.camera
	_prev_cam = get_viewport().get_camera_3d()
	cam.global_transform = pc.global_transform
	cam.fov = pc.fov
	var e := pc.global_transform.basis.get_euler()
	_yaw = e.y
	_pitch = e.x
	_origin = pc.global_position
	cam.make_current()
	# le daron en entier (en jeu on ne voit que son ventre)
	var pl = main.player
	if pl.body:
		pl.body.visible = false
	var Rig = load("res://scripts/character_rig.gd")
	_stand_in = Rig.new()
	main.add_child(_stand_in)
	_stand_in.setup(Rig.K.DARON, Color(0.3, 0.6, 0.85), false, Progress.outfit())
	_stand_in.global_position = pl.global_position
	_stand_in.rotation.y = pl.rotation.y
	_stand_in.mode = "crouch" if pl.crouching else "idle"
	_stand_in.animate(0.5)
	main.level.set_layers(_stand_in, 3)
	get_tree().paused = true
	_hud_was = main.hud.visible
	main.hud.visible = false
	_layer.visible = true
	_help.visible = true
	_help.text = "MODE PHOTO — déplacer : %s %s %s %s · monter/descendre : %s / %s · zoom : molette · PHOTO : clic ou Entrée · cacher l'aide : H · quitter : %s" % [
		Settings.key_name("move_forward"), Settings.key_name("move_left"), Settings.key_name("move_back"), Settings.key_name("move_right"),
		Settings.key_name("sprint"), Settings.key_name("crouch"), Settings.key_name("photo")]
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func leave() -> void:
	if not active:
		return
	active = false
	left_frame = Engine.get_process_frames()
	if _stand_in:
		_stand_in.queue_free()
		_stand_in = null
	if main.player.body:
		main.player.body.visible = true
	_layer.visible = false
	main.hud.visible = _hud_was
	if is_instance_valid(_prev_cam):
		_prev_cam.make_current()
	else:
		main.player.camera.make_current()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if not active:
		return
	var mm := event as InputEventMouseMotion
	if mm:
		_yaw -= mm.relative.x * 0.003 * Settings.sensitivity
		_pitch = clampf(_pitch - mm.relative.y * 0.003 * Settings.sensitivity, -1.5, 1.5)
		get_viewport().set_input_as_handled()
		return
	var mb := event as InputEventMouseButton
	if mb and mb.pressed:
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				cam.fov = clampf(cam.fov - 3.0, 20.0, 100.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				cam.fov = clampf(cam.fov + 3.0, 20.0, 100.0)
			MOUSE_BUTTON_LEFT:
				_shoot()
		get_viewport().set_input_as_handled()
		return
	var k := event as InputEventKey
	if k and k.pressed and not k.echo:
		if k.physical_keycode == KEY_H:
			_help.visible = not _help.visible
		elif k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
			_shoot()
		elif event.is_action("photo") or event.is_action("pause"):
			leave()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not active:
		return
	var dir := Vector3.ZERO
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var b := Basis.from_euler(Vector3(_pitch, _yaw, 0))
	dir += b * Vector3(iv.x, 0, iv.y)
	if Input.is_action_pressed("sprint"):
		dir.y += 1.0
	if Input.is_action_pressed("crouch"):
		dir.y -= 1.0
	var p := cam.global_position + dir * delta * 2.5
	# on reste près du daron
	var off := p - _origin
	if off.length() > MAX_DIST:
		p = _origin + off.normalized() * MAX_DIST
	cam.global_transform = Transform3D(b, p)


func _shoot() -> void:
	_help.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join("Le Daron a la Mi-Temps")
	DirAccess.make_dir_recursive_absolute(dir)
	var t := Time.get_datetime_dict_from_system()
	var path := dir.path_join("daron_%04d-%02d-%02d_%02d-%02d-%02d.png" % [t["year"], t["month"], t["day"], t["hour"], t["minute"], t["second"]])
	img.save_png(path)
	_flash.color.a = 0.8
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.0, 0.4)
	_help.visible = true
	_help.text = "Photo enregistrée : " + path + "   (%s pour quitter)" % Settings.key_name("photo")
