extends Node

## Safe mobile-only haptics feedback manager listening to EventBus signals.

var enabled: bool = true

var _is_mobile: bool = false
var _last_vibrate_msec: int = 0
const MIN_COOLDOWN_MSEC: int = 80


func _ready() -> void:
	_is_mobile = OS.has_feature("android") or OS.has_feature("ios")
	EventBus.player_damaged.connect(func(_amt: int, reason: StringName) -> void:
		vibrate(55 if reason == &"ByExplosion" else 35)
	)
	EventBus.player_crashed.connect(func(_reason: StringName) -> void:
		vibrate(110)
	)
	EventBus.super_bomb_triggered.connect(func(_origin: Vector3, _kills: int) -> void:
		vibrate(95)
	)
	EventBus.perfect_action_triggered.connect(func(_aid: StringName) -> void:
		vibrate(20)
	)
	EventBus.powerup_activated.connect(func(pid: StringName, _val: float) -> void:
		if pid == &"nitro_box" or pid == &"shock":
			vibrate(25)
	)


func vibrate(duration_ms: int) -> void:
	if not enabled or not _is_mobile or duration_ms <= 0:
		return
	var now_msec: int = Time.get_ticks_msec()
	if (now_msec - _last_vibrate_msec) < MIN_COOLDOWN_MSEC:
		return
	_last_vibrate_msec = now_msec
	Input.vibrate_handheld(duration_ms)
