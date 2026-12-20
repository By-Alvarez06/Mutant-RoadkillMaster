class_name MainMenu
extends CanvasLayer

## Main offline entry menu rendered over the live 3D vehicle preview.

signal play_pressed(use_bounty_hunter: bool)
signal garage_pressed()
signal missions_pressed()
signal settings_pressed()

@onready var safe_root: MarginContainer = $SafeRoot
@onready var balance_label: Label = $SafeRoot/VBox/TopBar/BalanceLabel
@onready var vehicle_label: Label = $SafeRoot/VBox/CenterBox/VehicleLabel
@onready var bounty_check: CheckBox = $SafeRoot/VBox/CenterBox/BountyCheck
@onready var btn_play: Button = $SafeRoot/VBox/CenterBox/BtnPlay
@onready var btn_garage: Button = $SafeRoot/VBox/CenterBox/SubButtons/BtnGarage
@onready var btn_missions: Button = $SafeRoot/VBox/CenterBox/SubButtons/BtnMissions
@onready var btn_settings: Button = $SafeRoot/VBox/CenterBox/SubButtons/BtnSettings


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	UiLayoutHelper.apply_safe_area(safe_root, 24, 18)

	btn_play.pressed.connect(func() -> void:
		var use_bounty: bool = bounty_check.visible and bounty_check.button_pressed
		play_pressed.emit(use_bounty)
	)
	btn_garage.pressed.connect(func() -> void: garage_pressed.emit())
	btn_missions.pressed.connect(func() -> void: missions_pressed.emit())
	btn_settings.pressed.connect(func() -> void: settings_pressed.emit())
	EventBus.profile_updated.connect(refresh)
	refresh()


func refresh() -> void:
	if not is_node_ready():
		return
	var sc: int = SaveManager.get_sc()
	var stars: int = SaveManager.get_stars()
	var best_m: float = SaveManager.get_best_distance()
	var doubler_tag: String = "  |  2x SC ACTIVE" if SaveManager.is_coin_doubler_owned() else ""
	balance_label.text = "%d SC   |   %d Stars   |   Best: %.1f m (%.2f mi)%s" % [sc, stars, best_m, best_m / 1609.34, doubler_tag]

	var eq_id: StringName = SaveManager.get_equipped_vehicle_id()
	var v_data: Dictionary = DataManager.get_vehicle_data(eq_id)
	var v_name: String = str(v_data.get("display_name", String(eq_id)))
	var v_hp: int = int(v_data.get("max_hp", 2))
	vehicle_label.text = "Equipped: %s (%d HP Armor)" % [v_name, v_hp]

	var bh_cnt: int = SaveManager.get_item_count(&"bounty_hunter")
	bounty_check.visible = (bh_cnt > 0)
	bounty_check.text = "Use Bounty Hunter 3x SC (%d left)" % bh_cnt
	if bh_cnt <= 0:
		bounty_check.button_pressed = false
