class_name CarVisualBuilder
extends Node3D

## Builds modular Clean-Room 3D vehicle silhouettes or loads external GLB models,
## managing turret tiers, animated wheels, Nitro flames, Shock aura, and damage flash.

const MAT_GLASS: Material = preload("res://assets/materials/mat_glass_dark.tres")
const MAT_SHOCK_AURA: Material = preload("res://assets/materials/mat_energy_shock.tres")
const MAT_NITRO_FLAME: Material = preload("res://assets/materials/mat_energy_nitro.tres")

var _style_root: Node3D = null
var _model_root: Node3D = null
var _nitro_flames: Node3D = null
var _shock_aura: MeshInstance3D = null

var _steel_mat: StandardMaterial3D = null
var _accent_mat: StandardMaterial3D = null
var _headlight_mat: StandardMaterial3D = null
var _taillight_mat: StandardMaterial3D = null
var _rim_mat: StandardMaterial3D = null
var _flash_overlay_mat: StandardMaterial3D = null

var _loaded_scenes: Dictionary = {}
var _has_external_model: bool = false
var _external_meshes: Array[MeshInstance3D] = []
var _model_wheel_fl: Node3D = null
var _model_wheel_fr: Node3D = null
var _model_wheel_rl: Node3D = null
var _model_wheel_rr: Node3D = null


func _ready() -> void:
	_ensure_shared_mats()
	_ensure_containers()


## Rebuilds procedural silhouette or mounts external GLB scene; returns true when external model is active.
func build_vehicle_visuals(v_id: StringName, dims: Vector3, accent_col: Color, profile: Dictionary, wheels: Array[MeshInstance3D]) -> bool:
	_ensure_shared_mats()
	_ensure_containers()
	_accent_mat.albedo_color = accent_col

	var w: float = dims.x
	var h: float = dims.y
	var l: float = dims.z
	var half_w: float = w * 0.5
	var half_l: float = l * 0.5

	# Clear previous procedural details and external model
	for c: Node in _style_root.get_children():
		c.queue_free()
	for c_m: Node in _model_root.get_children():
		c_m.queue_free()
	_external_meshes.clear()
	_model_wheel_fl = null
	_model_wheel_fr = null
	_model_wheel_rl = null
	_model_wheel_rr = null
	_has_external_model = false

	# Position Nitro flames and Shock aura relative to vehicle dimensions
	_nitro_flames.position = Vector3(0.0, 0.34, half_l + 0.54)
	_shock_aura.scale = Vector3(w * 0.65, 1.0, l * 0.58)

	var model_path: String = str(profile.get("model_scene", ""))
	if not model_path.is_empty() and ResourceLoader.exists(model_path):
		var packed: PackedScene = _loaded_scenes.get(model_path, null) as PackedScene
		if packed == null:
			packed = load(model_path) as PackedScene
			if packed != null:
				_loaded_scenes[model_path] = packed
		if packed != null:
			var inst: Node = packed.instantiate()
			if inst is Node3D:
				var inst3d: Node3D = inst as Node3D
				inst3d.name = "ExternalModel_%s" % String(v_id)
				inst3d.rotation_degrees = _arr_to_vec3(profile.get("model_rotation_deg", [0.0, 180.0, 0.0]) as Array, Vector3(0.0, 180.0, 0.0))
				inst3d.scale = _arr_to_vec3(profile.get("model_scale", [1.0, 1.0, 1.0]) as Array, Vector3.ONE)
				inst3d.position = _arr_to_vec3(profile.get("model_offset", [0.0, 0.0, 0.0]) as Array, Vector3.ZERO)
				_model_root.add_child(inst3d)
				_collect_external_meshes(inst3d)
				var wn: Dictionary = profile.get("wheel_nodes", {}) as Dictionary
				_model_wheel_fl = _find_node_fuzzy(inst3d, str(wn.get("fl", "")))
				_model_wheel_fr = _find_node_fuzzy(inst3d, str(wn.get("fr", "")))
				_model_wheel_rl = _find_node_fuzzy(inst3d, str(wn.get("rl", "")))
				_model_wheel_rr = _find_node_fuzzy(inst3d, str(wn.get("rr", "")))
				for mw: Node3D in [_model_wheel_fl, _model_wheel_fr, _model_wheel_rl, _model_wheel_rr]:
					if mw != null:
						mw.rotation_order = EULER_ORDER_YXZ
				_has_external_model = true
				return true

	# Fallback procedural Clean-Room low-poly silhouette for vehicles without external .glb
	var body_top: float = 0.35 + h * 0.52
	var cab_h: float = h * 0.38

	var glass_w: float = w * 0.78
	var wind_z: float = l * 0.06 - l * 0.242
	_add_box(_style_root, "Windshield", Vector3(glass_w, cab_h * 0.62, 0.08), Vector3(0.0, body_top + cab_h * 0.52, wind_z), MAT_GLASS)
	_add_box(_style_root, "RearGlass", Vector3(glass_w, cab_h * 0.54, 0.08), Vector3(0.0, body_top + cab_h * 0.52, l * 0.06 + l * 0.242), MAT_GLASS)
	_add_box(_style_root, "SideGlass", Vector3(w * 0.84, cab_h * 0.50, l * 0.34), Vector3(0.0, body_top + cab_h * 0.54, l * 0.06), MAT_GLASS)

	_add_box(_style_root, "FrontBumper", Vector3(w + 0.14, 0.22, 0.24), Vector3(0.0, 0.42, -half_l - 0.06), _steel_mat)
	_add_box(_style_root, "RearBumper", Vector3(w + 0.10, 0.22, 0.20), Vector3(0.0, 0.44, half_l + 0.04), _steel_mat)

	_add_box(_style_root, "HeadlightL", Vector3(0.42, 0.18, 0.08), Vector3(-w * 0.32, 0.68, -half_l - 0.02), _headlight_mat)
	_add_box(_style_root, "HeadlightR", Vector3(0.42, 0.18, 0.08), Vector3(w * 0.32, 0.68, -half_l - 0.02), _headlight_mat)
	_add_box(_style_root, "TaillightL", Vector3(0.45, 0.18, 0.08), Vector3(-w * 0.32, 0.72, half_l + 0.02), _taillight_mat)
	_add_box(_style_root, "TaillightR", Vector3(0.45, 0.18, 0.08), Vector3(w * 0.32, 0.72, half_l + 0.02), _taillight_mat)

	_add_cyl(_style_root, "ExhaustPipeL", 0.08, 0.45, Vector3(-w * 0.28, 0.36, half_l + 0.14), Vector3(PI * 0.5, 0.0, 0.0), _steel_mat)
	_add_cyl(_style_root, "ExhaustPipeR", 0.08, 0.45, Vector3(w * 0.28, 0.36, half_l + 0.14), Vector3(PI * 0.5, 0.0, 0.0), _steel_mat)

	if bool(profile.get("bullbar", false)):
		_add_box(_style_root, "BullbarTop", Vector3(w * 0.86, 0.14, 0.14), Vector3(0.0, 0.82, -half_l - 0.18), _steel_mat)
		_add_box(_style_root, "BullbarPostL", Vector3(0.12, 0.42, 0.14), Vector3(-w * 0.32, 0.62, -half_l - 0.18), _steel_mat)
		_add_box(_style_root, "BullbarPostR", Vector3(0.12, 0.42, 0.14), Vector3(w * 0.32, 0.62, -half_l - 0.18), _steel_mat)

	if bool(profile.get("hood_scoop", false)):
		_add_box(_style_root, "HoodScoop", Vector3(0.68, 0.18, 0.95), Vector3(0.0, body_top + 0.08, -l * 0.24), _accent_mat)

	if bool(profile.get("rear_spoiler", false)):
		_add_box(_style_root, "SpoilerPostL", Vector3(0.12, 0.26, 0.18), Vector3(-w * 0.34, body_top + 0.12, half_l - 0.28), _accent_mat)
		_add_box(_style_root, "SpoilerPostR", Vector3(0.12, 0.26, 0.18), Vector3(w * 0.34, body_top + 0.12, half_l - 0.28), _accent_mat)
		_add_box(_style_root, "SpoilerWing", Vector3(w * 0.94, 0.09, 0.42), Vector3(0.0, body_top + 0.26, half_l - 0.26), _accent_mat)

	if bool(profile.get("racing_stripes", false)):
		_add_box(_style_root, "StripeL", Vector3(0.26, 0.04, l * 0.92), Vector3(-0.24, body_top + 0.015, 0.0), _accent_mat)
		_add_box(_style_root, "StripeR", Vector3(0.26, 0.04, l * 0.92), Vector3(0.24, body_top + 0.015, 0.0), _accent_mat)

	if bool(profile.get("roof_rack", false)):
		var roof_y: float = body_top + cab_h + 0.06
		_add_box(_style_root, "RoofRailL", Vector3(0.10, 0.10, l * 0.44), Vector3(-w * 0.34, roof_y, l * 0.06), _steel_mat)
		_add_box(_style_root, "RoofRailR", Vector3(0.10, 0.10, l * 0.44), Vector3(w * 0.34, roof_y, l * 0.06), _steel_mat)
		_add_box(_style_root, "RoofCross", Vector3(w * 0.72, 0.07, 0.18), Vector3(0.0, roof_y + 0.04, l * 0.18), _accent_mat)

	if bool(profile.get("bed_open", false)):
		_add_box(_style_root, "BedSideL", Vector3(0.14, 0.34, l * 0.36), Vector3(-half_w + 0.08, body_top + 0.16, l * 0.30), _accent_mat)
		_add_box(_style_root, "BedSideR", Vector3(0.14, 0.34, l * 0.36), Vector3(half_w - 0.08, body_top + 0.16, l * 0.30), _accent_mat)
		_add_box(_style_root, "BedTail", Vector3(w * 0.94, 0.34, 0.14), Vector3(0.0, body_top + 0.16, half_l - 0.08), _accent_mat)

	if bool(profile.get("roll_cage", false)):
		var cage_y: float = body_top + 0.34
		_add_box(_style_root, "RollBarL", Vector3(0.12, 0.65, 0.12), Vector3(-w * 0.36, cage_y, l * 0.24), _steel_mat)
		_add_box(_style_root, "RollBarR", Vector3(0.12, 0.65, 0.12), Vector3(w * 0.36, cage_y, l * 0.24), _steel_mat)
		_add_box(_style_root, "RollBarTop", Vector3(w * 0.80, 0.12, 0.12), Vector3(0.0, cage_y + 0.32, l * 0.24), _steel_mat)

	if bool(profile.get("spare_tire", false)):
		_add_cyl(_style_root, "SpareTire", 0.42, 0.24, Vector3(0.0, body_top + 0.12, half_l + 0.14), Vector3(PI * 0.5, 0.0, 0.0), _steel_mat)

	if bool(profile.get("wide_fenders", false)):
		_add_box(_style_root, "FenderFL", Vector3(0.18, 0.28, 1.25), Vector3(-half_w - 0.04, 0.66, -l * 0.32), _accent_mat)
		_add_box(_style_root, "FenderFR", Vector3(0.18, 0.28, 1.25), Vector3(half_w + 0.04, 0.66, -l * 0.32), _accent_mat)
		_add_box(_style_root, "FenderRL", Vector3(0.18, 0.28, 1.25), Vector3(-half_w - 0.04, 0.66, l * 0.32), _accent_mat)
		_add_box(_style_root, "FenderRR", Vector3(0.18, 0.28, 1.25), Vector3(half_w + 0.04, 0.66, l * 0.32), _accent_mat)

	if bool(profile.get("armored_plates", false)):
		_add_box(_style_root, "ArmorSideL", Vector3(0.12, 0.45, l * 0.52), Vector3(-half_w - 0.03, 0.78, 0.0), _steel_mat)
		_add_box(_style_root, "ArmorSideR", Vector3(0.12, 0.45, l * 0.52), Vector3(half_w + 0.03, 0.78, 0.0), _steel_mat)

	if bool(profile.get("lightbar", false)):
		var lb_y: float = body_top + cab_h + 0.10
		_add_box(_style_root, "LightbarFrame", Vector3(w * 0.66, 0.12, 0.20), Vector3(0.0, lb_y, -l * 0.12), _steel_mat)
		_add_box(_style_root, "LightbarLampL", Vector3(0.24, 0.12, 0.10), Vector3(-0.46, lb_y, -l * 0.18), _headlight_mat)
		_add_box(_style_root, "LightbarLampC", Vector3(0.24, 0.12, 0.10), Vector3(0.0, lb_y, -l * 0.18), _headlight_mat)
		_add_box(_style_root, "LightbarLampR", Vector3(0.24, 0.12, 0.10), Vector3(0.46, lb_y, -l * 0.18), _headlight_mat)

	if bool(profile.get("exhaust_stacks", false)):
		_add_cyl(_style_root, "StackL", 0.10, 1.35, Vector3(-w * 0.42, body_top + 0.55, l * 0.24), Vector3.ZERO, _steel_mat)
		_add_cyl(_style_root, "StackR", 0.10, 1.35, Vector3(w * 0.42, body_top + 0.55, l * 0.24), Vector3.ZERO, _steel_mat)

	for wh: MeshInstance3D in wheels:
		if wh == null:
			continue
		var rim_node: Node = wh.get_node_or_null("RimMesh")
		if rim_node == null:
			var rm: MeshInstance3D = MeshInstance3D.new()
			rm.name = "RimMesh"
			rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var cm: CylinderMesh = CylinderMesh.new()
			cm.top_radius = 0.25
			cm.bottom_radius = 0.25
			cm.height = 0.40
			cm.radial_segments = 10
			cm.material = _rim_mat
			rm.mesh = cm
			wh.add_child(rm)

	return false


func has_external_model() -> bool:
	return _has_external_model


func get_external_wheel_count() -> int:
	var c: int = 0
	for mw: Node3D in [_model_wheel_fl, _model_wheel_fr, _model_wheel_rl, _model_wheel_rr]:
		if mw != null:
			c += 1
	return c


func update_external_wheels(spin_rad: float, steer_yaw_rad: float) -> void:
	if not _has_external_model:
		return
	var roll_x: float = -spin_rad
	if _model_wheel_fl != null:
		_model_wheel_fl.rotation = Vector3(roll_x, steer_yaw_rad, 0.0)
	if _model_wheel_fr != null:
		_model_wheel_fr.rotation = Vector3(roll_x, steer_yaw_rad, 0.0)
	if _model_wheel_rl != null:
		_model_wheel_rl.rotation = Vector3(roll_x, 0.0, 0.0)
	if _model_wheel_rr != null:
		_model_wheel_rr.rotation = Vector3(roll_x, 0.0, 0.0)


func set_flash_overlay(col: Color, active: bool) -> void:
	if not _has_external_model or _flash_overlay_mat == null:
		return
	if active:
		_flash_overlay_mat.albedo_color = Color(col.r, col.g, col.b, 0.55)
	for mi: MeshInstance3D in _external_meshes:
		if mi != null and is_instance_valid(mi):
			mi.material_overlay = _flash_overlay_mat if active else null


func set_nitro_visual(active: bool) -> void:
	if _nitro_flames != null:
		_nitro_flames.visible = active


func set_shock_visual(active: bool) -> void:
	if _shock_aura != null:
		_shock_aura.visible = active


func configure_turret_tier(turret_mount: Node3D, level: int) -> void:
	if turret_mount == null:
		return
	var barrel: MeshInstance3D = turret_mount.get_node_or_null("TurretBarrel") as MeshInstance3D
	if barrel != null and barrel.mesh is BoxMesh:
		var bx: BoxMesh = barrel.mesh as BoxMesh
		if level >= 5:
			bx.size = Vector3(0.32, 0.24, 1.35)
		elif level >= 3:
			bx.size = Vector3(0.24, 0.18, 1.18)
		else:
			bx.size = Vector3(0.14, 0.14, 1.02)


func _ensure_containers() -> void:
	if _style_root == null:
		_style_root = get_node_or_null("StyleDetails") as Node3D
		if _style_root == null:
			_style_root = Node3D.new()
			_style_root.name = "StyleDetails"
			add_child(_style_root)

	if _model_root == null:
		_model_root = get_node_or_null("ModelRoot") as Node3D
		if _model_root == null:
			_model_root = Node3D.new()
			_model_root.name = "ModelRoot"
			add_child(_model_root)

	if _nitro_flames == null:
		_nitro_flames = get_node_or_null("NitroFlames") as Node3D
		if _nitro_flames == null:
			_nitro_flames = Node3D.new()
			_nitro_flames.name = "NitroFlames"
			_nitro_flames.visible = false
			add_child(_nitro_flames)
			var cone_mesh: CylinderMesh = CylinderMesh.new()
			cone_mesh.top_radius = 0.02
			cone_mesh.bottom_radius = 0.20
			cone_mesh.height = 1.15
			cone_mesh.radial_segments = 8
			cone_mesh.material = MAT_NITRO_FLAME
			for side_x: float in [-0.66, 0.66]:
				var f: MeshInstance3D = MeshInstance3D.new()
				f.mesh = cone_mesh
				f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				f.position = Vector3(side_x, 0.0, 0.0)
				f.rotation = Vector3(PI * 0.5, 0.0, 0.0)
				_nitro_flames.add_child(f)

	if _shock_aura == null:
		_shock_aura = get_node_or_null("ShockAura") as MeshInstance3D
		if _shock_aura == null:
			_shock_aura = MeshInstance3D.new()
			_shock_aura.name = "ShockAura"
			_shock_aura.visible = false
			_shock_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_shock_aura.position = Vector3(0.0, 0.85, 0.0)
			var ring: TorusMesh = TorusMesh.new()
			ring.inner_radius = 0.88
			ring.outer_radius = 1.04
			ring.rings = 16
			ring.ring_segments = 8
			ring.material = MAT_SHOCK_AURA
			_shock_aura.mesh = ring
			add_child(_shock_aura)


func _ensure_shared_mats() -> void:
	if _steel_mat == null:
		_steel_mat = StandardMaterial3D.new()
		_steel_mat.albedo_color = Color(0.22, 0.24, 0.28, 1.0)
		_steel_mat.metallic = 0.65
		_steel_mat.roughness = 0.38
	if _accent_mat == null:
		_accent_mat = StandardMaterial3D.new()
		_accent_mat.albedo_color = Color(0.90, 0.86, 0.80, 1.0)
		_accent_mat.metallic = 0.25
		_accent_mat.roughness = 0.45
	if _headlight_mat == null:
		_headlight_mat = StandardMaterial3D.new()
		_headlight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_headlight_mat.albedo_color = Color(1.0, 0.96, 0.78, 1.0)
		_headlight_mat.emission_enabled = true
		_headlight_mat.emission = Color(1.0, 0.94, 0.72, 1.0)
		_headlight_mat.emission_energy_multiplier = 2.6
	if _taillight_mat == null:
		_taillight_mat = StandardMaterial3D.new()
		_taillight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_taillight_mat.albedo_color = Color(1.0, 0.16, 0.12, 1.0)
		_taillight_mat.emission_enabled = true
		_taillight_mat.emission = Color(1.0, 0.12, 0.08, 1.0)
		_taillight_mat.emission_energy_multiplier = 2.2
	if _rim_mat == null:
		_rim_mat = StandardMaterial3D.new()
		_rim_mat.albedo_color = Color(0.68, 0.70, 0.74, 1.0)
		_rim_mat.metallic = 0.80
		_rim_mat.roughness = 0.28
	if _flash_overlay_mat == null:
		_flash_overlay_mat = StandardMaterial3D.new()
		_flash_overlay_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_overlay_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_overlay_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.55)


func _collect_external_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		_external_meshes.append(mi)
	for child: Node in node.get_children():
		_collect_external_meshes(child)


func _find_node_fuzzy(root_node: Node, target_name: String) -> Node3D:
	if target_name.is_empty():
		return null
	var norm_target: String = target_name.replace(".", "_")
	if root_node is Node3D:
		var n_norm: String = String(root_node.name).replace(".", "_")
		if n_norm == norm_target:
			return root_node as Node3D
	for child: Node in root_node.get_children():
		var found: Node3D = _find_node_fuzzy(child, target_name)
		if found != null:
			return found
	return null


static func _arr_to_vec3(arr: Array, fallback: Vector3) -> Vector3:
	if arr.size() >= 3:
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return fallback


func _add_box(parent: Node3D, node_name: String, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bm: BoxMesh = BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	parent.add_child(mi)
	return mi


func _add_cyl(parent: Node3D, node_name: String, radius: float, height: float, pos: Vector3, rot: Vector3, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 10
	cm.material = mat
	mi.mesh = cm
	parent.add_child(mi)
	return mi
