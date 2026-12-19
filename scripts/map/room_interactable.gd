class_name RoomInteractable
extends Node2D
## 방 안의 상호작용 오브젝트: 보물 상자 / 모닥불(휴식) / 하강 계단.
## 플레이어가 가까이 오면 안내 문구를 띄우고, interact(F)를 누르면 interacted를 보낸다.
## 무엇을 할지는 시그널을 받은 쪽(FloorRun)이 정한다. 위치(position)는 바닥 면 중앙.

signal interacted(interactable: RoomInteractable)

enum Kind { CHEST, CAMPFIRE, STAIRS }

const ACTION_INTERACT: StringName = &"interact"
const RANGE_X: float = 44.0
const RANGE_Y: float = 72.0
const PROMPTS: Dictionary = {
	Kind.CHEST: "[F] 상자 열기",
	Kind.CAMPFIRE: "[F] 휴식 (체력 회복)",
	Kind.STAIRS: "[F] 다음 층으로",
}
const USED_PROMPTS: Dictionary = {
	Kind.CHEST: "빈 상자",
	Kind.CAMPFIRE: "꺼진 모닥불",
	Kind.STAIRS: "",
}

const CHEST_COLOR: Color = Color(1.0, 0.85, 0.3, 1.0)
const CHEST_BAND_COLOR: Color = Color(0.5, 0.35, 0.1, 1.0)
const BOSS_CHEST_COLOR: Color = Color(0.85, 0.45, 1.0, 1.0)
const USED_COLOR: Color = Color(0.32, 0.3, 0.28, 1.0)
const FIRE_COLOR: Color = Color(1.0, 0.55, 0.15, 1.0)
const FIRE_CORE_COLOR: Color = Color(1.0, 0.9, 0.4, 1.0)
const LOG_COLOR: Color = Color(0.4, 0.26, 0.14, 1.0)
const STAIRS_COLOR: Color = Color(0.03, 0.03, 0.05, 1.0)
const STAIRS_STEP_COLOR: Color = Color(0.45, 0.5, 0.62, 1.0)

var kind: Kind = Kind.CHEST
## 이미 사용함 (열린 상자·꺼진 모닥불). 계단은 사용 여부와 무관하게 계속 쓸 수 있다.
var used: bool = false
## 보스 상자처럼 색만 다르게 보일 때.
var highlight: bool = false

var _player: Node2D = null
var _in_range: bool = false
var _prompt: Label = null


func setup(p_kind: Kind, p_used: bool = false, p_highlight: bool = false) -> RoomInteractable:
	kind = p_kind
	used = p_used
	highlight = p_highlight
	return self


func _ready() -> void:
	_prompt = Label.new()
	_prompt.add_theme_font_size_override("font_size", 13)
	_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	_prompt.add_theme_constant_override("outline_size", 4)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.size = Vector2(160.0, 20.0)
	_prompt.position = Vector2(-80.0, -62.0)
	_prompt.visible = false
	add_child(_prompt)
	queue_redraw()


func is_usable() -> bool:
	return kind == Kind.STAIRS or not used


func is_player_in_range() -> bool:
	return _in_range


func mark_used() -> void:
	used = true
	_update_prompt()
	queue_redraw()


## 상호작용 실행 (입력·테스트 공용).
func interact() -> bool:
	if not is_usable():
		return false
	interacted.emit(self)
	return true


func _physics_process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node2D
		if _player == null:
			return
	var offset: Vector2 = _player.global_position - global_position
	var in_range: bool = absf(offset.x) <= RANGE_X and absf(offset.y) <= RANGE_Y \
		and not bool(_player.get(&"is_dead"))
	if in_range != _in_range:
		_in_range = in_range
		_update_prompt()
	if _in_range and is_usable() and Input.is_action_just_pressed(ACTION_INTERACT) and not _loot_has_focus():
		interact()


## 바닥 아이템이 줍기 대상이면 F는 줍기에 양보한다.
func _loot_has_focus() -> bool:
	var manager: LootManager = get_tree().get_first_node_in_group(LootManager.GROUP) as LootManager
	return manager != null and manager.get_focused_pickup() != null


func _update_prompt() -> void:
	if _prompt == null:
		return
	var text: String = String(PROMPTS[kind]) if is_usable() else String(USED_PROMPTS[kind])
	_prompt.text = text
	_prompt.modulate = Color.WHITE if is_usable() else Color(0.6, 0.6, 0.65)
	_prompt.visible = _in_range and not text.is_empty()


func _draw() -> void:
	match kind:
		Kind.CHEST:
			_draw_chest()
		Kind.CAMPFIRE:
			_draw_campfire()
		Kind.STAIRS:
			_draw_stairs()


func _draw_chest() -> void:
	var color: Color = USED_COLOR if used else (BOSS_CHEST_COLOR if highlight else CHEST_COLOR)
	draw_rect(Rect2(-14.0, -20.0, 28.0, 20.0), color)
	draw_rect(Rect2(-14.0, -14.0, 28.0, 3.0), CHEST_BAND_COLOR)
	if used:
		# 열린 뚜껑
		draw_rect(Rect2(-14.0, -30.0, 28.0, 5.0), color.lightened(0.1))
	else:
		draw_rect(Rect2(-14.0, -26.0, 28.0, 7.0), color.lightened(0.15))
		draw_rect(Rect2(-3.0, -18.0, 6.0, 6.0), CHEST_BAND_COLOR)


func _draw_campfire() -> void:
	draw_rect(Rect2(-14.0, -5.0, 28.0, 5.0), LOG_COLOR)
	if used:
		draw_rect(Rect2(-8.0, -8.0, 16.0, 3.0), USED_COLOR)
		return
	draw_colored_polygon(PackedVector2Array([Vector2(-10.0, -5.0), Vector2(0.0, -28.0), Vector2(10.0, -5.0)]), FIRE_COLOR)
	draw_colored_polygon(PackedVector2Array([Vector2(-5.0, -5.0), Vector2(0.0, -17.0), Vector2(5.0, -5.0)]), FIRE_CORE_COLOR)


func _draw_stairs() -> void:
	draw_rect(Rect2(-22.0, -36.0, 44.0, 36.0), STAIRS_COLOR)
	for i: int in range(4):
		var w: float = 36.0 - i * 8.0
		draw_rect(Rect2(-w * 0.5, -6.0 - i * 8.0, w, 3.0), STAIRS_STEP_COLOR.darkened(i * 0.2))
