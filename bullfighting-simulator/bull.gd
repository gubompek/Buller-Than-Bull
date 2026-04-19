extends Node2D

@onready var sprite = $Sprite
@onready var shadow = $Shadow



var original_scale = Vector2.ONE
var start_position = Vector2.ZERO
var screen_width = 0.0

var breathing_tween: Tween
# Add these under your other variables at the top
var dash_tween: Tween 
var dodge_tween: Tween 
var is_returning = false # NEW: Acts as a lock to prevent multiple dodge animations

func _ready():
	original_scale = scale 
	start_position = global_position
	screen_width = get_viewport_rect().size.x
	
	start_breathing()

# --- BREATHING (IDLE) ---

func start_breathing():
	stop_breathing()
	sprite.scale = Vector2.ONE 
	
	sprite.play("default") 
	
	breathing_tween = create_tween().set_loops()
	breathing_tween.tween_property(sprite, "scale:y", 1.02, 0.7).set_trans(Tween.TRANS_SINE)
	breathing_tween.tween_property(sprite, "scale:y", 0.98, 0.7).set_trans(Tween.TRANS_SINE)

func stop_breathing():
	if breathing_tween and breathing_tween.is_valid():
		breathing_tween.kill()

# --- ANIMATION FUNCTIONS ---

func animate_telegraph(time_window: float):
	stop_breathing()
	var tween = create_tween()
	tween.tween_property(sprite, "scale", Vector2(1.1, 0.8), time_window)\
		.set_trans(Tween.TRANS_SINE)\
		.set_ease(Tween.EASE_OUT)

func animate_dash(dash_time: float):
	stop_breathing()
	sprite.play("dash")
	
	# Kill any running dash tween to prevent glitches
	if dash_tween and dash_tween.is_valid():
		dash_tween.kill()
		
	dash_tween = create_tween()
	
	# 1. ACCELERATING STRETCH: 
	# TRANS_CUBIC and EASE_IN make it start slow and accelerate incredibly fast.
	dash_tween.tween_property(sprite, "scale", Vector2(original_scale.x * 5.0, original_scale.y * 5.0), dash_time * 0.6)\
		.set_trans(Tween.TRANS_CUBIC)\
		.set_ease(Tween.EASE_IN)
		
	## 2. SNAP BACK: 
	## Once the dash hits, snap back to normal size. 
	## TRANS_ELASTIC gives it a nice "wobble" like a spring settling into place.
	#dash_tween.tween_property(sprite, "scale", original_scale, dash_time * 0.4)\
		#.set_trans(Tween.TRANS_ELASTIC)\
		#.set_ease(Tween.EASE_OUT)
func animate_dodged(return_time: float):
	# GUARD CLAUSE: If the animation is already playing, ignore any extra calls!
	if is_returning:
		return 
		
	is_returning = true
	
	# Stop any other animations that might interfere
	stop_breathing()
	if dash_tween and dash_tween.is_valid():
		dash_tween.kill()
		
	dodge_tween = create_tween()
	
	# 1. Sweep off screen to the left
	dodge_tween.tween_property(self, "global_position:x", -1500, 0.2)\
		.set_trans(Tween.TRANS_SINE)\
		.set_ease(Tween.EASE_OUT)
		
	# 2. Teleport to the right side
	dodge_tween.tween_callback(_setup_return)
	
	# 3. Walk back to the center
	dodge_tween.tween_property(self, "global_position", start_position, return_time)\
		.set_trans(Tween.TRANS_LINEAR)
		
	# 4. Reset everything and unlock the function
	dodge_tween.tween_callback(_reset_state)

func freeze_on_dash():
	stop_breathing()
	
	# 1. Stop the dash tween from snapping the bull back to its normal size
	if dash_tween and dash_tween.is_valid():
		dash_tween.kill()
		
	# 2. Lock the sprite at its massive 5x size right in the camera
	sprite.scale = Vector2(original_scale.x * 5.0, original_scale.y * 5.0)
	
	# 3. Force the sprite to the very last frame of the "dash" animation
	sprite.play("dash")
	var last_frame = sprite.sprite_frames.get_frame_count("dash") - 1
	sprite.frame = last_frame
	
	# 4. Pause the animation permanently until the replay button reloads the scene
	sprite.pause()

# --- HELPER FUNCTIONS ---

func _setup_return():
	sprite.scale = Vector2(original_scale.x*2, original_scale.y*2)
	global_position.x = screen_width + 300 

func _reset_state():
	is_returning = false # NEW: Unlock the animation for the next dodge
	start_breathing()
	
