class_name GameOverOverlay
extends CanvasLayer

## Run summary overlay shown after player crash with Play Again action.

signal play_again_pressed()

@onready var root_panel: PanelContainer = $CenterContainer/Panel
@onready var headline_label: Label = $CenterContainer/Panel/Margin/VBox/HeadlineLabel
@onready var stats_label: Label = $CenterContainer/Panel/Margin/VBox/StatsLabel
@onready var btn_play_again: Button = $CenterContainer/Panel/Margin/VBox/ButtonRow/BtnPlayAgain
@onready var btn_garage: Button = $CenterContainer/Panel/Margin/VBox/ButtonRow/BtnGarage


func _ready() -> void:
	visible = false
	btn_play_again.pressed.connect(func() -> void: play_again_pressed.emit())
	btn_garage.disabled = true
	EventBus.run_started.connect(_on_run_started)
	EventBus.run_ended.connect(_on_run_ended)


func _on_run_started(_vehicle_id: StringName) -> void:
	visible = false


func _on_run_ended(summary: Dictionary) -> void:
	var headline: String = str(summary.get("headline", "Wrecked!"))
	var dist_m: float = float(summary.get("distance_meters", 0.0))
	var dist_mi: float = float(summary.get("distance_miles", 0.0))
	var best_m: float = float(summary.get("best_distance_meters", 0.0))
	var kills: int = int(summary.get("kills", 0))
	var max_combo: int = int(summary.get("max_combo", 0))
	var coins: int = int(summary.get("coins", 0))

	headline_label.text = headline
	stats_label.text = (
		"Distance: %.1f m (%.2f mi)\n"
		+ "Session Best: %.1f m (%.2f mi)\n"
		+ "Mutants Killed: %d\n"
		+ "Max Combo: %dx\n"
		+ "Coins Earned: %d SC"
	) % [dist_m, dist_mi, best_m, best_m / 1609.34, kills, max_combo, coins]
	visible = true
