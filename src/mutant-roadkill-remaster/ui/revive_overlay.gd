class_name ReviveOverlay
extends CanvasLayer

## 9-second Continue/Revive prompt using Revive Pack or escalated SC cost (100 / 250 / 1,000 SC).

signal revive_confirmed()
signal revive_declined()

var _timer: float = 0.0
var _active: bool = false

@onready var safe_root: MarginContainer = $SafeRoot
@onready var countdown_label: Label = $SafeRoot/Center/Panel/Margin/VBox/CountdownLabel
@onready var balance_label: Label = $SafeRoot/Center/Panel/Margin/VBox/BalanceLabel
@onready var btn_revive: Button = $SafeRoot/Center/Panel/Margin/VBox/ButtonRow/BtnRevive
@onready var btn_skip: Button = $SafeRoot/Center/Panel/Margin/VBox/ButtonRow/BtnSkip


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	UiLayoutHelper.apply_safe_area(safe_root, 20, 16)
	btn_revive.pressed.connect(_on_revive_pressed)
	btn_skip.pressed.connect(_on_skip_pressed)
	EventBus.revive_prompt_opened.connect(_on_revive_prompt_opened)
	EventBus.run_started.connect(func(_id: StringName) -> void:
		_active = false
		visible = false
	)


func _process(delta: float) -> void:
	if not _active or not visible:
		return
	_timer = maxf(0.0, _timer - delta)
	countdown_label.text = "%.1f s" % _timer
	if _timer <= 0.0:
		_active = false
		visible = false
		revive_declined.emit()


func _on_revive_prompt_opened(cost_sc: int, has_item: bool, countdown_sec: float) -> void:
	_timer = maxf(1.0, countdown_sec)
	_active = true
	countdown_label.text = "%.1f s" % _timer
	balance_label.text = "Saldo: %d Monedas  |  Kits de Revivir: %d" % [SaveManager.get_sc(), SaveManager.get_item_count(&"revive")]
	if has_item:
		btn_revive.text = "Usar Kit de Revivir (%d)" % SaveManager.get_item_count(&"revive")
	else:
		btn_revive.text = "Revivir (%d Monedas)" % cost_sc
	visible = true


func _on_revive_pressed() -> void:
	if not _active:
		return
	_active = false
	visible = false
	revive_confirmed.emit()


func _on_skip_pressed() -> void:
	if not _active:
		return
	_active = false
	visible = false
	revive_declined.emit()
