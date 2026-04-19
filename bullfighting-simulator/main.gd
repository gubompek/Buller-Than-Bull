extends Node2D

# UI References
@onready var time_label = $CanvasLayer/UI/TimeLabel
@onready var message_label = $CanvasLayer/UI/MessageLabel
@onready var swing_button = $CanvasLayer/UI/SwingButton
@onready var dodge_button = $CanvasLayer/UI/DodgeButton
@onready var replay_button = $CanvasLayer/UI/ReplayButton
@onready var tutorial_overlay = $CanvasLayer/UI/TutorialOverlay
@onready var music_toggle = $CanvasLayer/UI/MusicToggle
@onready var sfx_toggle = $CanvasLayer/UI/SfxToggle

# Audio References
@onready var sfx_hover = $Audio/SfxHover
@onready var sfx_press = $Audio/SfxPress
@onready var sfx_tick = $Audio/SfxTick
@onready var sfx_swing = $Audio/SfxSwing
@onready var sfx_dodge = $Audio/SfxDodge
@onready var sfx_bull_ready = $Audio/SfxBullReady
@onready var sfx_bull_dash = $Audio/SfxBullDash
@onready var sfx_bull_dodged = $Audio/SfxBullDodged
@onready var sfx_crash = $Audio/SfxCrash

# Node References
@onready var game_timer = $GameTimer
@onready var bull_timer = $BullActionTimer
@onready var player_hand = $PlayerHand
@onready var bull = $Bull 
@onready var camera = $Camera2D 

# Game States
enum BullState { IDLE, TELEGRAPH, DASHING, RETURNING }
var current_bull_state = BullState.IDLE

var has_swung = false
var is_dodging = false
var game_active = false
var is_doomed = false 

# New Features Variables
var tutorial_active = true
var shake_strength = 0.0
var last_second_tick = 20
func _ready():
	# --- Sync Mute Toggles with Global AudioServer ---
	var music_bus_idx = AudioServer.get_bus_index("Music")
	var sfx_bus_idx = AudioServer.get_bus_index("SFX")
	
	# Add 'not' here as well! 
	music_toggle.set_pressed_no_signal(not AudioServer.is_bus_mute(music_bus_idx))
	sfx_toggle.set_pressed_no_signal(not AudioServer.is_bus_mute(sfx_bus_idx))
	# ------------------------------------------------------
	
	# ... the rest of your _ready() function stays exactly the same ...
	# UI Button Shortcuts
	var x_key = InputEventKey.new()
	x_key.keycode = KEY_X
	swing_button.shortcut = Shortcut.new()
	swing_button.shortcut.events = [x_key]
	
	var z_key = InputEventKey.new()
	z_key.keycode = KEY_Z
	dodge_button.shortcut = Shortcut.new()
	dodge_button.shortcut.events = [z_key]
	
	var space_key = InputEventKey.new()
	space_key.keycode = KEY_SPACE
	replay_button.shortcut = Shortcut.new()
	replay_button.shortcut.events = [space_key]

	# Connect core logic
	swing_button.pressed.connect(_on_swing_pressed)
	dodge_button.pressed.connect(_on_dodge_pressed)
	replay_button.pressed.connect(_on_replay_pressed)
	game_timer.timeout.connect(_on_game_timer_timeout)
	bull_timer.timeout.connect(_on_bull_timer_timeout)
	
	# Connect Mute Toggles
	music_toggle.toggled.connect(_on_music_toggled)
	sfx_toggle.toggled.connect(_on_sfx_toggled)
	
	# Connect automated Hover/Press SFX to ALL buttons
	var all_buttons = [swing_button, dodge_button, replay_button, music_toggle, sfx_toggle]
	for btn in all_buttons:
		btn.mouse_entered.connect(func(): sfx_hover.play())
		btn.pressed.connect(func(): sfx_press.play())

	# Show tutorial first
	tutorial_overlay.show()
	time_label.add_theme_color_override("font_color", Color.WHITE)
func _input(event):
	# Dismiss tutorial on ANY key or mouse click
	if tutorial_active and (event is InputEventKey or event is InputEventMouseButton) and event.pressed:
		tutorial_active = false
		tutorial_overlay.hide()
		start_game()

func _process(delta):
	# --- CAMERA SWAY & SHAKE MATH ---
	var mouse_pos = get_viewport().get_mouse_position()
	var custom_center = Vector2(568.0, 332.0)
	var screen_half_size = get_viewport_rect().size / 2.0
	
	var offset_from_center = (mouse_pos - custom_center) / screen_half_size
	var target_cam_pos = custom_center + (offset_from_center * 30.0) 
	
	# Apply Screen Shake if active
	if shake_strength > 0.1:
		target_cam_pos += Vector2(randf_range(-shake_strength, shake_strength), randf_range(-shake_strength, shake_strength))
		shake_strength = lerp(shake_strength, 0.0, 5.0 * delta) # Fade shake out
		
	camera.position = camera.position.lerp(target_cam_pos, 5.0 * delta)
	# -------------------------------

	if game_active:
		var current_time = game_timer.time_left
		time_label.text = str(snapped(current_time, 0.1)) + "s"
		
		# 8-Second Warning Logic
		var current_second = ceil(current_time)
		if current_second <= 8:
			time_label.add_theme_color_override("font_color", Color.YELLOW)
			if current_second < last_second_tick:
				sfx_tick.play()
				last_second_tick = current_second
		
		var target_pos = get_global_mouse_position()
		target_pos.x = max(target_pos.x, 350.0)
		target_pos.y = max(target_pos.y, -130.0)
		player_hand.global_position = player_hand.global_position.lerp(target_pos, 15.0 * delta)

# --- MUTE CONTROLS ---
func _on_music_toggled(button_pressed: bool):
	var bus_idx = AudioServer.get_bus_index("Music")
	# If pressed is true, mute is false. If pressed is false, mute is true.
	AudioServer.set_bus_mute(bus_idx, not button_pressed) 

func _on_sfx_toggled(button_pressed: bool):
	var bus_idx = AudioServer.get_bus_index("SFX")
	# Same inverted logic for SFX
	AudioServer.set_bus_mute(bus_idx, not button_pressed)
	
func set_message(text: String, color: Color = Color.WHITE):
	message_label.text = text
	if message_label.label_settings == null:
		message_label.label_settings = LabelSettings.new()
		message_label.label_settings.outline_size = 4 
	message_label.label_settings.outline_color = color

func trigger_screen_shake(intensity: float = 40.0):
	shake_strength = intensity

func start_game():
	game_active = true
	is_doomed = false
	swing_button.disabled = false
	dodge_button.disabled = false
	last_second_tick = 20
	
	game_timer.start(20.0)
	start_bull_cycle()

# --- INPUT HANDLING ---

func _on_swing_pressed():
	if not game_active or is_doomed or current_bull_state == BullState.RETURNING: return
	
	sfx_swing.play() # Action sound
	
	if current_bull_state == BullState.TELEGRAPH:
		has_swung = true
		set_message("Swung! Get ready to dodge!", Color.ORANGE)
	elif current_bull_state == BullState.IDLE:
		trigger_punishment_dash("Swung too early! You lost your balance!")

func _on_dodge_pressed():
	if not game_active or is_doomed or current_bull_state == BullState.RETURNING: return
	
	sfx_dodge.play() # Action sound
	
	if current_bull_state == BullState.DASHING or current_bull_state == BullState.TELEGRAPH:
		if has_swung:
			is_dodging = true
			set_message("Dodged!", Color.GREEN)
		else:
			trigger_punishment_dash("Tried to dodge without swinging! You tripped!")
	elif current_bull_state == BullState.IDLE:
		trigger_punishment_dash("Dodged at nothing! You fell over!")

# --- BULL STATE MACHINE ---

func start_bull_cycle():
	if not game_active: return
	
	current_bull_state = BullState.IDLE
	set_message("Watch the bull...", Color.WHITE)
	has_swung = false
	is_dodging = false
	is_doomed = false
	bull_timer.start(randf_range(1.0, 3.0))

func _on_bull_timer_timeout():
	if not game_active: return
	
	match current_bull_state:
		BullState.IDLE:
			current_bull_state = BullState.TELEGRAPH
			sfx_bull_ready.play() # Bull sound
			set_message("Bull is preparing to dash! SWING NOW!", Color.YELLOW)
			bull.animate_telegraph(1.0)
			bull_timer.start(1.0) 
			
		BullState.TELEGRAPH:
			current_bull_state = BullState.DASHING
			sfx_bull_dash.play() # Bull sound
			bull.animate_dash(0.5)
			
			if not has_swung:
				is_doomed = true
				set_message("You froze! The bull is charging!", Color.RED)
			else:
				set_message("BULL DASHING! DODGE!", Color.RED)
				
			bull_timer.start(0.5) 
			
		BullState.DASHING:
			if is_doomed or not is_dodging:
				game_over("The bull crushed you!")
			else:
				current_bull_state = BullState.RETURNING
				sfx_bull_dodged.play() # Bull sound
				set_message("Olé!", Color.GREEN)
				bull.animate_dodged(1.5)
				
				await get_tree().create_timer(1.5).timeout
				if game_active and not is_doomed:
					start_bull_cycle()

# --- FAILURE LOGIC ---

func trigger_punishment_dash(reason: String):
	game_timer.stop() 
	bull_timer.stop()
	
	is_doomed = true
	swing_button.disabled = true
	dodge_button.disabled = true
	set_message(reason, Color.RED)
	
	current_bull_state = BullState.DASHING
	sfx_bull_dash.play() # Bull sound
	bull.animate_dash(0.5)
	
	bull_timer.start(0.5)

# --- WIN/LOSS/REPLAY LOGIC ---
func game_over(reason: String):
	game_active = false
	game_timer.stop()
	bull_timer.stop()
	
	sfx_crash.play()
	trigger_screen_shake(60.0) 
	
	# NEW: Reset the streak if they die!
	Global.win_count = 0 
	
	set_message("GAME OVER: " + reason + "[Press Space to replay]", Color.DARK_RED)
	swing_button.disabled = true
	dodge_button.disabled = true
	bull.freeze_on_dash()
	
func _on_game_timer_timeout():
	if game_active and not is_doomed:
		game_active = false
		bull_timer.stop()
		time_label.text = "0.0s"
		
		# --- NEW: WIN COUNT & AUDIO ---
		Global.win_count += 1
		
		# Display the win count dynamically
		set_message("YOU SURVIVED! WINNING STREAK: " + str(Global.win_count) + "[Press Space to replay]", Color.GOLD)
		# ------------------------------
		
		swing_button.disabled = true
		dodge_button.disabled = true
		
func _on_replay_pressed():
	# 1. Clear/Stop the currently playing music
	BackgroundMusic.stop() 
	
	# 2. Reload the scene
	get_tree().reload_current_scene()
