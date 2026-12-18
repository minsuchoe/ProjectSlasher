class_name PlayerHud
extends Control
## 플레이어 체력바(지연 감소 트레일 포함)와 전투 알림 텍스트.

const BAR_WIDTH: float = 260.0
const TRAIL_DELAY: float = 0.35
const TRAIL_SPEED: float = 0.9
const COMBAT_TEXT_DURATION: float = 0.7

@onready var hp_fill: ColorRect = $HpBar/HpFill
@onready var hp_trail: ColorRect = $HpBar/HpTrail
@onready var hp_label: Label = $HpBar/HpLabel
@onready var combat_label: Label = $CombatLabel
@onready var death_label: Label = $DeathLabel

var _target_ratio: float = 1.0
var _trail_ratio: float = 1.0
var _trail_delay_timer: float = 0.0
var _combat_tween: Tween = null


func _ready() -> void:
	combat_label.visible = false
	death_label.visible = false


func _process(delta: float) -> void:
	# HUD runs on real time so hit stop / slow motion doesn't freeze it
	var unscaled_delta: float = delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
	if _trail_delay_timer > 0.0:
		_trail_delay_timer = maxf(0.0, _trail_delay_timer - unscaled_delta)
	elif _trail_ratio > _target_ratio:
		_trail_ratio = maxf(_target_ratio, _trail_ratio - TRAIL_SPEED * unscaled_delta)
	hp_trail.size.x = BAR_WIDTH * _trail_ratio


func set_health(current: int, maximum: int) -> void:
	var ratio: float = clampf(float(current) / float(maxi(1, maximum)), 0.0, 1.0)
	if ratio < _target_ratio:
		_trail_delay_timer = TRAIL_DELAY
	else:
		_trail_ratio = maxf(_trail_ratio, ratio)
	_target_ratio = ratio
	hp_fill.size.x = BAR_WIDTH * ratio
	hp_label.text = "HP  %d / %d" % [current, maximum]


func show_combat_text(text: String, color: Color) -> void:
	combat_label.text = text
	combat_label.add_theme_color_override("font_color", color)
	combat_label.visible = true
	combat_label.modulate.a = 1.0
	combat_label.scale = Vector2(1.3, 1.3)

	if _combat_tween != null and _combat_tween.is_valid():
		_combat_tween.kill()
	_combat_tween = create_tween()
	_combat_tween.set_ignore_time_scale(true)
	_combat_tween.tween_property(combat_label, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_combat_tween.tween_interval(COMBAT_TEXT_DURATION * 0.5)
	_combat_tween.tween_property(combat_label, "modulate:a", 0.0, COMBAT_TEXT_DURATION * 0.5)


func show_death() -> void:
	death_label.visible = true
