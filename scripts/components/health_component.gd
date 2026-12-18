class_name HealthComponent
extends Node
## 체력과 무적 시간을 관리하는 재사용 컴포넌트.

signal health_changed(current: int, maximum: int)
signal damaged(amount: int)
signal healed(amount: int)
signal died()

@export var max_health: int = 100

var current_health: int = 0
var invincible_timer: float = 0.0


func _ready() -> void:
	current_health = max_health


func _physics_process(delta: float) -> void:
	if invincible_timer > 0.0:
		invincible_timer = maxf(0.0, invincible_timer - delta)


func is_alive() -> bool:
	return current_health > 0


func is_invincible() -> bool:
	return invincible_timer > 0.0


func grant_invincibility(duration: float) -> void:
	invincible_timer = maxf(invincible_timer, duration)


## 실제로 깎인 체력을 반환한다. 무적이거나 이미 죽었으면 0.
func apply_damage(amount: int) -> int:
	if amount <= 0 or not is_alive() or is_invincible():
		return 0
	var dealt: int = mini(amount, current_health)
	current_health -= dealt
	damaged.emit(dealt)
	health_changed.emit(current_health, max_health)
	if current_health <= 0:
		died.emit()
	return dealt


## 최대 체력 변경. 늘어난 만큼 현재 체력도 늘고, 줄어들면 새 최대치로 제한한다.
func set_max_health(new_max: int) -> void:
	new_max = maxi(new_max, 1)
	if new_max == max_health:
		return
	var increase: int = maxi(new_max - max_health, 0)
	max_health = new_max
	if is_alive():
		current_health = clampi(current_health + increase, 1, max_health)
	health_changed.emit(current_health, max_health)


func heal(amount: int) -> int:
	if amount <= 0 or not is_alive():
		return 0
	var restored: int = mini(amount, max_health - current_health)
	if restored > 0:
		current_health += restored
		healed.emit(restored)
		health_changed.emit(current_health, max_health)
	return restored
