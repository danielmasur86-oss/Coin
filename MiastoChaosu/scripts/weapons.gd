extends RefCounted
## Bronie: dane (obrażenia, szybkostrzelność, magazynek) i proceduralne modele 3D.
## Lufa każdej broni wskazuje -Z; uchwyt w (0, 0, 0). Model trzyma prawa dłoń postaci.

const LIST := ["knife", "pistol", "shotgun", "smg", "rifle"]

const DATA := {
	"knife": {"name": "Nóż", "melee": true, "dmg": 60.0, "rate": 0.5, "range": 1.9, "hands": 1},
	"pistol": {"name": "Pistolet", "dmg": 34.0, "rate": 0.26, "mag": 12, "spread": 1.2, "range": 70.0, "pellets": 1, "hands": 1, "auto": false, "reload": 1.2, "pickup": 24},
	"shotgun": {"name": "Strzelba", "dmg": 17.0, "rate": 0.85, "mag": 6, "spread": 5.5, "range": 28.0, "pellets": 9, "hands": 2, "auto": false, "reload": 2.2, "pickup": 12},
	"smg": {"name": "Pistolet maszynowy", "dmg": 19.0, "rate": 0.075, "mag": 32, "spread": 3.2, "range": 45.0, "pellets": 1, "hands": 2, "auto": true, "reload": 1.6, "pickup": 64},
	"rifle": {"name": "Karabin", "dmg": 42.0, "rate": 0.12, "mag": 30, "spread": 1.0, "range": 110.0, "pellets": 1, "hands": 2, "auto": true, "reload": 2.0, "pickup": 60},
}

static var _mats := {}


static func mat(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	match kind:
		"metal":
			m.albedo_color = Color(0.09, 0.09, 0.1)
			m.metallic = 0.85
			m.roughness = 0.32
		"steel":
			m.albedo_color = Color(0.62, 0.63, 0.65)
			m.metallic = 1.0
			m.roughness = 0.18
		"poly":
			m.albedo_color = Color(0.05, 0.05, 0.05)
			m.roughness = 0.65
		"wood":
			m.albedo_color = Color(0.33, 0.18, 0.08)
			m.roughness = 0.5
		"olive":
			m.albedo_color = Color(0.2, 0.23, 0.14)
			m.roughness = 0.7
		"crate":
			m.albedo_color = Color(0.25, 0.28, 0.17)
			m.roughness = 0.75
		"crate_wood":
			m.albedo_color = Color(0.5, 0.36, 0.2)
			m.roughness = 0.8
		"white":
			m.albedo_color = Color(0.92, 0.92, 0.9)
			m.roughness = 0.4
		"red":
			m.albedo_color = Color(0.8, 0.05, 0.05)
			m.roughness = 0.5
		"yellow":
			m.albedo_color = Color(0.85, 0.65, 0.1)
			m.roughness = 0.5
	_mats[kind] = m
	return m


static func _box(root: Node3D, size: Vector3, pos: Vector3, m: String, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat(m)
	mi.position = pos
	mi.rotation_degrees = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


## Walec wzdłuż osi Z.
static func _cyl(root: Node3D, r: float, length: float, pos: Vector3, m: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = length
	c.radial_segments = 10
	c.rings = 1
	mi.mesh = c
	mi.material_override = mat(m)
	mi.position = pos
	mi.rotation_degrees = Vector3(90, 0, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


## Model broni. Zwraca Node3D z metadaną "muzzle" (pozycja wylotu lufy).
static func build(kind: String) -> Node3D:
	var r := Node3D.new()
	r.name = kind
	var muzzle := Vector3(0, 0, -0.3)
	match kind:
		"knife":
			_box(r, Vector3(0.026, 0.03, 0.12), Vector3(0, 0, 0.02), "poly")           # rękojeść
			_box(r, Vector3(0.05, 0.012, 0.012), Vector3(0, 0, -0.045), "metal")       # jelec
			_box(r, Vector3(0.004, 0.032, 0.16), Vector3(0, 0.004, -0.13), "steel")    # ostrze
			var tip := MeshInstance3D.new()
			var pm := PrismMesh.new()
			pm.size = Vector3(0.032, 0.05, 0.004)
			pm.left_to_right = 1.0
			tip.mesh = pm
			tip.material_override = mat("steel")
			tip.position = Vector3(0, 0.004, -0.235)
			tip.rotation_degrees = Vector3(-90, 0, 90)
			r.add_child(tip)
			muzzle = Vector3(0, 0, -0.25)
		"pistol":
			_box(r, Vector3(0.03, 0.034, 0.19), Vector3(0, 0.07, -0.06), "metal")      # zamek
			_box(r, Vector3(0.026, 0.02, 0.15), Vector3(0, 0.045, -0.05), "poly")      # szkielet
			_box(r, Vector3(0.028, 0.11, 0.045), Vector3(0, 0.0, 0.005), "poly", Vector3(-14, 0, 0))   # chwyt
			_box(r, Vector3(0.006, 0.025, 0.04), Vector3(0, 0.02, -0.04), "poly")      # kabłąk
			_cyl(r, 0.007, 0.02, Vector3(0, 0.074, -0.16), "metal")
			_box(r, Vector3(0.006, 0.01, 0.008), Vector3(0, 0.092, -0.14), "metal")    # muszka
			muzzle = Vector3(0, 0.074, -0.17)
		"shotgun":
			_box(r, Vector3(0.045, 0.06, 0.24), Vector3(0, 0.06, -0.05), "metal")      # komora
			_cyl(r, 0.012, 0.62, Vector3(0, 0.075, -0.47), "metal")                    # lufa
			_cyl(r, 0.011, 0.5, Vector3(0, 0.048, -0.4), "metal")                      # magazynek rurowy
			_box(r, Vector3(0.05, 0.045, 0.18), Vector3(0, 0.05, -0.32), "wood")       # czółenko
			_box(r, Vector3(0.035, 0.07, 0.07), Vector3(0, 0.0, 0.08), "wood", Vector3(-20, 0, 0))     # chwyt
			_box(r, Vector3(0.04, 0.085, 0.3), Vector3(0, 0.0, 0.25), "wood", Vector3(8, 0, 0))        # kolba
			muzzle = Vector3(0, 0.075, -0.79)
		"smg":
			_box(r, Vector3(0.042, 0.065, 0.28), Vector3(0, 0.06, -0.08), "metal")
			_cyl(r, 0.011, 0.14, Vector3(0, 0.07, -0.28), "metal")
			_box(r, Vector3(0.03, 0.17, 0.035), Vector3(0, -0.06, -0.1), "metal", Vector3(10, 0, 0))   # magazynek
			_box(r, Vector3(0.03, 0.09, 0.045), Vector3(0, 0.0, 0.03), "poly", Vector3(-15, 0, 0))     # chwyt
			_box(r, Vector3(0.012, 0.02, 0.2), Vector3(0, 0.05, 0.16), "metal")        # kolba drutowa
			_box(r, Vector3(0.03, 0.06, 0.015), Vector3(0, 0.03, 0.26), "metal")
			muzzle = Vector3(0, 0.07, -0.36)
		"rifle":
			_box(r, Vector3(0.045, 0.07, 0.3), Vector3(0, 0.06, -0.06), "olive")       # komora
			_box(r, Vector3(0.05, 0.06, 0.24), Vector3(0, 0.065, -0.33), "poly")       # łoże
			_cyl(r, 0.01, 0.3, Vector3(0, 0.07, -0.58), "metal")                       # lufa
			_box(r, Vector3(0.012, 0.03, 0.03), Vector3(0, 0.1, -0.68), "metal")       # muszka
			_box(r, Vector3(0.03, 0.04, 0.09), Vector3(0, 0.12, -0.08), "metal")       # celownik
			_box(r, Vector3(0.03, 0.15, 0.05), Vector3(0, -0.04, -0.15), "metal", Vector3(18, 0, 0))   # magazynek
			_box(r, Vector3(0.03, 0.09, 0.045), Vector3(0, 0.0, 0.05), "poly", Vector3(-15, 0, 0))     # chwyt
			_box(r, Vector3(0.04, 0.08, 0.26), Vector3(0, 0.03, 0.24), "poly", Vector3(5, 0, 0))       # kolba
			muzzle = Vector3(0, 0.07, -0.74)
	r.set_meta("muzzle", muzzle)
	return r


## Skrzynka z zaopatrzeniem: "weapon" (wojskowa, zielona), "ammo", "medkit" (biała z krzyżem).
static func build_crate(kind: String) -> Node3D:
	var r := Node3D.new()
	match kind:
		"medkit":
			_box(r, Vector3(0.6, 0.32, 0.42), Vector3(0, 0.16, 0), "white")
			_box(r, Vector3(0.61, 0.33, 0.06), Vector3(0, 0.16, 0), "red")
			_box(r, Vector3(0.18, 0.04, 0.42 * 0.0 + 0.06), Vector3(0, 0.33, 0), "red")
			_box(r, Vector3(0.06, 0.04, 0.18), Vector3(0, 0.33, 0), "red")
			_box(r, Vector3(0.2, 0.04, 0.03), Vector3(0, 0.34, 0.12), "poly")       # rączka
		"ammo":
			_box(r, Vector3(0.5, 0.3, 0.28), Vector3(0, 0.15, 0), "olive")
			_box(r, Vector3(0.52, 0.04, 0.3), Vector3(0, 0.3, 0), "metal")
			_box(r, Vector3(0.18, 0.06, 0.29), Vector3(0, 0.15, 0), "yellow")
		_:
			_box(r, Vector3(1.2, 0.42, 0.55), Vector3(0, 0.21, 0), "crate")
			for x in [-0.45, 0.45]:
				_box(r, Vector3(0.08, 0.44, 0.57), Vector3(x, 0.21, 0), "crate_wood")
			_box(r, Vector3(1.22, 0.05, 0.57), Vector3(0, 0.44, 0), "crate")
			_box(r, Vector3(0.6, 0.012, 0.25), Vector3(0, 0.47, 0), "yellow")
	for mi: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return r
