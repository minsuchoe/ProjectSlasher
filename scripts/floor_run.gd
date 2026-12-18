class_name FloorRun
extends Node2D
## 층 플레이 씬: 층 생성 → 방 빌드 → 문을 지나면 이웃 방으로 → 보스방 클리어 시 다음 층.
## 클리어한 방은 다시 들어와도 적이 나오지 않는다.
## F5(playtest_reroll): 새 시드로 층 다시 생성 (개발용).

const RESTART_DELAY: float = 1.5
const NEXT_FLOOR_DELAY: float = 2.5
const INFO_COLOR: Color = Color(0.95, 0.88, 0.45, 1.0)
const CLEAR_COLOR: Color = Color(0.55, 1.0, 0.7, 1.0)
const ACTION_REROLL: StringName = &"playtest_reroll"

## 0이 아니면 이 시드로 첫 층을 만든다 (테스트·버그 재현용).
static var forced_seed: int = 0

var layout: FloorLayout = null
var current_pos: Vector2i = Vector2i.ZERO
var floor_index: int = 1

var _templates: Array[RoomTemplate] = []
var _transitioning: bool = false
var _floor_cleared: bool = false

@onready var room: RoomBuilder = $Room
@onready var player: Player = $Player
@onready var camera: Camera2D = $Camera2D
@onready var player_hud: PlayerHud = $HUD/PlayerHud
@onready var minimap: FloorMinimap = $HUD/Minimap
@onready var info_label: Label = $HUD/InfoLabel
@onready var loot_manager: LootManager = $LootManager


func _ready() -> void:
	Engine.time_scale = 1.0
	_templates = RoomLibrary.load_all(true)
	player.health_changed.connect(player_hud.set_health)
	player.died.connect(_on_player_died)
	room.room_cleared.connect(_on_room_cleared)
	room.door_entered.connect(_on_door_entered)
	player_hud.set_health(player.health.current_health, player.health.max_health)
	start_floor(forced_seed if forced_seed != 0 else _random_seed(), 1)


func start_floor(seed_value: int, index: int) -> void:
	floor_index = index
	loot_manager.set_floor(index)
	_floor_cleared = false
	layout = FloorGenerator.generate(seed_value, _templates, {"floor_index": index})
	if not layout.content_gaps.is_empty():
		print("[층 %d · 시드 %d] 승인된 방이 없어 AI 초안으로 대체한 조합: %s" % [
			index, seed_value, ", ".join(layout.content_gaps)])
	enter_room(layout.start_pos, &"")


## from_side: 이전 방에서 통과한 문의 방향 (""이면 층 시작).
func enter_room(pos: Vector2i, from_side: StringName) -> void:
	current_pos = pos
	var floor_room: FloorLayout.Room = layout.get_room(pos)
	room.build(floor_room.template, floor_room.build_seed, floor_room.sides, not floor_room.cleared)
	floor_room.visited = true
	if room.get_alive_enemy_count() == 0:
		floor_room.cleared = true
	var spawn: Vector2 = room.get_player_spawn() if from_side == &"" \
		else room.get_entry_for_side(FloorLayout.OPPOSITE[from_side])
	_place_player(spawn)
	var size_px: Vector2 = room.get_size_px()
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(size_px.x)
	camera.limit_bottom = int(size_px.y)
	camera.reset_smoothing()
	minimap.set_state(layout, pos)
	_update_info()
	_transitioning = false
	if pos == layout.boss_pos and floor_room.cleared:
		_on_floor_cleared()


func _physics_process(_delta: float) -> void:
	camera.global_position = player.global_position


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(ACTION_REROLL):
		get_viewport().set_input_as_handled()
		start_floor(_random_seed(), floor_index)


func _place_player(at: Vector2) -> void:
	player.global_position = at
	player.velocity = Vector2.ZERO
	camera.global_position = at


func _update_info() -> void:
	var floor_room: FloorLayout.Room = layout.get_room(current_pos)
	info_label.text = "층 %d (시드 %d)   %s 방 · %s%s   남은 적 %d   |   F5: 새 층 (개발용)" % [
		floor_index,
		layout.floor_seed,
		RoomTemplate.TYPE_NAMES[floor_room.room_type],
		floor_room.template.id,
		"  [AI 대체]" if floor_room.is_fallback else "",
		room.get_alive_enemy_count(),
	]


func _on_door_entered(_door_index: int, side: StringName) -> void:
	if _transitioning:
		return
	var next: Vector2i = layout.neighbor_pos(current_pos, side)
	if not layout.has_room(next):
		return
	_transitioning = true
	enter_room.call_deferred(next, side)


func _on_room_cleared() -> void:
	layout.get_room(current_pos).cleared = true
	_update_info()
	if current_pos == layout.boss_pos:
		_on_floor_cleared()
	else:
		player_hud.show_combat_text("방 클리어 — 문 개방", CLEAR_COLOR)


func _on_floor_cleared() -> void:
	if _floor_cleared:
		return
	_floor_cleared = true
	player_hud.show_combat_text("%d층 클리어! 다음 층으로 내려갑니다" % floor_index, INFO_COLOR)
	var cleared_index: int = floor_index
	await get_tree().create_timer(NEXT_FLOOR_DELAY, true, false, true).timeout
	if is_inside_tree() and floor_index == cleared_index:
		start_floor(_random_seed(), floor_index + 1)


func _on_player_died() -> void:
	player_hud.show_death()
	await get_tree().create_timer(RESTART_DELAY, true, false, true).timeout
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()


func _random_seed() -> int:
	return randi_range(1, 2147483646)
