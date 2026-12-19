class_name CornerTrigger
extends Area3D

## Detection volume for 90-degree intersection chunks (Layer 7 -> Player Layer 2).

signal player_entered_corner(chunk: TrackChunk)

var parent_chunk: TrackChunk = null


func _ready() -> void:
	collision_layer = 64
	collision_mask = 2
	monitoring = true
	monitorable = true
	parent_chunk = get_parent() as TrackChunk
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if parent_chunk != null and body is CarController:
		player_entered_corner.emit(parent_chunk)
