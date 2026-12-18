class_name RuinKnight
extends CharacterBody2D
## 폐허 기사: 예고(텔레그래프) 규칙을 따르는 첫 근접 적.
## - 베기: 흰색 예고, 패링 가능
## - 돌진 찌르기: 빨간색 예고, 패링 불가(회피 필수)
## 패링·공격으로 그로기 게이지가 차면 무방비 상태가 되어 받는 피해가 2배가 된다.

signal died()

enum State { PATROL, CHASE, WINDUP, ACTIVE, RECOVERY, STUNNED, GROGGY, DEAD }
enum AttackType { SLASH, LUNGE }

# --- Movement ---
const PATROL_SPEED: float = 60.0
const PATROL_RANGE: float = 90.0
const CHASE_SPEED: float = 140.0
const DETECT_RANGE: float = 420.0
const LOSE_RANGE: float = 560.0
const VERTICAL_TOLERANCE: float = 70.0
const GRAVITY: float = 1650.0
const MAX_FALL_SPEED: float = 1100.0
const DECELERATION: float = 1600.0

# --- Attack: Slash (parryable) ---
const SLASH_RANGE: float = 95.0
const SLASH_WINDUP: float = 0.55
const SLASH_ACTIVE: float = 0.12
const SLASH_RECOVERY: float = 0.55
const SLASH_DAMAGE: int = 18
const SLASH_STEP_SPEED: float = 160.0

# --- Attack: Lunge (unparryable) ---
const LUNGE_MIN_RANGE: float = 150.0
const LUNGE_MAX_RANGE: float = 320.0
const LUNGE_WINDUP: float = 0.65
const LUNGE_ACTIVE: float = 0.32
const LUNGE_RECOVERY: float = 0.75
const LUNGE_SPEED: float = 720.0
const LUNGE_DAMAGE: int = 24

const ATTACK_COOLDOWN_MIN: float = 0.5
const ATTACK_COOLDOWN_MAX: float = 1.1

# --- Reactions ---
const PARRIED_STUN_TIME: float = 0.7
const PARRIED_PUSHBACK_SPEED: float = 240.0
const DAMAGE_STAGGER_RATIO: float = 0.4
const GROGGY_DAMAGE_MULTIPLIER: float = 2.0
const KNOCKBACK_SPEED: float = 150.0
const HIT_FLASH_DURATION: float = 0.08

# --- Colors ---
const BODY_COLOR: Color = Color(0.46, 0.5, 0.62, 1.0)
const TELEGRAPH_PARRYABLE_COLOR: Color = Color(1.0, 1.0, 1.0, 1.0)
const TELEGRAPH_UNPARRYABLE_COLOR: Color = Color(1.0, 0.18, 0.22, 1.0)
const GROGGY_COLOR: Color = Color(1.0, 0.82, 0.3, 1.0)
const STAGGER_BAR_COLOR: Color = Color(0.98, 0.85, 0.3, 1.0)
const STAGGER_BAR_GROGGY_COLOR: Color = Color(1.0, 0.5, 0.15, 1.0)

# --- Sword Poses (degrees) ---
const SWORD_REST: float = 35.0
const SWORD_SLASH_RAISED: float = -60.0
const SWORD_SLASH_END: float = 140.0
const SWORD_LUNGE: float = 90.0

const BAR_WIDTH: float = 52.0

# --- State ---
var state: State = State.PATROL
var attack_type: AttackType = AttackType.SLASH
var state_timer: float = 0.0
var attack_cooldown_timer: float = 0.8
var attack_resolved: bool = false
var facing: float = -1.0
var spawn_x: float = 0.0
var patrol_direction: float = -1.0
var hit_flash_timer: float = 0.0
var player: Node2D = null

# --- Node References ---
@onready var visuals: Node2D = $Visuals
@onready var body_polygon: Polygon2D = $Visuals/BodyPolygon
@onready var sword_pivot: Node2D = $Visuals/SwordPivot
@onready var telegraph_glint: Polygon2D = $Visuals/TelegraphGlint
@onready var lunge_warning: Polygon2D = $Visuals/LungeWarning
@onready var groggy_stars: Node2D = $GroggyStars
@onready var attack_pivot: Node2D = $AttackPivot
@onready var attack_hitbox: Area2D = $AttackPivot/AttackHitbox
@onready var slash_shape: CollisionShape2D = $AttackPivot/AttackHitbox/SlashShape
@onready var lunge_shape: CollisionShape2D = $AttackPivot/AttackHitbox/LungeShape
@onready var hp_fill: ColorRect = $Bars/HpFill
@onready var stagger_fill: ColorRect = $Bars/StaggerFill
@onready var health: HealthComponent = $HealthComponent
@onready var stagger: StaggerComponent = $StaggerComponent


func _ready() -> void:
	spawn_x = global_position.x
	telegraph_glint.visible = false
	lunge_warning.visible = false
	groggy_stars.visible = false
	_disable_hitbox()
	sword_pivot.rotation = deg_to_rad(SWORD_REST)

	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_health_died)
	stagger.stagger_changed.connect(_on_stagger_changed)
	stagger.groggy_started.connect(_on_groggy_started)
	stagger.groggy_ended.connect(_on_groggy_ended)
	_on_health_changed(health.current_health, health.max_health)
	_on_stagger_changed(0.0, stagger.max_stagger)


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return

	if player == null or not is_instance_valid(player):
		player = get_tree().get_first_node_in_group(&"player") as Node2D

	_update_timers(delta)
	_apply_gravity(delta)

	match state:
		State.PATROL:
			_process_patrol()
		State.CHASE:
			_process_chase(delta)
		State.WINDUP:
			_process_windup(delta)
		State.ACTIVE:
			_process_active()
		State.RECOVERY, State.STUNNED:
			velocity.x = move_toward(velocity.x, 0.0, DECELERATION * delta)
			if state_timer <= 0.0:
				_enter_chase()
		State.GROGGY:
			velocity.x = move_toward(velocity.x, 0.0, DECELERATION * delta)

	move_and_slide()
	_update_visuals(delta)


# =========================================================
# State Processing
# =========================================================

func _update_timers(delta: float) -> void:
	state_timer = maxf(0.0, state_timer - delta)
	attack_cooldown_timer = maxf(0.0, attack_cooldown_timer - delta)
	if hit_flash_timer > 0.0:
		hit_flash_timer = maxf(0.0, hit_flash_timer - delta)


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL_SPEED)


func _process_patrol() -> void:
	var offset_from_spawn: float = global_position.x - spawn_x
	if (offset_from_spawn > PATROL_RANGE and patrol_direction > 0.0) or (offset_from_spawn < -PATROL_RANGE and patrol_direction < 0.0) or is_on_wall():
		patrol_direction *= -1.0
	facing = patrol_direction
	velocity.x = patrol_direction * PATROL_SPEED

	if _player_in_range(DETECT_RANGE):
		_enter_chase()


func _process_chase(delta: float) -> void:
	if not _player_in_range(LOSE_RANGE):
		state = State.PATROL
		return

	var dx: float = player.global_position.x - global_position.x
	var distance: float = absf(dx)
	if not is_zero_approx(dx):
		facing = signf(dx)

	var same_level: bool = absf(player.global_position.y - global_position.y) <= VERTICAL_TOLERANCE
	if attack_cooldown_timer <= 0.0 and same_level:
		if distance <= SLASH_RANGE:
			_start_windup(AttackType.SLASH)
			return
		if distance >= LUNGE_MIN_RANGE and distance <= LUNGE_MAX_RANGE and randf() < 0.5:
			_start_windup(AttackType.LUNGE)
			return

	if distance > SLASH_RANGE * 0.8:
		velocity.x = facing * CHASE_SPEED
	else:
		velocity.x = move_toward(velocity.x, 0.0, DECELERATION * delta)


func _process_windup(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, DECELERATION * delta)

	var duration: float = SLASH_WINDUP if attack_type == AttackType.SLASH else LUNGE_WINDUP
	var progress: float = 1.0 - state_timer / duration
	var telegraph_color: Color = TELEGRAPH_PARRYABLE_COLOR if attack_type == AttackType.SLASH else TELEGRAPH_UNPARRYABLE_COLOR
	# Glint grows and the body pulses toward the telegraph color
	var glint_scale: float = 0.4 + progress * 1.0
	telegraph_glint.scale = Vector2(glint_scale, glint_scale)
	telegraph_glint.rotation += delta * 6.0
	body_polygon.color = BODY_COLOR.lerp(telegraph_color, 0.25 + 0.45 * absf(sin(progress * PI * 3.0)))

	if state_timer <= 0.0:
		_start_active()


func _process_active() -> void:
	if attack_type == AttackType.LUNGE:
		velocity.x = facing * LUNGE_SPEED

	if not attack_resolved:
		for body: Node2D in attack_hitbox.get_overlapping_bodies():
			if body == self or not body.has_method("receive_hit"):
				continue
			var damage: int = SLASH_DAMAGE if attack_type == AttackType.SLASH else LUNGE_DAMAGE
			var info: AttackInfo = AttackInfo.create(damage, self, facing, attack_type == AttackType.SLASH)
			var result: int = body.call("receive_hit", info)
			if result != AttackInfo.Result.IGNORED:
				attack_resolved = true
			break

	# on_parried() may have changed the state during receive_hit
	if state != State.ACTIVE:
		return

	if state_timer <= 0.0:
		_start_recovery()


# =========================================================
# State Transitions
# =========================================================

func _enter_chase() -> void:
	state = State.CHASE
	_reset_pose()


func _start_windup(type: AttackType) -> void:
	state = State.WINDUP
	attack_type = type
	state_timer = SLASH_WINDUP if type == AttackType.SLASH else LUNGE_WINDUP
	attack_pivot.scale.x = facing

	telegraph_glint.visible = true
	telegraph_glint.color = TELEGRAPH_PARRYABLE_COLOR if type == AttackType.SLASH else TELEGRAPH_UNPARRYABLE_COLOR
	lunge_warning.visible = type == AttackType.LUNGE

	var target_rotation: float = SWORD_SLASH_RAISED if type == AttackType.SLASH else SWORD_LUNGE
	var tween: Tween = create_tween()
	tween.tween_property(sword_pivot, "rotation", deg_to_rad(target_rotation), state_timer * 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if type == AttackType.LUNGE:
		tween.parallel().tween_property(sword_pivot, "position:x", 0.0, state_timer * 0.7)


func _start_active() -> void:
	state = State.ACTIVE
	attack_resolved = false
	telegraph_glint.visible = false
	lunge_warning.visible = false
	body_polygon.color = BODY_COLOR

	if attack_type == AttackType.SLASH:
		state_timer = SLASH_ACTIVE
		slash_shape.disabled = false
		velocity.x = facing * SLASH_STEP_SPEED
		var tween: Tween = create_tween()
		tween.tween_property(sword_pivot, "rotation", deg_to_rad(SWORD_SLASH_END), SLASH_ACTIVE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		state_timer = LUNGE_ACTIVE
		lunge_shape.disabled = false
		sword_pivot.position.x = 22.0


func _start_recovery() -> void:
	_disable_hitbox()
	state = State.RECOVERY
	state_timer = SLASH_RECOVERY if attack_type == AttackType.SLASH else LUNGE_RECOVERY
	attack_cooldown_timer = randf_range(ATTACK_COOLDOWN_MIN, ATTACK_COOLDOWN_MAX)


func _cancel_attack() -> void:
	_disable_hitbox()
	telegraph_glint.visible = false
	lunge_warning.visible = false
	body_polygon.color = BODY_COLOR


func _disable_hitbox() -> void:
	slash_shape.disabled = true
	lunge_shape.disabled = true


func _reset_pose() -> void:
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(sword_pivot, "rotation", deg_to_rad(SWORD_REST), 0.2)
	tween.tween_property(sword_pivot, "position:x", 10.0, 0.2)


# =========================================================
# Damage Interface
# =========================================================

## 플레이어의 패링에 막혔을 때 호출된다.
func on_parried(stagger_amount: float) -> void:
	if state == State.DEAD:
		return
	if state == State.WINDUP or state == State.ACTIVE:
		_cancel_attack()
	if state != State.GROGGY:
		state = State.STUNNED
		state_timer = PARRIED_STUN_TIME
		velocity.x = -facing * PARRIED_PUSHBACK_SPEED
		attack_cooldown_timer = maxf(attack_cooldown_timer, 0.4)
		_reset_pose()
	stagger.add_stagger(stagger_amount)


func take_damage(amount: int, attacker_direction: float) -> void:
	if state == State.DEAD:
		return

	var final_damage: int = amount
	var is_groggy_hit: bool = stagger.is_groggy
	if is_groggy_hit:
		final_damage = int(round(amount * GROGGY_DAMAGE_MULTIPLIER))

	hit_flash_timer = HIT_FLASH_DURATION
	var text_color: Color = Color(1.0, 0.55, 0.15, 1.0) if is_groggy_hit else Color(1.0, 0.92, 0.3, 1.0)
	FloatingText.spawn(get_parent(), global_position + Vector2(0.0, -70.0), str(final_damage), text_color, 24 if is_groggy_hit else 20)

	# Super armor while attacking: no knockback during windup/active
	if state != State.WINDUP and state != State.ACTIVE:
		var kb_dir: float = signf(attacker_direction)
		if is_zero_approx(kb_dir):
			kb_dir = 1.0
		velocity.x = kb_dir * KNOCKBACK_SPEED

	stagger.add_stagger(amount * DAMAGE_STAGGER_RATIO)
	health.apply_damage(final_damage)


# =========================================================
# Component Callbacks
# =========================================================

func _on_health_changed(current: int, maximum: int) -> void:
	hp_fill.size.x = BAR_WIDTH * float(current) / float(maxi(1, maximum))


func _on_stagger_changed(current: float, maximum: float) -> void:
	stagger_fill.size.x = BAR_WIDTH * current / maxf(1.0, maximum)
	stagger_fill.color = STAGGER_BAR_GROGGY_COLOR if stagger.is_groggy else STAGGER_BAR_COLOR


func _on_groggy_started() -> void:
	if state == State.DEAD:
		return
	_cancel_attack()
	state = State.GROGGY
	groggy_stars.visible = true
	_reset_pose()
	FloatingText.spawn(get_parent(), global_position + Vector2(0.0, -96.0), "그로기!", GROGGY_COLOR, 22)


func _on_groggy_ended() -> void:
	groggy_stars.visible = false
	if state == State.GROGGY:
		attack_cooldown_timer = 0.4
		_enter_chase()


func _on_health_died() -> void:
	state = State.DEAD
	_cancel_attack()
	groggy_stars.visible = false
	collision_layer = 0
	died.emit()

	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(visuals, "rotation", deg_to_rad(90.0 * -facing), 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 0.0, 0.6).set_delay(0.3)
	tween.chain().tween_callback(queue_free)


# =========================================================
# Helpers / Visuals
# =========================================================

func _player_in_range(range_px: float) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if player.has_method("receive_hit") and player.get("is_dead") == true:
		return false
	return global_position.distance_to(player.global_position) <= range_px


func _update_visuals(delta: float) -> void:
	visuals.scale.x = facing
	if state == State.GROGGY:
		groggy_stars.rotation += delta * 5.0
		body_polygon.color = BODY_COLOR.lerp(GROGGY_COLOR, 0.2)
	elif state != State.WINDUP:
		body_polygon.color = BODY_COLOR
	if hit_flash_timer > 0.0:
		body_polygon.color = Color.WHITE
