class_name CollectiblePickup
extends PoolableNode3D

## Pooled road pickup crate (Nitro, Shock, InCarWeapon, OnCarWeapon, MoneyBag, RepairKit).

var kind_id: StringName = &"nitro_box"
var owner_chunk: TrackChunk = null
var heading_idx: int = 0

var _spin_time: float = 0.0

@onready var visual_pivot: Node3D = $VisualPivot
@onready var crate_mesh: MeshInstance3D = $VisualPivot/CrateMesh
@onready var beacon_ring: MeshInstance3D = $VisualPivot/BeaconRing
@onready var label_tag: Label3D = $VisualPivot/KindLabel


func _ready() -> void:
	pass


func on_pool_acquire() -> void:
	super.on_pool_acquire()
	owner_chunk = null
	_spin_time = 0.0
	if visual_pivot != null:
		visual_pivot.rotation = Vector3.ZERO
		visual_pivot.position.y = 1.1


func on_pool_release() -> void:
	owner_chunk = null
	_spin_time = 0.0
	super.on_pool_release()


func configure(kind: StringName, world_pos: Vector3, h_idx: int, chunk: TrackChunk = null) -> void:
	kind_id = kind
	owner_chunk = chunk
	heading_idx = posmod(h_idx, 4)
	global_position = Vector3(world_pos.x, 0.0, world_pos.z)
	rotation = Vector3.ZERO
	_spin_time = 0.0

	var col: Color = _color_for_kind(kind_id)
	if crate_mesh != null:
		crate_mesh.material_override = MaterialLibrary.get_pickup_material(kind_id)
		crate_mesh.scale = _scale_for_kind(kind_id)
	if beacon_ring != null:
		beacon_ring.material_override = MaterialLibrary.get_pickup_ring_material(kind_id)
	if label_tag != null:
		label_tag.text = _label_for_kind(kind_id)
		label_tag.modulate = col.lightened(0.35)


func step_pickup(delta: float) -> void:
	_spin_time += delta
	if visual_pivot != null:
		visual_pivot.rotation.y = wrapf(_spin_time * 2.4, -TAU, TAU)
		visual_pivot.position.y = 1.1 + sin(_spin_time * 4.5) * 0.22


func apply_origin_shift(delta_shift: Vector3) -> void:
	global_position += delta_shift


static func _color_for_kind(kind: StringName) -> Color:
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


static func _label_for_kind(kind: StringName) -> String:
	match kind:
		&"nitro_box":
			return "NITRO"
		&"shock":
			return "DESCARGA"
		&"in_car_weapon":
			return "ARMA PILOTO"
		&"on_car_weapon":
			return "TORRETA"
		&"money_bag":
			return "MONEDAS+"
		&"repair_kit":
			return "REPARAR"
		_:
			return String(kind).to_upper()


static func _scale_for_kind(kind: StringName) -> Vector3:
	match kind:
		&"nitro_box":
			return Vector3(0.75, 1.35, 0.75)
		&"shock":
			return Vector3(0.95, 1.15, 0.95)
		&"money_bag":
			return Vector3(1.10, 0.88, 1.10)
		&"repair_kit":
			return Vector3(1.15, 0.85, 0.85)
		_:
			return Vector3(1.0, 1.0, 1.0)
