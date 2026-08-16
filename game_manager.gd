extends Node

@export var gold_blocks_available: int = 0
@export var gold_block_cost: int = 40

@export var mouse_follow_speed: float = 12.0
@export var block_scene: PackedScene
@export var spawn_position: Vector2 = Vector2(0, -100)
@export var max_blocks: int = 20
@export var floor_y: float = 300.0
@export var target_height: float = 200.0
@export var stage_height_increase: float = 200.0

@export var spawn_height_above_tower: float = 120.0
@export var camera_y_offset: float = 80.0
@export var camera_slide_time: float = 0.5

# Allows editing of block spawn speed through inspector
@export var next_block_delay: float = 0.75

@export var plus_one_block_cost: int = 25

#shop
@onready var shop_menu: Control = $"../CanvasLayer/ShopMenu"
@onready var buy_block_button: Button = $"../CanvasLayer/ShopMenu/BuyBlockButton"
@onready var buy_gold_button: Button = $"../CanvasLayer/ShopMenu/BuyGoldButton"
@onready var next_stage_button: Button = $"../CanvasLayer/ShopMenu/NextStageButton"

@onready var block_count_label: Label = $"../CanvasLayer/BlockCountLabel"
@onready var score_label: Label = $"../CanvasLayer/ScoreLabel"
@onready var target_label: Label = $"../CanvasLayer/TargetLabel"
@onready var camera: Camera2D = $"../Camera2D"

# Game Over / Restart / Quit
@onready var game_over_menu: Control = $"../CanvasLayer/GameOverMenu"
@onready var restart_button: Button = $"../CanvasLayer/GameOverMenu/RestartButton"
@onready var quit_button: Button = $"../CanvasLayer/GameOverMenu/QuitButton"

var current_block: RigidBody2D
var placed_blocks: Array[RigidBody2D] = []

var round_over := false
var stage_cleared := false
var money := 0
var stage_number := 1
var highest_reached_height: float = 0.0

var camera_tween: Tween
var build_base_y: float
var using_mouse_control := true
var last_mouse_x: float = 0.0

func _ready() -> void:
	build_base_y = floor_y
	last_mouse_x = get_viewport().get_mouse_position().x
	
	game_over_menu.visible = false
	restart_button.pressed.connect(restart_game)
	quit_button.pressed.connect(quit_game)
	
	shop_menu.visible = false
	buy_block_button.pressed.connect(buy_plus_one_block)
	buy_gold_button.pressed.connect(buy_gold_block)
	next_stage_button.pressed.connect(start_next_stage)
	
	update_ui()
	call_deferred("spawn_block")

func _process(delta: float) -> void:
	if round_over:
		if Input.is_action_just_pressed("next_stage") and stage_cleared:
			start_next_stage()
		return
	
	if current_block == null:
		return
	
	var move_speed := 300.0
	var rotate_speed := 2.5
	
	var mouse_x: float = get_viewport().get_mouse_position().x
	
	if abs(mouse_x - last_mouse_x) > 0.5:
		using_mouse_control = true
	
	last_mouse_x = mouse_x
	
	if Input.is_action_pressed("ui_left") or Input.is_action_pressed("ui_right"):
		using_mouse_control = false
	
	if using_mouse_control:
		var mouse_world_position: Vector2 = current_block.get_global_mouse_position()
		var target_x: float = mouse_world_position.x
		var smoothing: float = 1.0 - exp(-mouse_follow_speed * delta)
		current_block.global_position.x = lerpf(current_block.global_position.x, target_x, smoothing)
	else:
		if Input.is_action_pressed("ui_left"):
			current_block.position.x -= move_speed * delta
		
		if Input.is_action_pressed("ui_right"):
			current_block.position.x += move_speed * delta
	
	if Input.is_action_pressed("rotate_left") or Input.is_action_pressed("ui_up"):
		current_block.rotation -= rotate_speed * delta
	
	if Input.is_action_pressed("rotate_right") or Input.is_action_pressed("ui_down"):
		current_block.rotation += rotate_speed * delta
	
	if Input.is_action_just_pressed("ui_accept"):
		drop_block()

func _input(event: InputEvent) -> void:
	if round_over:
		return
	
	if current_block == null:
		return
	
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			drop_block()

func choose_block_type() -> int:
	var total_blocks_in_pool: int = max_blocks
	var gold_count: int = mini(gold_blocks_available, total_blocks_in_pool)
	
	var roll: int = randi_range(1, total_blocks_in_pool)
	
	if roll <= gold_count:
		return 1 # GOLD
	
	return 0 # NORMAL
	
func spawn_block() -> void:
	if placed_blocks.size() >= max_blocks:
		end_round()
		return
	
	var spawn_y: float = get_highest_block_y() - spawn_height_above_tower
	spawn_position.y = spawn_y
	
	current_block = block_scene.instantiate()
	get_tree().current_scene.add_child(current_block)
	current_block.global_position = spawn_position
	if using_mouse_control:
		var mouse_world_position: Vector2 = current_block.get_global_mouse_position()
		current_block.global_position.x = mouse_world_position.x
	if current_block.has_method("setup_type"):
		current_block.setup_type(choose_block_type())
	
	# Originally was under the line that ends with x above ^^
	current_block.freeze = true
	current_block.gravity_scale = 1.0
	
	update_camera_for_spawn()

func drop_block() -> void:
	current_block.freeze = false
	placed_blocks.append(current_block)
	current_block = null
	
	await get_tree().create_timer(next_block_delay).timeout
	
	var tower_height: float = calculate_tower_height()
	highest_reached_height = maxf(highest_reached_height, tower_height)
	
	update_ui()
	check_stage_clear()
	
	if not round_over:
		spawn_block()

func get_highest_block_y() -> float:
	var highest_y: float = build_base_y
	
	for block in placed_blocks:
		if is_instance_valid(block):
			highest_y = minf(highest_y, block.global_position.y)
	
	return highest_y

func update_camera_for_spawn() -> void:
	var target_camera_y: float = current_block.global_position.y + camera_y_offset
	
	if camera_tween != null:
		camera_tween.kill()
	
	camera_tween = create_tween()
	camera_tween.tween_property(
		camera,
		"global_position:y",
		target_camera_y,
		camera_slide_time
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


	
func calculate_tower_height() -> float:
	var highest_y: float = get_highest_block_y()
	var tower_height: float = floor_y - highest_y
	
	if tower_height < 0:
		tower_height = 0
	
	return tower_height

func calculate_height_bonus() -> int:
	return int(calculate_tower_height() / 50.0)

func calculate_score() -> int:
	var block_points := placed_blocks.size()
	var height_bonus := calculate_height_bonus()
	return block_points + height_bonus

func check_stage_clear() -> void:
	var tower_height := calculate_tower_height()
	
	if tower_height >= target_height and not stage_cleared:
		stage_cleared = true
		update_ui()

func update_ui() -> void:
	block_count_label.text = "Stage %d | Blocks: %d / %d" % [stage_number, placed_blocks.size(), max_blocks]
	score_label.text = "Score: %d  Height: %d" % [calculate_score(), int(calculate_tower_height())]
	
	if stage_cleared:
		var tower_height: float = calculate_tower_height()
		var extra_height: float = maxf(0.0, tower_height - target_height)
		var potential_earned: int = 50 + int(extra_height / 10.0)
		target_label.text = "Target reached! Potential: $%d  Money: $%d" % [potential_earned, money]
	else:
		target_label.text = "Target Height: %d  Money: $%d" % [int(target_height), money]

func end_round() -> void:
	round_over = true
	
	var final_score := calculate_score()
	var height_bonus := calculate_height_bonus()
	var tower_height := calculate_tower_height()
	
	highest_reached_height = maxf(highest_reached_height, tower_height)
	
	if tower_height >= target_height:
		stage_cleared = true
		var extra_height: float = tower_height - target_height
		var gold_bonus: int = calculate_gold_bonus()
		var earned: int = 50 + int(extra_height / 10.0) + gold_bonus
		money += earned
		target_label.text = "Stage Complete! Earned: $%d  Gold Bonus: $%d  Money: $%d" % [earned, gold_bonus, money]
		show_shop()
	
	else:
		target_label.text = "Out of blocks! Target missed. Money: $%d" % money
		play_lose_sequence()
		return
		
	block_count_label.text = "Round Over! Stage %d | Blocks: %d / %d" % [stage_number, placed_blocks.size(), max_blocks]
	score_label.text = "Final Score: %d  Height Bonus: +%d" % [final_score, height_bonus]

func start_next_stage() -> void:
	stage_number += 1
	
	shop_menu.visible = false
	
	# Save the top of the current tower before resetting the stage block list.
	build_base_y = get_highest_block_y()
	
	# Lock old blocks in place so previous stages become stable checkpoints.
	for block in placed_blocks:
		if is_instance_valid(block):
			block.freeze = true
	
	var current_height: float = calculate_tower_height()
	var baseline_height: float = maxf(current_height, highest_reached_height)
	baseline_height = maxf(baseline_height, target_height)
	target_height = baseline_height + stage_height_increase
	
	placed_blocks.clear()
	round_over = false
	stage_cleared = false
	
	update_ui()
	spawn_block()
	
func play_lose_sequence() -> void:
	round_over = true
	
	if current_block != null:
		current_block.queue_free()
		current_block = null
	
	# Fade out normal UI labels.
	var ui_tween := create_tween()
	ui_tween.tween_property(block_count_label, "modulate:a", 0.0, 1.0)
	ui_tween.parallel().tween_property(score_label, "modulate:a", 0.0, 1.0)
	ui_tween.parallel().tween_property(target_label, "modulate:a", 0.0, 1.0)
	
	# Camera pans from top of tower to bottom/floor over 5 seconds.
	var top_y: float = get_highest_block_y() + camera_y_offset
	var bottom_y: float = floor_y - 120.0
	
	camera.global_position.y = top_y
	
	var camera_tween := create_tween()
	camera_tween.tween_property(
		camera,
		"global_position:y",
		bottom_y,
		5.0
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	
	await camera_tween.finished
	
	game_over_menu.visible = true
	game_over_menu.modulate.a = 0.0
	
	var menu_tween := create_tween()
	menu_tween.tween_property(game_over_menu, "modulate:a", 1.0, 0.7)


func calculate_gold_bonus() -> int:
	var bonus := 0
	
	for block in placed_blocks:
		if is_instance_valid(block) and block.has_method("get_money_bonus"):
			bonus += block.get_money_bonus()
	
	return bonus
	
func show_shop() -> void:
	shop_menu.visible = true
	update_shop_ui()


func update_shop_ui() -> void:
	buy_block_button.text = "Buy +1 Block ($%d)" % plus_one_block_cost
	buy_block_button.disabled = money < plus_one_block_cost
	
	buy_gold_button.text = "Buy Gold Block ($%d) | Owned: %d" % [gold_block_cost, gold_blocks_available]
	buy_gold_button.disabled = money < gold_block_cost
	
	next_stage_button.text = "Next Stage"

func buy_gold_block() -> void:
	if money < gold_block_cost:
		return
	
	money -= gold_block_cost
	gold_blocks_available += 1
	
	target_label.text = "Bought Gold Block! Money: $%d  Gold Blocks: %d" % [money, gold_blocks_available]
	update_shop_ui()
	
func buy_plus_one_block() -> void:
	if money < plus_one_block_cost:
		return
	
	money -= plus_one_block_cost
	max_blocks += 1
	
	target_label.text = "Bought +1 Block! Money: $%d  Max Blocks: %d" % [money, max_blocks]
	update_shop_ui()
	
func restart_game() -> void:
	get_tree().reload_current_scene()


func quit_game() -> void:
	get_tree().quit()
	
