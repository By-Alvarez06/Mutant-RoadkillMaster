class_name GarageMenu
extends CanvasLayer

## Offline Garage with Vehicles (8), Upgrades (6 trees Lv1..6), and Items/Consumables tabs.

signal back_pressed()
signal vehicle_equipped(vehicle_id: StringName)

enum Tab {
	VEHICLES = 0,
	UPGRADES = 1,
	ITEMS = 2,
}

var current_tab: Tab = Tab.VEHICLES

@onready var safe_root: MarginContainer = $SafeRoot
@onready var balance_label: Label = $SafeRoot/Panel/Margin/VBox/Header/BalanceLabel
@onready var btn_back: Button = $SafeRoot/Panel/Margin/VBox/Header/BtnBack
@onready var btn_tab_vehicles: Button = $SafeRoot/Panel/Margin/VBox/TabBar/BtnVehicles
@onready var btn_tab_upgrades: Button = $SafeRoot/Panel/Margin/VBox/TabBar/BtnUpgrades
@onready var btn_tab_items: Button = $SafeRoot/Panel/Margin/VBox/TabBar/BtnItems
@onready var list_box: VBoxContainer = $SafeRoot/Panel/Margin/VBox/Scroll/ListContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	UiLayoutHelper.apply_safe_area(safe_root, 20, 16)
	btn_back.pressed.connect(func() -> void: back_pressed.emit())
	btn_tab_vehicles.pressed.connect(func() -> void: _switch_tab(Tab.VEHICLES))
	btn_tab_upgrades.pressed.connect(func() -> void: _switch_tab(Tab.UPGRADES))
	btn_tab_items.pressed.connect(func() -> void: _switch_tab(Tab.ITEMS))
	EventBus.profile_updated.connect(func() -> void:
		if visible:
			refresh()
	)


func open_garage(initial_tab: int = Tab.VEHICLES) -> void:
	current_tab = clampi(initial_tab, Tab.VEHICLES, Tab.ITEMS) as Tab
	visible = true
	refresh()


func refresh() -> void:
	if not is_node_ready():
		return
	balance_label.text = "%d Monedas  |  %d ★" % [SaveManager.get_sc(), SaveManager.get_stars()]
	btn_tab_vehicles.disabled = (current_tab == Tab.VEHICLES)
	btn_tab_upgrades.disabled = (current_tab == Tab.UPGRADES)
	btn_tab_items.disabled = (current_tab == Tab.ITEMS)

	for child: Node in list_box.get_children():
		child.queue_free()

	match current_tab:
		Tab.VEHICLES:
			_build_vehicles_tab()
		Tab.UPGRADES:
			_build_upgrades_tab()
		Tab.ITEMS:
			_build_items_tab()


func _switch_tab(t: Tab) -> void:
	current_tab = t
	refresh()


func _build_vehicles_tab() -> void:
	var eq_id: StringName = SaveManager.get_equipped_vehicle_id()
	for v_id: StringName in DataManager.get_all_vehicle_ids():
		var v: Dictionary = DataManager.get_vehicle_data(v_id)
		var eco: Dictionary = DataManager.get_vehicle_economy(v_id)
		var v_name: String = str(v.get("display_name", String(v_id)))
		var max_hp: int = int(v.get("max_hp", 2))
		var base_spd: float = float(v.get("base_speed", 40.0))
		var buff: String = " | Pasiva: Medidor x1.5" if str(v.get("passive_buff", "")) == "fast_meter_fill" else ""
		var ui_ind: Dictionary = v.get("ui_indicators", {}) as Dictionary

		var row: HBoxContainer = _make_card_row()
		var info: VBoxContainer = VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title: Label = Label.new()
		title.text = "%s (Blindaje %d, Vel. %.0f m/s%s)" % [v_name, max_hp, base_spd, buff]
		var stats_lbl: Label = Label.new()
		stats_lbl.text = "VEL %d%%   |   MAN %d%%   |   BLI %d%%" % [
			int(roundf(float(ui_ind.get("speed", 0.5)) * 100.0)),
			int(roundf(float(ui_ind.get("handling", 0.5)) * 100.0)),
			int(roundf(float(ui_ind.get("armor", 0.25)) * 100.0)),
		]
		info.add_child(title)
		info.add_child(stats_lbl)
		row.add_child(info)

		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(180, 42)
		if SaveManager.is_vehicle_unlocked(v_id):
			if v_id == eq_id:
				btn.text = "EQUIPADO"
				btn.disabled = true
			else:
				btn.text = "Equipar"
				btn.pressed.connect(func() -> void:
					if SaveManager.equip_vehicle(v_id):
						vehicle_equipped.emit(v_id)
						refresh()
				)
		else:
			var check: Dictionary = SaveManager.can_buy_vehicle(v_id)
			var req_stars: int = int(eco.get("req_stars", 0))
			var cost_sc: int = int(eco.get("cost_sc", 0))
			if str(check.get("reason", "")) == "stars":
				btn.text = "Requiere %d ★" % req_stars
				btn.disabled = true
			else:
				btn.text = "Comprar (%d)" % cost_sc
				btn.disabled = not bool(check.get("ok", false))
				btn.pressed.connect(func() -> void:
					if SaveManager.buy_vehicle(v_id):
						vehicle_equipped.emit(v_id)
						refresh()
				)
		row.add_child(btn)


func _build_upgrades_tab() -> void:
	var trees: Array = DataManager.get_economy_config().get("upgrade_trees", []) as Array
	for t_var: Variant in trees:
		var t: Dictionary = t_var as Dictionary
		var tid: StringName = StringName(str(t.get("id", "")))
		var cur_lvl: int = SaveManager.get_upgrade_level(tid)
		var next_cost: int = SaveManager.get_next_upgrade_cost(tid)

		var row: HBoxContainer = _make_card_row()
		var info: VBoxContainer = VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title: Label = Label.new()
		title.text = "%s  —  Nv. %d / 6" % [str(t.get("display_name", tid)), cur_lvl]
		var desc: Label = Label.new()
		desc.text = "%s (%s)" % [str(t.get("description", "")), _upgrade_stat_preview(tid, cur_lvl)]
		info.add_child(title)
		info.add_child(desc)
		row.add_child(info)

		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(180, 42)
		if cur_lvl >= 6 or next_cost < 0:
			btn.text = "NIVEL MÁX."
			btn.disabled = true
		else:
			btn.text = "Mejorar (%d)" % next_cost
			btn.disabled = (SaveManager.get_sc() < next_cost)
			btn.pressed.connect(func() -> void:
				if SaveManager.buy_upgrade(tid):
					refresh()
			)
		row.add_child(btn)


func _build_items_tab() -> void:
	var items: Array = DataManager.get_economy_config().get("items", []) as Array
	for i_var: Variant in items:
		var item: Dictionary = i_var as Dictionary
		var iid: StringName = StringName(str(item.get("id", "")))
		var cost_sc: int = int(item.get("cost_sc", 0))
		var is_perm: bool = bool(item.get("permanent", false))
		var owned_cnt: int = SaveManager.get_item_count(iid)

		var row: HBoxContainer = _make_card_row()
		var info: VBoxContainer = VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title: Label = Label.new()
		var owned_str: String = ("ADQUIRIDO" if owned_cnt > 0 else "No adquirido") if is_perm else ("En inventario: %d" % owned_cnt)
		title.text = "%s  —  %s" % [str(item.get("display_name", iid)), owned_str]
		var desc: Label = Label.new()
		desc.text = str(item.get("description", ""))
		info.add_child(title)
		info.add_child(desc)
		row.add_child(info)

		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(180, 42)
		if is_perm and owned_cnt > 0:
			btn.text = "ADQUIRIDO"
			btn.disabled = true
		else:
			btn.text = "Comprar (%d)" % cost_sc
			btn.disabled = (SaveManager.get_sc() < cost_sc)
			btn.pressed.connect(func() -> void:
				if SaveManager.buy_item(iid):
					refresh()
			)
		row.add_child(btn)


func _make_card_row() -> HBoxContainer:
	var panel: PanelContainer = PanelContainer.new()
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 8)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	margin.add_child(row)
	panel.add_child(margin)
	list_box.add_child(panel)
	return row


func _upgrade_stat_preview(tree_id: StringName, lvl: int) -> String:
	match tree_id:
		&"in_car_weapon":
			var d: Dictionary = DataManager.get_in_car_weapon_level(lvl)
			return "%d daño, %d balas" % [int(d.get("damage", 10)), int(d.get("ammo", 20))]
		&"on_car_weapon":
			var d2: Dictionary = DataManager.get_on_car_weapon_level(lvl)
			return "%d daño, %d balas, %.0f RPM" % [int(d2.get("damage", 12)), int(d2.get("ammo", 55)), float(d2.get("rpm", 360))]
		&"nitro_box":
			var d3: Dictionary = DataManager.get_nitrogen_level(lvl)
			return "%.1fs, x%.1f vel." % [float(d3.get("duration_sec", 7.0)), float(d3.get("speed_mult", 1.0))]
		&"shock":
			var d4: Dictionary = DataManager.get_shock_level(lvl)
			return "%.0f daño, %.1fs" % [float(d4.get("damage", 9.0)), float(d4.get("duration_sec", 4.0))]
		&"money_bag":
			return "+%d Monedas" % DataManager.get_coin_bag_amount(lvl)
		&"repair_kit":
			var d5: Dictionary = DataManager.get_repair_kit_level(lvl)
			return "Cada %d giros" % int(d5.get("interval_activations", 10))
		_:
			return "Nv. %d" % lvl
