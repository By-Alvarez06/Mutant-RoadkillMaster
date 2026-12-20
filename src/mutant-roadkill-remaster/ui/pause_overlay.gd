class_name PauseOverlay
extends CanvasLayer

## In-run pause dialog suspending simulation cleanly until Resume, Restart, or Main Menu.

signal resume_pressed()
signal missions_pressed()
signal settings_pressed()
signal restart_pressed()
signal main_menu_pressed()

@onready var safe_root: MarginContainer = $SafeRoot
@onready var btn_resume: Button = $SafeRoot/Center/Panel/Margin/VBox/BtnResume
@onready var btn_missions: Button = $SafeRoot/Center/Panel/Margin/VBox/BtnMissions
@onready var btn_settings: Button = $SafeRoot/Center/Panel/Margin/VBox/BtnSettings
@onready var btn_restart: Button = $SafeRoot/Center/Panel/Margin/VBox/BtnRestart
@onready var btn_main_menu: Button = $SafeRoot/Center/Panel/Margin/VBox/BtnMainMenu


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	UiLayoutHelper.apply_safe_area(safe_root, 20, 16)
	btn_resume.pressed.connect(func() -> void: resume_pressed.emit())
	btn_missions.pressed.connect(func() -> void: missions_pressed.emit())
	btn_settings.pressed.connect(func() -> void: settings_pressed.emit())
	btn_restart.pressed.connect(func() -> void: restart_pressed.emit())
	btn_main_menu.pressed.connect(func() -> void: main_menu_pressed.emit())
