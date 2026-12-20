class_name SettingsMenu
extends CanvasLayer

## Settings screen persisting controls, touch opacity, graphics quality, tilt, audio, haptics, and debug overlay.

signal close_pressed()
signal debug_overlay_toggled(enabled: bool)

const QUALITY_KEYS: Array[StringName] = [&"low", &"medium", &"high"]

var _syncing_ui: bool = false

@onready var safe_root: MarginContainer = $SafeRoot
@onready var mode_option: OptionButton = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/ModeRow/ModeOption
@onready var touch_opacity_slider: HSlider = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/TouchOpacityRow/TouchOpacitySlider
@onready var touch_opacity_value: Label = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/TouchOpacityRow/TouchOpacityValue
@onready var quality_option: OptionButton = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/QualityRow/QualityOption
@onready var sens_slider: HSlider = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/SensRow/SensSlider
@onready var sens_value_label: Label = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/SensRow/SensValue
@onready var invert_check: CheckBox = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/InvertCheck
@onready var btn_calibrate: Button = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/BtnCalibrate
@onready var vol_slider: HSlider = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/VolRow/VolSlider
@onready var vol_value_label: Label = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/VolRow/VolValue
@onready var music_slider: HSlider = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/MusicRow/MusicSlider
@onready var music_value_label: Label = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/MusicRow/MusicValue
@onready var mute_check: CheckBox = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/AudioChecksRow/MuteCheck
@onready var music_mute_check: CheckBox = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/AudioChecksRow/MusicMuteCheck
@onready var haptics_check: CheckBox = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/HapticsCheck
@onready var debug_check: CheckBox = $SafeRoot/Center/Panel/Margin/RootVBox/Scroll/VBox/DebugCheck
@onready var btn_close: Button = $SafeRoot/Center/Panel/Margin/RootVBox/BtnClose


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	UiLayoutHelper.apply_safe_area(safe_root, 20, 16)

	mode_option.clear()
	mode_option.add_item("Inclinación (Acelerómetro)", InputManager.ControlMode.TILT)
	mode_option.add_item("Botones Táctiles", InputManager.ControlMode.TOUCH_BUTTONS)
	mode_option.add_item("Teclado", InputManager.ControlMode.KEYBOARD)

	quality_option.clear()
	quality_option.add_item("Baja (Ahorro batería)", 0)
	quality_option.add_item("Media (Equilibrada)", 1)
	quality_option.add_item("Alta (Nítida)", 2)

	mode_option.item_selected.connect(func(idx: int) -> void:
		if not _syncing_ui:
			SaveManager.set_setting("control_mode", mode_option.get_item_id(idx))
	)
	touch_opacity_slider.value_changed.connect(func(val: float) -> void:
		_update_touch_opacity_label(val)
		if not _syncing_ui:
			SaveManager.set_setting("touch_buttons_opacity", val)
	)
	quality_option.item_selected.connect(func(idx: int) -> void:
		if not _syncing_ui:
			var q_idx: int = clampi(quality_option.get_item_id(idx), 0, QUALITY_KEYS.size() - 1)
			SaveManager.set_setting("graphics_quality", String(QUALITY_KEYS[q_idx]))
	)
	sens_slider.value_changed.connect(func(val: float) -> void:
		sens_value_label.text = "%.2fx" % val
		if not _syncing_ui:
			SaveManager.set_setting("tilt_sensitivity", val)
	)
	invert_check.toggled.connect(func(pressed: bool) -> void:
		if not _syncing_ui:
			SaveManager.set_setting("tilt_invert", pressed)
	)
	btn_calibrate.pressed.connect(func() -> void:
		InputManager.calibrate_tilt()
		SaveManager.set_setting("tilt_neutral_offset", InputManager.get_tilt_neutral_offset())
	)
	vol_slider.value_changed.connect(func(val: float) -> void:
		vol_value_label.text = "%d%%" % int(roundf(val * 100.0))
		if not _syncing_ui:
			SaveManager.set_setting("sfx_volume", val)
	)
	music_slider.value_changed.connect(func(val: float) -> void:
		music_value_label.text = "%d%%" % int(roundf(val * 100.0))
		if not _syncing_ui:
			SaveManager.set_setting("music_volume", val)
	)
	mute_check.toggled.connect(func(pressed: bool) -> void:
		if not _syncing_ui:
			SaveManager.set_setting("sfx_muted", pressed)
	)
	music_mute_check.toggled.connect(func(pressed: bool) -> void:
		if not _syncing_ui:
			SaveManager.set_setting("music_muted", pressed)
	)
	haptics_check.toggled.connect(func(pressed: bool) -> void:
		if not _syncing_ui:
			SaveManager.set_setting("haptics_enabled", pressed)
	)
	debug_check.toggled.connect(func(pressed: bool) -> void:
		if not _syncing_ui:
			SaveManager.set_setting("debug_overlay_enabled", pressed)
			debug_overlay_toggled.emit(pressed)
			EventBus.debug_overlay_changed.emit(pressed)
	)
	btn_close.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		visible = false
		close_pressed.emit()
	)
	refresh_from_save()


func open_settings() -> void:
	refresh_from_save()
	visible = true


func refresh_from_save() -> void:
	if not is_node_ready():
		return
	_syncing_ui = true
	var mode_id: int = InputManager.get_control_mode()
	for idx: int in range(mode_option.item_count):
		if mode_option.get_item_id(idx) == mode_id:
			mode_option.select(idx)
			break

	var op: float = clampf(float(SaveManager.get_setting("touch_buttons_opacity", 0.45)), 0.0, 1.0)
	touch_opacity_slider.value = op
	_update_touch_opacity_label(op)

	var q_str: String = str(SaveManager.get_setting("graphics_quality", "medium"))
	var q_sel: int = QUALITY_KEYS.find(StringName(q_str))
	quality_option.select(q_sel if q_sel >= 0 else 1)

	var sens: float = float(SaveManager.get_setting("tilt_sensitivity", 1.0))
	sens_slider.value = sens
	sens_value_label.text = "%.2fx" % sens
	invert_check.button_pressed = bool(SaveManager.get_setting("tilt_invert", false))
	var vol: float = float(SaveManager.get_setting("sfx_volume", 1.0))
	vol_slider.value = vol
	vol_value_label.text = "%d%%" % int(roundf(vol * 100.0))
	var m_vol: float = float(SaveManager.get_setting("music_volume", 0.65))
	music_slider.value = m_vol
	music_value_label.text = "%d%%" % int(roundf(m_vol * 100.0))
	mute_check.button_pressed = bool(SaveManager.get_setting("sfx_muted", false))
	music_mute_check.button_pressed = bool(SaveManager.get_setting("music_muted", false))
	haptics_check.button_pressed = bool(SaveManager.get_setting("haptics_enabled", true))
	debug_check.button_pressed = bool(SaveManager.get_setting("debug_overlay_enabled", false))
	_syncing_ui = false


func _update_touch_opacity_label(val: float) -> void:
	var pct: int = int(roundf(clampf(val, 0.0, 1.0) * 100.0))
	touch_opacity_value.text = "Invisible (0%)" if pct == 0 else "%d%%" % pct
