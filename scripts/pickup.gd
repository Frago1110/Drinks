extends StaticBody3D
## Objet de diversion posé dans la maison : on le ramasse avec [E], on le lance avec [G].

const MU = preload("res://scripts/mesh_util.gd")

const NAMES := {"reveil": "le réveil", "petard": "le pétard", "radio": "la radio"}

var kind := "reveil"
var taken := false
var _model: Node3D
var _t := 0.0


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	set_meta("interact_obj", self)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.5, 0.5, 0.5)
	cs.shape = sh
	cs.position.y = 0.25
	add_child(cs)
	_model = build_model(self, kind)
	# petit halo au sol pour le repérer
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.17
	tor.outer_radius = 0.2
	ring.mesh = tor
	ring.material_override = MU.mat(Color(1.0, 0.82, 0.25), 0.4, 1.5)
	ring.position.y = 0.015
	add_child(ring)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.85, 0.4)
	l.light_energy = 0.5
	l.omni_range = 1.3
	l.position.y = 0.35
	add_child(l)


func can_interact() -> bool:
	return not taken


func interact_text() -> String:
	return "Ramasser " + str(NAMES.get(kind, "l'objet"))


func _process(delta: float) -> void:
	_t += delta
	_model.rotation.y += delta * 1.2
	_model.position.y = 0.1 + sin(_t * 2.5) * 0.04


static func build_model(parent: Node3D, k: String) -> Node3D:
	var m := Node3D.new()
	parent.add_child(m)
	var dark := Color(0.15, 0.15, 0.17)
	var gold := Color(0.95, 0.78, 0.3)
	match k:
		"reveil":
			var body := MU.cyl(m, 0.08, 0.06, Vector3(0, 0.12, 0), Color(0.85, 0.15, 0.15), -1.0, 16)
			body.rotation.x = PI * 0.5
			var face := MU.cyl(m, 0.066, 0.012, Vector3(0, 0.12, -0.032), Color(0.97, 0.97, 0.92), -1.0, 16)
			face.rotation.x = PI * 0.5
			MU.box(m, Vector3(0.008, 0.05, 0.004), Vector3(0, 0.135, -0.04), dark)
			var h2 := MU.box(m, Vector3(0.008, 0.035, 0.004), Vector3(0.012, 0.12, -0.04), dark)
			h2.rotation.z = -1.2
			for sx in [-0.05, 0.05]:
				MU.sphere(m, 0.035, Vector3(sx, 0.2, 0), gold, 10)
				MU.cyl(m, 0.008, 0.05, Vector3(sx, 0.03, 0), dark, -1.0, 6)
		"petard":
			for i in 3:
				var a := TAU * i / 3.0
				MU.cyl(m, 0.022, 0.18, Vector3(cos(a) * 0.026, 0.09, sin(a) * 0.026), Color(0.9, 0.12, 0.1), -1.0, 10)
			MU.cyl(m, 0.052, 0.03, Vector3(0, 0.1, 0), Color(0.95, 0.85, 0.2), -1.0, 12)
			MU.cyl(m, 0.006, 0.08, Vector3(0, 0.22, 0), dark, -1.0, 6)
		"radio":
			MU.rbox(m, Vector3(0.26, 0.16, 0.09), Vector3(0, 0.09, 0), Color(0.25, 0.45, 0.75), 0.02)
			var sp := MU.cyl(m, 0.045, 0.01, Vector3(-0.06, 0.09, -0.046), Color(0.7, 0.7, 0.72), -1.0, 14)
			sp.rotation.x = PI * 0.5
			MU.rbox(m, Vector3(0.08, 0.04, 0.01), Vector3(0.07, 0.11, -0.046), Color(0.9, 0.85, 0.5), 0.005)
			var ant := MU.cyl(m, 0.005, 0.25, Vector3(0.1, 0.27, 0), Color(0.75, 0.75, 0.78), -1.0, 6)
			ant.rotation.z = -0.35
	return m
