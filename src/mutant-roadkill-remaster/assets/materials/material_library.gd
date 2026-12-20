class_name MaterialLibrary
extends RefCounted

## Static shared material cache preventing per-spawn StandardMaterial3D allocations (Zero-GC).

static var _mutant_mats: Dictionary = {}
static var _pickup_mats: Dictionary = {}
static var _pickup_ring_mats: Dictionary = {}
static var _flash_mat: StandardMaterial3D = null
static var _windup_red_mat: StandardMaterial3D = null
static var _windup_yellow_mat: StandardMaterial3D = null
static var _limb_mat: StandardMaterial3D = null
static var _head_mat: StandardMaterial3D = null


static func precache_all(mutants_list: Array = []) -> void:
	_ensure_shared_fx_mats()
	for item_var: Variant in mutants_list:
		if not (item_var is Dictionary):
			continue
		var d: Dictionary = item_var as Dictionary
		var m_id: StringName = StringName(str(d.get("id", "")))
		if m_id == &"":
			continue
		var col_arr: Array = d.get("greybox_color", [0.3, 0.75, 0.3, 1.0]) as Array
		var col: Color = Color(0.3, 0.75, 0.3, 1.0)
		if col_arr.size() >= 4:
			col = Color(float(col_arr[0]), float(col_arr[1]), float(col_arr[2]), float(col_arr[3]))
		get_mutant_material(m_id, col)

	var kinds: Array[StringName] = [
		&"nitro_box",
		&"shock",
		&"in_car_weapon",
		&"on_car_weapon",
		&"money_bag",
		&"repair_kit",
	]
	for k: StringName in kinds:
		get_pickup_material(k)
		get_pickup_ring_material(k)


static func get_mutant_material(mutant_id: StringName, base_color: Color) -> StandardMaterial3D:
	if _mutant_mats.has(mutant_id):
		return _mutant_mats[mutant_id] as StandardMaterial3D
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = base_color
	mat.roughness = 0.62
	if mutant_id == &"LuckyMutant":
		mat.metallic = 0.55
		mat.roughness = 0.30
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.85, 0.12, 1.0)
		mat.emission_energy_multiplier = 0.85
	elif String(mutant_id).find("_R_") >= 0:
		mat.emission_enabled = true
		mat.emission = Color(0.10, 0.78, 0.82, 1.0)
		mat.emission_energy_multiplier = 0.35
	_mutant_mats[mutant_id] = mat
	return mat


static func get_flash_material() -> StandardMaterial3D:
	_ensure_shared_fx_mats()
	return _flash_mat


static func get_windup_material(blink_red: bool) -> StandardMaterial3D:
	_ensure_shared_fx_mats()
	return _windup_red_mat if blink_red else _windup_yellow_mat


static func get_limb_material() -> StandardMaterial3D:
	_ensure_shared_fx_mats()
	return _limb_mat


static func get_pickup_material(kind_id: StringName) -> StandardMaterial3D:
	if _pickup_mats.has(kind_id):
		return _pickup_mats[kind_id] as StandardMaterial3D
	var col: Color = _pickup_color_for_kind(kind_id)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.metallic = 0.32
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 0.85
	_pickup_mats[kind_id] = mat
	return mat


static func get_pickup_ring_material(kind_id: StringName) -> StandardMaterial3D:
	if _pickup_ring_mats.has(kind_id):
		return _pickup_ring_mats[kind_id] as StandardMaterial3D
	var col: Color = _pickup_color_for_kind(kind_id)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col.lightened(0.25)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.6
	_pickup_ring_mats[kind_id] = mat
	return mat


static func _ensure_shared_fx_mats() -> void:
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
		_flash_mat.emission_enabled = true
		_flash_mat.emission = Color(1.0, 1.0, 1.0, 1.0)
		_flash_mat.emission_energy_multiplier = 0.8
	if _windup_red_mat == null:
		_windup_red_mat = StandardMaterial3D.new()
		_windup_red_mat.albedo_color = Color(1.0, 0.14, 0.14, 1.0)
		_windup_red_mat.emission_enabled = true
		_windup_red_mat.emission = Color(1.0, 0.12, 0.08, 1.0)
		_windup_red_mat.emission_energy_multiplier = 1.2
	if _windup_yellow_mat == null:
		_windup_yellow_mat = StandardMaterial3D.new()
		_windup_yellow_mat.albedo_color = Color(1.0, 0.85, 0.15, 1.0)
		_windup_yellow_mat.emission_enabled = true
		_windup_yellow_mat.emission = Color(1.0, 0.78, 0.1, 1.0)
		_windup_yellow_mat.emission_energy_multiplier = 1.1
	if _limb_mat == null:
		_limb_mat = StandardMaterial3D.new()
		_limb_mat.albedo_color = Color(0.24, 0.27, 0.24, 1.0)
		_limb_mat.roughness = 0.78
	if _head_mat == null:
		_head_mat = StandardMaterial3D.new()
		_head_mat.albedo_color = Color(0.84, 0.84, 0.70, 1.0)
		_head_mat.roughness = 0.65


static func _pickup_color_for_kind(kind: StringName) -> Color:
	match kind:
		&"nitro_box":
			return Color(1.0, 0.42, 0.08, 1.0)
		&"shock":
			return Color(0.18, 0.88, 1.0, 1.0)
		&"in_car_weapon":
			return Color(0.95, 0.85, 0.20, 1.0)
		&"on_car_weapon":
			return Color(0.95, 0.25, 0.25, 1.0)
		&"money_bag":
			return Color(1.0, 0.78, 0.12, 1.0)
		&"repair_kit":
			return Color(0.20, 0.95, 0.35, 1.0)
		_:
			return Color(0.8, 0.8, 0.8, 1.0)
