class_name DummySlime
extends CharacterBody2D

signal hit_taken(damage: int, hit_position: Vector2)
signal died()

# --- Stats & Movement Constants ---
const MAX_HP: int = 100
const PATROL_SPEED: float = 85.0
const PATROL_RANGE: float = 110.0
const GRAVITY: float = 1650.0
const MAX_FALL_SPEED: float = 1100.0

# --- Combat & Feel Constants ---
const KNOCKBACK_SPEED_X: float = 340.0
const KNOCKBACK_SPEED_Y: float = -240.0
const KNOCKBACK_DECEL: float = 1800.0
const KNOCKBACK_DURATION: float = 0.18
const HIT_FLASH_DURATION: float = 0.08
const BASE_COLOR: Color = Color(0.35, 0.88, 0.48, 1.0)
const FLASH_COLOR: Color = Color(1.0, 1.0, 1.0, 1.0)
## 접촉 피해는 패링 불가(빨간 공격 취급) - 대시 무적으로 통과해야 한다
const CONTACT_DAMAGE: int = 8

# --- State Variables ---
var hp: int = MAX_HP
var patrol_direction: float = 1.0
var spawn_x: float = 0.0
var knockback_timer: float = 0.0
var hit_flash_timer: float = 0.0
var bounce_phase: float = 0.0

# --- Node References ---
@onready var visuals: Node2D = $Visuals
@onready var body_polygon: Polygon2D = $Visuals/BodyPolygon
@onready var highlight_polygon: Polygon2D = $Visuals/HighlightPolygon
@onready var left_eye: Polygon2D = $Visuals/LeftEye
@onready var right_eye: Polygon2D = $Visuals/RightEye
@onready var contact_hitbox: Area2D = $ContactHitbox


func _ready() -> void:
	spawn_x = global_position.x
	body_polygon.color = Color.WHITE
	body_polygon.self_modulate = BASE_COLOR


func _physics_process(delta: float) -> void:
	_update_timers(delta)
	_apply_gravity(delta)

	if knockback_timer > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, KNOCKBACK_DECEL * delta)
	else:
		_process_patrol()

	move_and_slide()
	_process_contact_damage()

	if is_on_wall() and knockback_timer <= 0.0:
		patrol_direction *= -1.0

	_update_visuals(delta)


func _update_timers(delta: float) -> void:
	if knockback_timer > 0.0:
		knockback_timer = maxf(0.0, knockback_timer - delta)

	if hit_flash_timer > 0.0:
		hit_flash_timer = maxf(0.0, hit_flash_timer - delta)
		if hit_flash_timer <= 0.0:
			_set_flash_active(false)


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL_SPEED)


func _process_patrol() -> void:
	var offset_from_spawn: float = global_position.x - spawn_x
	if offset_from_spawn > PATROL_RANGE and patrol_direction > 0.0:
		patrol_direction = -1.0
	elif offset_from_spawn < -PATROL_RANGE and patrol_direction < 0.0:
		patrol_direction = 1.0

	velocity.x = patrol_direction * PATROL_SPEED


func _process_contact_damage() -> void:
	if hp <= 0:
		return
	for body: Node2D in contact_hitbox.get_overlapping_bodies():
		if body != self and body.has_method("receive_hit"):
			var dir: float = signf(body.global_position.x - global_position.x)
			body.call("receive_hit", AttackInfo.create(CONTACT_DAMAGE, self, dir, false))


func _update_visuals(delta: float) -> void:
	bounce_phase += delta * 9.0
	var target_scale_x: float = patrol_direction * (1.0 + sin(bounce_phase) * 0.06)
	var target_scale_y: float = 1.0 - sin(bounce_phase) * 0.06
	visuals.scale.x = move_toward(visuals.scale.x, target_scale_x, 8.0 * delta)
	visuals.scale.y = move_toward(visuals.scale.y, target_scale_y, 8.0 * delta)
	if is_zero_approx(visuals.scale.x):
		visuals.scale.x = patrol_direction


func take_damage(amount: int, attacker_direction: float) -> void:
	if hp <= 0:
		return

	hp = max(0, hp - amount)
	var kb_dir: float = signf(attacker_direction)
	if is_zero_approx(kb_dir):
		kb_dir = 1.0

	velocity = Vector2(kb_dir * KNOCKBACK_SPEED_X, KNOCKBACK_SPEED_Y)
	knockback_timer = KNOCKBACK_DURATION

	hit_flash_timer = HIT_FLASH_DURATION
	_set_flash_active(true)

	visuals.scale = Vector2(0.75 * signf(patrol_direction), 1.32)
	_spawn_floating_damage(amount)
	hit_taken.emit(amount, global_position)

	if hp <= 0:
		_die()


func _set_flash_active(active: bool) -> void:
	if active:
		body_polygon.self_modulate = FLASH_COLOR
		if body_polygon.material is ShaderMaterial:
			(body_polygon.material as ShaderMaterial).set_shader_parameter("flash_amount", 1.0)
	else:
		body_polygon.self_modulate = BASE_COLOR
		if body_polygon.material is ShaderMaterial:
			(body_polygon.material as ShaderMaterial).set_shader_parameter("flash_amount", 0.0)


func _spawn_floating_damage(amount: int) -> void:
	if get_parent() == null:
		return

	var holder: Node2D = Node2D.new()
	holder.global_position = global_position + Vector2(randf_range(-10.0, 10.0), -34.0)
	holder.z_index = 20

	var label: Label = Label.new()
	label.text = str(amount)
	label.position = Vector2(-24.0, -14.0)
	label.custom_minimum_size = Vector2(48.0, 28.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.3, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.1, 1.0))
	label.add_theme_constant_override("outline_size", 6)
	holder.add_child(label)

	get_parent().add_child(holder)

	holder.scale = Vector2(1.35, 1.35)
	var target_pos: Vector2 = holder.global_position + Vector2(randf_range(-18.0, 18.0), -46.0)
	var tween: Tween = holder.create_tween()
	tween.set_parallel(true)
	tween.tween_property(holder, "global_position", target_pos, 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(holder, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(holder, "modulate:a", 0.0, 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(holder.queue_free)


func _die() -> void:
	died.emit()
	if get_parent() != null:
		var burst: Polygon2D = Polygon2D.new()
		burst.polygon = body_polygon.polygon
		burst.color = Color(1.0, 1.0, 1.0, 0.9)
		burst.global_position = global_position
		get_parent().add_child(burst)

		var tween: Tween = burst.create_tween()
		tween.set_parallel(true)
		tween.tween_property(burst, "scale", Vector2(1.6, 0.25), 0.18)
		tween.tween_property(burst, "modulate:a", 0.0, 0.18)
		tween.chain().tween_callback(burst.queue_free)

	queue_free()
