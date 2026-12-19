class_name Player
extends CharacterBody2D

signal jumped(jump_index: int)
signal landed()
signal dash_started(direction: float)
signal dash_ended()
signal attack_performed(combo_step: int, direction: float)
signal attack_hit(target: Node2D, damage: int)
signal health_changed(current: int, maximum: int)
signal damaged(amount: int)
signal parried(source: Node2D)
signal blocked(source: Node2D)
signal guard_broken()
signal posture_changed(current: float, maximum: float)
signal perfect_dodged()
signal died()
signal dash_charges_changed(current: int, maximum: int)
signal weapon_swapped(item: ItemInstance)

# --- Movement Constants ---
const MOVE_SPEED: float = 380.0
const ACCELERATION: float = 3200.0
const DECELERATION: float = 3600.0
const AIR_ACCELERATION: float = 2600.0
const AIR_DECELERATION: float = 2000.0

# --- Jump & Gravity Constants ---
const JUMP_VELOCITY: float = -580.0
const DOUBLE_JUMP_VELOCITY: float = -520.0
const GRAVITY: float = 1650.0
const FALL_GRAVITY_MULTIPLIER: float = 1.35
const MAX_FALL_SPEED: float = 1100.0
const JUMP_CUT_MULTIPLIER: float = 0.45
const MAX_JUMPS: int = 2

# --- Feel & Buffer Timers (Commercial Action Feel) ---
const COYOTE_TIME: float = 0.12
const JUMP_BUFFER_TIME: float = 0.14

# --- Dash Constants ---
const DASH_SPEED: float = 920.0
const DASH_DURATION: float = 0.16
const DASH_COOLDOWN: float = 0.35
## 대시 충전 기본 횟수 (스탯 dash_charges의 기본값)와 1회 재충전 시간.
const MAX_DASH_CHARGES: int = 2
const DASH_RECHARGE_TIME: float = 1.3
## 대시할 때마다 재충전 진행이 초기화되고, 이 시간만큼 더 기다려야 충전이 시작된다 (연타 남용 방지).
const DASH_RECHARGE_DELAY: float = 0.4
const AFTERIMAGE_INTERVAL: float = 0.03

# --- Melee Slash Constants ---
const ATTACK_DURATION: float = 0.16
const ATTACK_COOLDOWN: float = 0.22
const ATTACK_LUNGE_SPEED: float = 140.0
const HIT_STOP_DURATION: float = 0.05
const HIT_STOP_TIME_SCALE: float = 0.05
const CAMERA_SHAKE_DURATION: float = 0.14
const CAMERA_SHAKE_STRENGTH: float = 7.5

# --- Defense: Dash I-Frames / Perfect Dodge ---
const DASH_INVINCIBLE_TIME: float = 0.10
const PERFECT_DODGE_WINDOW: float = 0.08
const PERFECT_DODGE_TIME_SCALE: float = 0.3
const PERFECT_DODGE_SLOWMO_DURATION: float = 0.35

# --- Defense: Parry (우클릭을 누른 순간부터 PARRY_WINDOW 동안) ---
const PARRY_WINDOW: float = 0.15
## 직전 입력 후 PARRY_SPAM_TIME 안에 다시 누르면 연타로 보고 패링 창을 줄인다 (세키로식 연타 억제).
## 패링에 성공하면 초기화되어 연속 공격도 연달아 패링할 수 있다.
const PARRY_SPAM_TIME: float = 0.4
const PARRY_SPAM_WINDOW_SCALE: float = 0.35
const PARRY_STAGGER: float = 45.0
const PARRY_PUSHBACK_SPEED: float = 180.0
const PARRY_INVINCIBLE_TIME: float = 0.2
const PARRY_HIT_STOP_DURATION: float = 0.12
const COUNTER_WINDOW: float = 1.0
const COUNTER_DAMAGE_MULTIPLIER: float = 2.0

# --- Defense: Guard (우클릭 홀드) / Posture ---
## 가드는 정면의 흰색(패링 가능) 공격만 막는다. 빨간색 공격·뒤쪽 공격은 그대로 맞는다.
const GUARD_MOVE_SPEED_MULTIPLIER: float = 0.4
const GUARD_PUSHBACK_SPEED: float = 140.0
const GUARD_HIT_STOP_DURATION: float = 0.04
## 막을 때마다 체간 게이지 += 공격 피해 × 이 값. 가득 차면 가드 브레이크.
const MAX_POSTURE: float = 100.0
const GUARD_POSTURE_PER_DAMAGE: float = 2.0
const POSTURE_REGEN_DELAY: float = 1.0
const POSTURE_REGEN_RATE: float = 15.0
## 가드를 유지하고 있으면 체간이 더 빨리 회복된다.
const POSTURE_REGEN_GUARD_MULTIPLIER: float = 1.6
const GUARD_BREAK_STUN_TIME: float = 1.1
const GUARD_BREAK_KNOCKBACK: Vector2 = Vector2(220.0, -160.0)

# --- Hurt ---
const HURT_STUN_TIME: float = 0.22
const HURT_INVINCIBLE_TIME: float = 0.8
const HURT_KNOCKBACK: Vector2 = Vector2(300.0, -240.0)
const HURT_HIT_STOP_DURATION: float = 0.08
const INVINCIBLE_BLINK_SPEED: float = 30.0

# --- Input Action Names ---
const ACTION_MOVE_LEFT: StringName = &"move_left"
const ACTION_MOVE_RIGHT: StringName = &"move_right"
const ACTION_JUMP: StringName = &"jump"
const ACTION_DASH: StringName = &"dash"
const ACTION_ATTACK: StringName = &"attack"
const ACTION_PARRY: StringName = &"parry"
## project.godot [input]에 정의 (Tab / 패드 십자키 좌)
const ACTION_SWAP_WEAPON: StringName = &"swap_weapon"

# --- State Variables ---
# --- Stats / Equipment ---
const LOOT_TABLE_PATH: String = "res://resources/loot/loot_table.tres"
const MIN_ATTACK_SPEED: float = 0.3
## 받는 피해 = 피해 × DEFENSE_CONSTANT / (DEFENSE_CONSTANT + 방어력)
const DEFENSE_CONSTANT: float = 100.0

## 시작 시 무기 1 슬롯에 장착할 기반 ID (loot_table.tres). 비우면 맨손(공격력 0 → 최소 1 피해).
@export var starting_weapon_id: String = "sword"

var stats: StatBlock = null
var dash_charges: int = MAX_DASH_CHARGES
var dash_recharge_timer: float = 0.0
var current_attack_duration: float = ATTACK_DURATION
var last_hit_was_crit: bool = false
var crit_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _known_max_dash_charges: int = MAX_DASH_CHARGES

var facing_direction: float = 1.0
var jumps_remaining: int = MAX_JUMPS
var was_on_floor: bool = false

var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0

var is_dashing: bool = false
var dash_timer: float = 0.0
var dash_cooldown_timer: float = 0.0
var dash_direction: float = 1.0
var afterimage_timer: float = 0.0

var is_attacking: bool = false
var attack_timer: float = 0.0
var attack_cooldown_timer: float = 0.0
var combo_step: int = 0
var hit_targets: Array[Node] = []

var dash_elapsed: float = 0.0
var perfect_dodge_available: bool = false

var parry_window_timer: float = 0.0
var parry_spam_timer: float = 0.0
var counter_timer: float = 0.0

var is_guarding: bool = false
var posture: float = 0.0
var posture_regen_delay_timer: float = 0.0
var is_counter_attack: bool = false

var hurt_stun_timer: float = 0.0
var is_dead: bool = false

var camera_shake_timer: float = 0.0
var hit_stop_id: int = 0

# --- Node References ---
@onready var visuals: Node2D = $Visuals
@onready var body_polygon: Polygon2D = $Visuals/BodyPolygon
@onready var visor_polygon: Polygon2D = $Visuals/VisorPolygon
@onready var scarf_polygon: Polygon2D = $Visuals/ScarfPolygon
@onready var slash_pivot: Node2D = $SlashPivot
@onready var slash_polygon: Polygon2D = $SlashPivot/SlashPolygon
@onready var slash_hitbox: Area2D = $SlashPivot/SlashHitbox
@onready var slash_collision: CollisionShape2D = $SlashPivot/SlashHitbox/CollisionShape2D
@onready var parry_polygon: Polygon2D = $Visuals/ParryPolygon
@onready var posture_bar: Node2D = $PostureBar
@onready var posture_fill: ColorRect = $PostureBar/Fill
@onready var health: HealthComponent = $HealthComponent
@onready var equipment: EquipmentComponent = $EquipmentComponent
@onready var bag: RunBagComponent = $RunBagComponent


func _ready() -> void:
	_setup_input_map()
	add_to_group(&"player")
	parry_polygon.visible = false
	_update_posture_bar()
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_health_died)
	_setup_stats()
	slash_polygon.visible = false
	slash_collision.disabled = true
	slash_hitbox.collision_mask = 3
	if not slash_hitbox.body_entered.is_connected(_on_slash_hitbox_body_entered):
		slash_hitbox.body_entered.connect(_on_slash_hitbox_body_entered)


func _process(delta: float) -> void:
	var unscaled_delta: float = delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
	_process_camera_shake(unscaled_delta)


func _physics_process(delta: float) -> void:
	_update_timers(delta)

	# Hurt stun or death: no control, only physics
	if is_dead or hurt_stun_timer > 0.0:
		is_guarding = false
		_apply_gravity(delta)
		velocity.x = move_toward(velocity.x, 0.0, DECELERATION * 0.5 * delta)
		move_and_slide()
		_update_floor_state()
		_update_visuals()
		return

	var input_axis: float = Input.get_axis(ACTION_MOVE_LEFT, ACTION_MOVE_RIGHT)

	# Guard/Parry input: 누른 순간 패링 창이 열리고, 누르고 있는 동안 가드 (공격·대시 캔슬)
	if Input.is_action_just_pressed(ACTION_PARRY):
		_start_parry(input_axis)

	if Input.is_action_just_pressed(ACTION_SWAP_WEAPON):
		try_swap_weapon()

	# Queue jump input into Jump Buffer
	if Input.is_action_just_pressed(ACTION_JUMP):
		jump_buffer_timer = JUMP_BUFFER_TIME

	# Dash input (Supports Dash Cancel from Attack or Movement)
	if Input.is_action_just_pressed(ACTION_DASH) and dash_cooldown_timer <= 0.0 and dash_charges > 0 and not is_dashing:
		_start_dash(input_axis)

	# Attack input (Supports Dash-Cancel into Attack if dashing)
	if Input.is_action_just_pressed(ACTION_ATTACK) and attack_cooldown_timer <= 0.0:
		if is_dashing:
			_cancel_dash()
		_start_attack(input_axis)

	# Jump execution (Coyote Time, Jump Buffer, Double Jump, and Dash-Jump Cancel)
	if jump_buffer_timer > 0.0:
		if is_dashing:
			_cancel_dash()
		if _can_ground_jump():
			_perform_jump( false )
		elif jumps_remaining > 0:
			_perform_jump( true )

	# Variable jump height on release
	if Input.is_action_just_released(ACTION_JUMP) and velocity.y < 0.0 and not is_dashing:
		velocity.y *= JUMP_CUT_MULTIPLIER

	# Guard is active while held, unless an attack or dash has taken over
	is_guarding = Input.is_action_pressed(ACTION_PARRY) and not is_attacking and not is_dashing
	if not is_guarding:
		parry_window_timer = 0.0

	# Process active Dash or standard Movement + Gravity
	if is_dashing:
		_process_dash(delta)
	else:
		_apply_gravity(delta)
		if parry_window_timer > 0.0:
			# Plant feet while the parry window is open
			velocity.x = move_toward(velocity.x, 0.0, DECELERATION * delta)
		else:
			_process_horizontal_movement(input_axis, delta)

	move_and_slide()
	_update_floor_state()
	_update_visuals()


func _update_timers(delta: float) -> void:
	if is_on_floor():
		coyote_timer = COYOTE_TIME
		jumps_remaining = MAX_JUMPS
	else:
		coyote_timer = maxf(0.0, coyote_timer - delta)

	jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)
	dash_cooldown_timer = maxf(0.0, dash_cooldown_timer - delta)
	_update_dash_recharge(delta)
	attack_cooldown_timer = maxf(0.0, attack_cooldown_timer - delta)
	parry_window_timer = maxf(0.0, parry_window_timer - delta)
	parry_spam_timer = maxf(0.0, parry_spam_timer - delta)
	counter_timer = maxf(0.0, counter_timer - delta)
	hurt_stun_timer = maxf(0.0, hurt_stun_timer - delta)
	_update_posture_regen(delta)

	if is_dashing:
		dash_elapsed += delta

	if is_attacking:
		attack_timer -= delta
		if attack_timer <= 0.0:
			_end_attack()


func _can_ground_jump() -> bool:
	return is_on_floor() or coyote_timer > 0.0


func _perform_jump(is_double_jump: bool) -> void:
	jump_buffer_timer = 0.0
	coyote_timer = 0.0

	if is_double_jump:
		velocity.y = DOUBLE_JUMP_VELOCITY
		jumps_remaining = max(0, jumps_remaining - 1)
		_spawn_jump_ring()
		jumped.emit(2)
	else:
		velocity.y = JUMP_VELOCITY
		jumps_remaining = MAX_JUMPS - 1
		jumped.emit(1)

	# Subtle squash & stretch feedback
	visuals.scale = Vector2(0.82 * signf(facing_direction), 1.22)


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		var gravity_multiplier: float = FALL_GRAVITY_MULTIPLIER if velocity.y > 0.0 else 1.0
		velocity.y = minf(velocity.y + GRAVITY * gravity_multiplier * delta, MAX_FALL_SPEED)


func _process_horizontal_movement(input_axis: float, delta: float) -> void:
	if not is_zero_approx(input_axis) and not is_attacking:
		facing_direction = signf(input_axis)
	elif not is_zero_approx(input_axis) and is_attacking:
		# Allow changing facing slightly if not locked
		pass

	var target_speed: float = input_axis * get_move_speed()
	var accel: float
	if is_on_floor():
		accel = ACCELERATION if not is_zero_approx(input_axis) else DECELERATION
	else:
		accel = AIR_ACCELERATION if not is_zero_approx(input_axis) else AIR_DECELERATION

	velocity.x = move_toward(velocity.x, target_speed, accel * delta)


func _start_dash(input_axis: float) -> void:
	# Dash Cancel: immediately cancel any ongoing melee attack
	if is_attacking:
		_end_attack()
	# Dash also cancels parry pose / whiff recovery
	parry_window_timer = 0.0
	parry_recovery_timer = 0.0

	is_dashing = true
	dash_elapsed = 0.0
	perfect_dodge_available = true
	dash_timer = DASH_DURATION
	dash_cooldown_timer = DASH_COOLDOWN
	afterimage_timer = 0.0
	dash_recharge_timer = DASH_RECHARGE_TIME + DASH_RECHARGE_DELAY
	dash_charges = maxi(dash_charges - 1, 0)
	dash_charges_changed.emit(dash_charges, get_max_dash_charges())

	if not is_zero_approx(input_axis):
		facing_direction = signf(input_axis)
	dash_direction = facing_direction

	velocity.x = dash_direction * DASH_SPEED
	velocity.y = 0.0

	visuals.scale = Vector2(1.28 * dash_direction, 0.78)
	_spawn_afterimage()
	dash_started.emit(dash_direction)


func _process_dash(delta: float) -> void:
	dash_timer -= delta
	afterimage_timer -= delta

	velocity.x = dash_direction * DASH_SPEED
	velocity.y = 0.0

	if afterimage_timer <= 0.0:
		afterimage_timer = AFTERIMAGE_INTERVAL
		_spawn_afterimage()

	if dash_timer <= 0.0:
		_end_dash()


func _cancel_dash() -> void:
	if not is_dashing:
		return
	is_dashing = false
	dash_timer = 0.0
	velocity.x *= 0.65
	dash_ended.emit()


func _end_dash() -> void:
	is_dashing = false
	dash_timer = 0.0
	velocity.x = dash_direction * get_move_speed() * 0.75
	dash_ended.emit()


func _start_attack(input_axis: float) -> void:
	if not is_zero_approx(input_axis):
		facing_direction = signf(input_axis)

	var attack_speed: float = get_attack_speed()
	current_attack_duration = ATTACK_DURATION / attack_speed
	is_attacking = true
	attack_timer = current_attack_duration
	attack_cooldown_timer = ATTACK_COOLDOWN / attack_speed
	combo_step = (combo_step + 1) % 2
	hit_targets.clear()

	# Counter bonus after a successful parry / perfect dodge applies to this swing
	is_counter_attack = counter_timer > 0.0
	counter_timer = 0.0

	# Slight forward momentum on ground/air slash for responsive feel
	if is_zero_approx(input_axis):
		velocity.x = facing_direction * ATTACK_LUNGE_SPEED

	var slash_size: float = 1.25 if is_counter_attack else 1.0
	slash_pivot.scale.x = facing_direction * slash_size
	slash_pivot.scale.y = (1.0 if combo_step == 0 else -1.0) * slash_size
	slash_polygon.visible = true
	slash_collision.disabled = false

	# Animate slash arc
	slash_polygon.rotation = deg_to_rad(-35.0)
	slash_polygon.modulate = Color(1.0, 0.55, 0.25, 1.0) if is_counter_attack else Color(1.0, 0.96, 0.75, 1.0)
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(slash_polygon, "rotation", deg_to_rad(28.0), current_attack_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(slash_polygon, "modulate:a", 0.15, current_attack_duration)

	attack_performed.emit(combo_step, facing_direction)


func _end_attack() -> void:
	is_attacking = false
	attack_timer = 0.0
	slash_polygon.visible = false
	slash_collision.disabled = true
	hit_targets.clear()


func _on_slash_hitbox_body_entered(body: Node2D) -> void:
	if not is_attacking or body == self or body in hit_targets:
		return

	if body.has_method("take_damage"):
		hit_targets.append(body)
		last_hit_was_crit = roll_crit()
		var damage: int = compute_attack_damage(is_counter_attack, last_hit_was_crit)
		body.call("take_damage", damage, facing_direction)
		_trigger_hit_stop(HIT_STOP_DURATION * (2.0 if is_counter_attack else 1.0))
		_trigger_camera_shake(CAMERA_SHAKE_DURATION)
		attack_hit.emit(body, damage)


# =========================================================
# Stats / Equipment (docs/loot_system.md 4.3)
# =========================================================

func _setup_stats() -> void:
	crit_rng.randomize()
	stats = StatBlock.new()
	stats.set_base(StatIds.MAX_HP, float(health.max_health))
	stats.set_base(StatIds.MOVE_SPEED, MOVE_SPEED)
	stats.set_base(StatIds.DASH_CHARGES, float(MAX_DASH_CHARGES))
	stats.set_base(StatIds.ATTACK_POWER, 0.0)
	stats.stats_changed.connect(_on_stats_changed)
	equipment.bind_stat_block(stats)
	_equip_starting_weapon()
	_on_stats_changed()


func _equip_starting_weapon() -> void:
	if starting_weapon_id.is_empty() or equipment.get_item(EquipmentComponent.EquipSlot.WEAPON_1) != null:
		return
	var table: LootTable = load(LOOT_TABLE_PATH) as LootTable
	var base: ItemBase = table.find_base(starting_weapon_id) if table != null else null
	if base == null:
		push_warning("Player: 시작 무기 '%s'를 찾을 수 없음" % starting_weapon_id)
		return
	var item: ItemInstance = ItemInstance.new()
	item.base = base
	equipment.equip(item, EquipmentComponent.EquipSlot.WEAPON_1)


func _on_stats_changed() -> void:
	health.set_max_health(stats.get_stat_int(StatIds.MAX_HP))
	var new_max: int = get_max_dash_charges()
	if new_max > _known_max_dash_charges:
		dash_charges += new_max - _known_max_dash_charges
	_known_max_dash_charges = new_max
	dash_charges = mini(dash_charges, new_max)
	dash_charges_changed.emit(dash_charges, new_max)


func _update_dash_recharge(delta: float) -> void:
	var max_charges: int = get_max_dash_charges()
	if dash_charges >= max_charges:
		return
	dash_recharge_timer -= delta
	if dash_recharge_timer <= 0.0:
		dash_charges += 1
		dash_recharge_timer += DASH_RECHARGE_TIME
		dash_charges_changed.emit(dash_charges, max_charges)


## 패링·저스트 회피 성공 보상: 대시 1회 즉시 환급 (진행 중인 재충전 타이머는 유지).
func _refund_dash_charge() -> void:
	var max_charges: int = get_max_dash_charges()
	if dash_charges >= max_charges:
		return
	dash_charges += 1
	dash_charges_changed.emit(dash_charges, max_charges)


func get_move_speed() -> float:
	return stats.get_stat(StatIds.MOVE_SPEED)


func get_attack_speed() -> float:
	return maxf(stats.get_stat(StatIds.ATTACK_SPEED), MIN_ATTACK_SPEED)


func get_max_dash_charges() -> int:
	return maxi(stats.get_stat_int(StatIds.DASH_CHARGES), 1)


func get_magic_find() -> float:
	return maxf(stats.get_stat(StatIds.MAGIC_FIND), 0.0)


## 무기 1 ↔ 무기 2 교체. 공격 중이거나 다른 슬롯이 비어 있으면 실패.
func try_swap_weapon() -> bool:
	if is_dead or is_attacking:
		return false
	var other: EquipmentComponent.EquipSlot = EquipmentComponent.EquipSlot.WEAPON_2 \
		if equipment.active_weapon == EquipmentComponent.EquipSlot.WEAPON_1 else EquipmentComponent.EquipSlot.WEAPON_1
	var item: ItemInstance = equipment.get_item(other)
	if item == null:
		return false
	equipment.swap_weapons()
	if is_inside_tree() and get_parent() != null:
		FloatingText.spawn(get_parent(), global_position + Vector2(0.0, -56.0),
			item.get_display_name(), Rarity.get_color(item.rarity), 14)
	weapon_swapped.emit(item)
	return true


func roll_crit() -> bool:
	return crit_rng.randf() < stats.get_stat(StatIds.CRIT_CHANCE)


## 공격력 + (속성 피해 합 × 속성 위력), 반격·치명타 배율 적용. 최소 1.
func compute_attack_damage(is_counter: bool, is_crit: bool) -> int:
	var elemental: float = stats.get_stat(StatIds.FIRE_DAMAGE) + stats.get_stat(StatIds.COLD_DAMAGE) \
		+ stats.get_stat(StatIds.LIGHTNING_DAMAGE) + stats.get_stat(StatIds.SHADOW_DAMAGE)
	var total: float = stats.get_stat(StatIds.ATTACK_POWER) + elemental * stats.get_stat(StatIds.ELEMENT_POWER)
	if is_counter:
		total *= COUNTER_DAMAGE_MULTIPLIER
	if is_crit:
		total *= stats.get_stat(StatIds.CRIT_DAMAGE)
	return maxi(roundi(total), 1)


func reduce_incoming_damage(amount: int) -> int:
	if amount <= 0:
		return 0
	var defense: float = maxf(stats.get_stat(StatIds.DEFENSE), 0.0)
	return maxi(roundi(float(amount) * DEFENSE_CONSTANT / (DEFENSE_CONSTANT + defense)), 1)


# =========================================================
# Defense: Parry / Dodge / Hurt
# =========================================================

## 적의 공격을 받는 진입점. AttackInfo.Result 값을 반환한다.
func receive_hit(info: AttackInfo) -> int:
	if is_dead:
		return AttackInfo.Result.IGNORED

	if parry_window_timer > 0.0 and info.parryable:
		_on_parry_success(info)
		return AttackInfo.Result.PARRIED

	if is_dashing and dash_elapsed <= DASH_INVINCIBLE_TIME:
		if perfect_dodge_available and dash_elapsed <= PERFECT_DODGE_WINDOW:
			_on_perfect_dodge()
		return AttackInfo.Result.EVADED

	if health.is_invincible():
		return AttackInfo.Result.IGNORED

	_take_hit(info)
	return AttackInfo.Result.HIT


func _can_parry() -> bool:
	return parry_window_timer <= 0.0 and parry_recovery_timer <= 0.0


func _start_parry(input_axis: float) -> void:
	if is_attacking:
		_end_attack()
	if is_dashing:
		_cancel_dash()
	if not is_zero_approx(input_axis):
		facing_direction = signf(input_axis)

	parry_window_timer = PARRY_WINDOW
	parry_recovery_timer = PARRY_WINDOW + PARRY_WHIFF_RECOVERY
	parry_polygon.visible = true
	visuals.scale = Vector2(0.9 * facing_direction, 1.08)


func _on_parry_success(info: AttackInfo) -> void:
	parry_window_timer = 0.0
	parry_recovery_timer = 0.0
	counter_timer = COUNTER_WINDOW
	health.grant_invincibility(PARRY_INVINCIBLE_TIME)
	_refund_dash_charge()

	if info.source != null and is_instance_valid(info.source):
		var to_source: float = signf(info.source.global_position.x - global_position.x)
		if not is_zero_approx(to_source):
			facing_direction = to_source
		if info.source.has_method("on_parried"):
			info.source.call("on_parried", PARRY_STAGGER)

	velocity.x = -facing_direction * PARRY_PUSHBACK_SPEED
	_spawn_parry_spark(global_position + Vector2(facing_direction * 24.0, -6.0))
	_trigger_hit_stop(PARRY_HIT_STOP_DURATION)
	_trigger_camera_shake(CAMERA_SHAKE_DURATION)
	parried.emit(info.source)


func _on_perfect_dodge() -> void:
	perfect_dodge_available = false
	counter_timer = COUNTER_WINDOW
	_refund_dash_charge()
	_trigger_time_scale(PERFECT_DODGE_TIME_SCALE, PERFECT_DODGE_SLOWMO_DURATION)
	_spawn_afterimage()
	perfect_dodged.emit()


func _take_hit(info: AttackInfo) -> void:
	var dealt: int = health.apply_damage(reduce_incoming_damage(info.damage))
	if dealt <= 0:
		return

	if is_attacking:
		_end_attack()
	if is_dashing:
		_cancel_dash()
	parry_window_timer = 0.0
	parry_recovery_timer = 0.0
	counter_timer = 0.0

	velocity = Vector2(info.direction * HURT_KNOCKBACK.x, HURT_KNOCKBACK.y)
	hurt_stun_timer = HURT_STUN_TIME
	health.grant_invincibility(HURT_INVINCIBLE_TIME)
	visuals.scale = Vector2(1.2 * facing_direction, 0.8)

	FloatingText.spawn(get_parent(), global_position + Vector2(0.0, -40.0), str(dealt), Color(1.0, 0.35, 0.35, 1.0))
	_trigger_hit_stop(HURT_HIT_STOP_DURATION)
	_trigger_camera_shake(CAMERA_SHAKE_DURATION)
	damaged.emit(dealt)


func _on_health_changed(current: int, maximum: int) -> void:
	health_changed.emit(current, maximum)


func _on_health_died() -> void:
	is_dead = true
	hurt_stun_timer = 0.0
	if is_attacking:
		_end_attack()
	if is_dashing:
		_cancel_dash()
	parry_polygon.visible = false

	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(visuals, "rotation", deg_to_rad(-90.0 * facing_direction), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(visuals, "modulate", Color(0.6, 0.6, 0.7, 0.5), 0.35)
	died.emit()


func _spawn_parry_spark(spark_position: Vector2) -> void:
	if get_parent() == null:
		return

	var spark: Polygon2D = Polygon2D.new()
	spark.polygon = PackedVector2Array([
		Vector2(0, -26), Vector2(5, -5), Vector2(26, 0), Vector2(5, 5),
		Vector2(0, 26), Vector2(-5, 5), Vector2(-26, 0), Vector2(-5, -5)
	])
	spark.color = Color(0.85, 0.97, 1.0, 1.0)
	spark.z_index = 15
	get_parent().add_child(spark)
	spark.global_position = spark_position
	spark.scale = Vector2(0.4, 0.4)

	var tween: Tween = spark.create_tween()
	tween.set_parallel(true)
	tween.tween_property(spark, "scale", Vector2(1.6, 1.6), 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(spark, "rotation", deg_to_rad(45.0), 0.2)
	tween.tween_property(spark, "modulate:a", 0.0, 0.2)
	tween.chain().tween_callback(spark.queue_free)


func _trigger_hit_stop(duration: float) -> void:
	_trigger_time_scale(HIT_STOP_TIME_SCALE, duration)


func _trigger_time_scale(time_scale: float, duration: float) -> void:
	hit_stop_id += 1
	var current_id: int = hit_stop_id
	Engine.time_scale = time_scale
	var timer: SceneTreeTimer = get_tree().create_timer(duration, true, false, true)
	timer.timeout.connect(func() -> void:
		if hit_stop_id == current_id:
			Engine.time_scale = 1.0
	)


func _trigger_camera_shake(duration: float) -> void:
	camera_shake_timer = maxf(camera_shake_timer, duration)


func _process_camera_shake(unscaled_delta: float) -> void:
	var camera: Camera2D = get_viewport().get_camera_2d()
	if camera == null:
		return

	if camera_shake_timer > 0.0:
		camera_shake_timer = maxf(0.0, camera_shake_timer - unscaled_delta)
		var progress: float = camera_shake_timer / CAMERA_SHAKE_DURATION
		var intensity: float = CAMERA_SHAKE_STRENGTH * progress
		camera.offset = Vector2(
			randf_range(-intensity, intensity),
			randf_range(-intensity, intensity)
		)
	elif not camera.offset.is_zero_approx():
		camera.offset = Vector2.ZERO


func _spawn_afterimage() -> void:
	if get_parent() == null:
		return

	var ghost: Node2D = Node2D.new()
	ghost.global_position = visuals.global_position
	ghost.scale = Vector2(facing_direction, 1.0)
	ghost.z_index = z_index - 1

	var ghost_body: Polygon2D = Polygon2D.new()
	ghost_body.polygon = body_polygon.polygon
	ghost_body.color = Color(0.25, 0.85, 1.0, 0.65)
	ghost.add_child(ghost_body)

	var ghost_scarf: Polygon2D = Polygon2D.new()
	ghost_scarf.polygon = scarf_polygon.polygon
	ghost_scarf.color = Color(0.1, 0.55, 0.95, 0.5)
	ghost.add_child(ghost_scarf)

	get_parent().add_child(ghost)

	var tween: Tween = ghost.create_tween()
	tween.set_parallel(true)
	tween.tween_property(ghost, "modulate:a", 0.0, 0.22)
	tween.tween_property(ghost, "scale", Vector2(facing_direction * 0.85, 0.85), 0.22)
	tween.chain().tween_callback(ghost.queue_free)


func _spawn_jump_ring() -> void:
	if get_parent() == null:
		return

	var ring: Polygon2D = Polygon2D.new()
	ring.polygon = PackedVector2Array([
		Vector2(-18, -3), Vector2(18, -3),
		Vector2(22, 0), Vector2(18, 3),
		Vector2(-18, 3), Vector2(-22, 0)
	])
	ring.color = Color(0.6, 0.95, 1.0, 0.8)
	ring.global_position = global_position + Vector2(0.0, 22.0)
	get_parent().add_child(ring)

	var tween: Tween = ring.create_tween()
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", Vector2(1.8, 0.3), 0.2)
	tween.tween_property(ring, "modulate:a", 0.0, 0.2)
	tween.chain().tween_callback(ring.queue_free)


func _update_floor_state() -> void:
	var currently_on_floor: bool = is_on_floor()
	if currently_on_floor and not was_on_floor:
		visuals.scale = Vector2(1.18 * facing_direction, 0.84)
		landed.emit()
	was_on_floor = currently_on_floor


func _update_visuals() -> void:
	var target_scale_x: float = facing_direction
	var target_scale_y: float = 1.0
	visuals.scale.x = move_toward(visuals.scale.x, target_scale_x, 6.0 * get_physics_process_delta_time())
	visuals.scale.y = move_toward(visuals.scale.y, target_scale_y, 6.0 * get_physics_process_delta_time())
	if is_zero_approx(visuals.scale.x):
		visuals.scale.x = facing_direction

	if is_dead:
		return
	# I-frame blink & hurt tint
	if health.is_invincible():
		var blink: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.001 * INVINCIBLE_BLINK_SPEED)
		visuals.modulate.a = lerpf(0.35, 1.0, blink)
	else:
		visuals.modulate.a = 1.0
	body_polygon.modulate = Color(1.0, 0.45, 0.45, 1.0) if hurt_stun_timer > 0.0 else Color.WHITE


func _setup_input_map() -> void:
	_register_key_actions(ACTION_MOVE_LEFT, [KEY_LEFT, KEY_A])
	_register_key_actions(ACTION_MOVE_RIGHT, [KEY_RIGHT, KEY_D])
	_register_key_actions(ACTION_JUMP, [KEY_SPACE, KEY_W])
	_register_key_actions(ACTION_DASH, [KEY_SHIFT, KEY_L])
	_register_key_actions(ACTION_ATTACK, [KEY_Z, KEY_J])
	_register_key_actions(ACTION_PARRY, [KEY_X, KEY_K])
	_register_mouse_action(ACTION_ATTACK, MOUSE_BUTTON_LEFT)
	_register_mouse_action(ACTION_PARRY, MOUSE_BUTTON_RIGHT)


func _register_key_actions(action_name: StringName, keys: Array[Key]) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for key_code: Key in keys:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key_code
		event.keycode = key_code
		if not InputMap.action_has_event(action_name, event):
			InputMap.action_add_event(action_name, event)


func _register_mouse_action(action_name: StringName, button: MouseButton) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	if not InputMap.action_has_event(action_name, event):
		InputMap.action_add_event(action_name, event)
