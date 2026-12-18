class_name StaggerComponent
extends Node
## 그로기(경직) 게이지. 가득 차면 groggy_duration 동안 무방비 상태가 된다.

signal stagger_changed(current: float, maximum: float)
signal groggy_started()
signal groggy_ended()

@export var max_stagger: float = 100.0
## 마지막 누적 후 감소가 시작되기까지의 시간
@export var decay_delay: float = 1.5
## 초당 감소량
@export var decay_rate: float = 18.0
@export var groggy_duration: float = 2.5

var current_stagger: float = 0.0
var is_groggy: bool = false

var _decay_delay_timer: float = 0.0
var _groggy_timer: float = 0.0


func _physics_process(delta: float) -> void:
	if is_groggy:
		_groggy_timer = maxf(0.0, _groggy_timer - delta)
		current_stagger = max_stagger * (_groggy_timer / groggy_duration)
		stagger_changed.emit(current_stagger, max_stagger)
		if _groggy_timer <= 0.0:
			_end_groggy()
		return

	if _decay_delay_timer > 0.0:
		_decay_delay_timer = maxf(0.0, _decay_delay_timer - delta)
	elif current_stagger > 0.0:
		current_stagger = maxf(0.0, current_stagger - decay_rate * delta)
		stagger_changed.emit(current_stagger, max_stagger)


func add_stagger(amount: float) -> void:
	if is_groggy or amount <= 0.0:
		return
	current_stagger = minf(max_stagger, current_stagger + amount)
	_decay_delay_timer = decay_delay
	stagger_changed.emit(current_stagger, max_stagger)
	if current_stagger >= max_stagger:
		_start_groggy()


func _start_groggy() -> void:
	is_groggy = true
	_groggy_timer = groggy_duration
	groggy_started.emit()


func _end_groggy() -> void:
	is_groggy = false
	current_stagger = 0.0
	_decay_delay_timer = 0.0
	stagger_changed.emit(current_stagger, max_stagger)
	groggy_ended.emit()
