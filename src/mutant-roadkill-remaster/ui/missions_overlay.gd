class_name MissionsOverlay
extends CanvasLayer

## Displays the 3 active missions with live progress bars and SC/Stars rewards.

signal close_pressed()

@onready var safe_root: MarginContainer = $SafeRoot
@onready var list_box: VBoxContainer = $SafeRoot/Center/Panel/Margin/VBox/MissionsList
@onready var btn_close: Button = $SafeRoot/Center/Panel/Margin/VBox/BtnClose


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	UiLayoutHelper.apply_safe_area(safe_root, 20, 16)
	btn_close.pressed.connect(func() -> void:
		visible = false
		close_pressed.emit()
	)
	EventBus.mission_progress_updated.connect(func(_arr: Array) -> void:
		if visible:
			refresh()
	)


func open_missions() -> void:
	visible = true
	refresh()


func refresh() -> void:
	if not is_node_ready():
		return
	for child: Node in list_box.get_children():
		child.queue_free()

	for m: Dictionary in MissionManager.get_active_missions():
		var card: PanelContainer = PanelContainer.new()
		var margin: MarginContainer = MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 12)
		margin.add_theme_constant_override("margin_top", 8)
		margin.add_theme_constant_override("margin_right", 12)
		margin.add_theme_constant_override("margin_bottom", 8)
		var vb: VBoxContainer = VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)

		var top: HBoxContainer = HBoxContainer.new()
		var title: Label = Label.new()
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.text = "%s — %s" % [str(m.get("title", "")), str(m.get("description", ""))]
		var reward: Label = Label.new()
		reward.text = "+%d Monedas  +%d ★" % [int(m.get("reward_sc", 0)), int(m.get("reward_stars", 0))]
		top.add_child(title)
		top.add_child(reward)

		var bar: ProgressBar = ProgressBar.new()
		bar.max_value = maxf(1.0, float(m.get("target", 1.0)))
		bar.value = float(m.get("progress", 0.0))

		vb.add_child(top)
		vb.add_child(bar)
		margin.add_child(vb)
		card.add_child(margin)
		list_box.add_child(card)
