class_name ResultOverlay
extends CanvasLayer

## Run results summary replacing placeholder GameOverOverlay with Garage & Main Menu links.

signal play_again_pressed()
signal garage_pressed()
signal main_menu_pressed()

@onready var safe_root: MarginContainer = $SafeRoot
@onready var headline_label: Label = $SafeRoot/Center/Panel/Margin/VBox/HeadlineLabel
@onready var best_badge: Label = $SafeRoot/Center/Panel/Margin/VBox/BestBadge
@onready var stats_label: Label = $SafeRoot/Center/Panel/Margin/VBox/StatsLabel
@onready var btn_play_again: Button = $SafeRoot/Center/Panel/Margin/VBox/ButtonRow/BtnPlayAgain
@onready var btn_garage: Button = $SafeRoot/Center/Panel/Margin/VBox/ButtonRow/BtnGarage
@onready var btn_main_menu: Button = $SafeRoot/Center/Panel/Margin/VBox/ButtonRow/BtnMainMenu


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	UiLayoutHelper.apply_safe_area(safe_root, 20, 16)
	btn_play_again.pressed.connect(func() -> void: play_again_pressed.emit())
	btn_garage.pressed.connect(func() -> void: garage_pressed.emit())
	btn_main_menu.pressed.connect(func() -> void: main_menu_pressed.emit())
	EventBus.run_started.connect(_on_run_started)
	EventBus.run_ended.connect(_on_run_ended)


func _on_run_started(_vehicle_id: StringName) -> void:
	visible = false


func _on_run_ended(summary: Dictionary) -> void:
	var reason: StringName = StringName(str(summary.get("reason", "")))
	var headline: String = _localized_headline(reason, str(summary.get("headline", "¡Vehículo destruido!")))
	var dist_m: float = float(summary.get("distance_meters", 0.0))
	var best_m: float = float(summary.get("best_distance_meters", 0.0))
	var is_new_best: bool = bool(summary.get("is_new_best", false))
	var kills: int = int(summary.get("kills", 0))
	var max_combo: int = int(summary.get("max_combo", 0))
	var coins: int = int(summary.get("coins", 0))
	var coin_mult: int = int(summary.get("coin_multiplier", 1))
	var total_sc: int = int(summary.get("total_sc", SaveManager.get_sc()))
	var total_stars: int = int(summary.get("total_stars", SaveManager.get_stars()))
	var completed: Array = summary.get("completed_missions", []) as Array

	headline_label.text = headline
	best_badge.visible = is_new_best
	var mult_str: String = " (Bono x%d)" % coin_mult if coin_mult > 1 else ""
	var mission_line: String = "\nMisiones completadas: %d" % completed.size() if not completed.is_empty() else ""
	stats_label.text = (
		"Distancia: %.1f m\n"
		+ "Récord personal: %.1f m\n"
		+ "Mutantes eliminados: %d  |  Combo máx.: x%d\n"
		+ "Monedas ganadas: +%d%s\n"
		+ "Saldo total: %d Monedas  |  %d ★%s"
	) % [dist_m, best_m, kills, max_combo, coins, mult_str, total_sc, total_stars, mission_line]
	visible = true


static func _localized_headline(reason: StringName, fallback: String) -> String:
	match reason:
		&"ByJumper":
			return "¡Los mutantes volcaron tu vehículo!"
		&"ByClaw":
			return "¡Los mutantes garra destruyeron tu blindaje!"
		&"ByExplosion":
			return "¡Impactaste con un mutante explosivo!"
		&"ByObstacle":
			return "¡Tu vehículo necesita más blindaje!"
		&"ByCorner":
			return "¡No tomaste la curva a tiempo!"
		_:
			return fallback if not fallback.is_empty() else "¡Vehículo destruido!"
