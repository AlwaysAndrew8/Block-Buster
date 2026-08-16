extends RigidBody2D

enum BlockType {
	NORMAL,
	GOLD
}

@export var block_type: BlockType = BlockType.NORMAL

@export var normal_texture: Texture2D
@export var gold_texture: Texture2D

@onready var visual: Sprite2D = $Visual

func _ready() -> void:
	apply_block_type()

func setup_type(new_type: BlockType) -> void:
	block_type = new_type
	
	if is_node_ready():
		apply_block_type()

func apply_block_type() -> void:
	if visual == null:
		return
	
	match block_type:
		BlockType.NORMAL:
			if normal_texture != null:
				visual.texture = normal_texture
			elif gold_texture != null:
				visual.texture = gold_texture
			
			visual.modulate = Color(0.85, 0.85, 0.85)
			mass = 1.0
			physics_material_override = null
		
		BlockType.GOLD:
			if gold_texture != null:
				visual.texture = gold_texture
			
			visual.modulate = Color.WHITE
			mass = 1.2
			physics_material_override = null

func get_money_bonus() -> int:
	match block_type:
		BlockType.GOLD:
			return 10
		_:
			return 0
