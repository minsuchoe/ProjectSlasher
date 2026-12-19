class_name FloorRun
extends Node2D
## 층 플레이 씬: 층 생성 → 방 빌드 → 문을 지나면 이웃 방으로 → 보스 처치 후 계단으로 다음 층.
## 클리어한 방은 다시 들어와도 적이 나오지 않는다.
## 방 종류별 기능: 보물방 상자(장비 3택1) / 휴식방 모닥불(체력 회복) / 보스방 클리어 시 보스 상자(3택1, 희귀 이상) + 하강 계단.
## F5(playtest_reroll): 새 시드로 층 다시 생성 (개발용).

const RESTART_DELAY: float = 1.5
const INFO_COLOR: Color = Color(0.95, 0.88, 0.45, 1.0)
const CLEAR_COLOR: Color = Color(0.55, 1.0, 0.7, 1.0)
const HEAL_COLOR: Color = Color(0.5, 1.0, 0.55, 1.0)
const ACTION_REROLL: StringName = &"playtest_reroll"

const REWARD_CHOICE_COUNT: int = 3
## 모닥불: 최대 체력의 이 비율만큼 회복.
const REST_HEAL_RATIO: float = 0.5
## 보스방에서 상자와 계단 사이 최소 거리 (칸).
const STAIRS_MIN_GAP: int = 4

## 0이 아니면 이 시드로 첫 층을 만든다 (테스트·버그 재현용).
static var forced_seed: int = 0

var layout: FloorLayout = null
var current_pos: Vector2i = Vector2i.ZERO
var floor_index: int = 1

var _templates: Array[RoomTemplate] = []
var _transitioning: bool = false
var _features: Array[RoomInteractable] = []
var _reward_room: FloorLayout.Room = null
var _reward_chest: RoomInteractable = null

@onready var room: RoomBuilder = $Room
@onready var player: Player = $Player
@onready var camera: Camera2D = $Camera2D
@onready var player_hud: PlayerHud = $HUD/PlayerHud
@onready var minimap: FloorMinimap = $HUD/Minimap
@onready var info_label: Label = $HUD/InfoLabel
@onready var loot_manager: LootManager = $LootManager
@onready var reward_panel: RewardChoicePanel = $HUD/RewardChoicePanel


func _ready() -> void:
	Engine.time_scale = 1.0
	_templates = RoomLibrary.load_all(true)
	player.health_changed.connect(player_hud.set_health)
	player.died.connect(_on_player_died)
	room.room_cleared.connect(_on_room_cleared)
	room.door_entered.connect(_on_door_entered)
	reward_panel.chosen.connect(_on_reward_chosen)
	player_hud.set_health(player.health.current_health, player.health.max_health)
	start_floor(forced_seed if forced_seed != 0 else _random_seed(), 1)


func start_floor(seed_value: int, index: int) -> void:
	floor_index = index
	loot_manager.set_floor(index)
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
	_spawn_room_features(floor_room)
	_update_info()
	_transitioning = false


func get_features() -> Array[RoomInteractable]:
	return _features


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


# --- 방 종류별 기능 ---

## 방을 새로 지을 때마다 호출 (이전 오브젝트는 RoomBuilder.clear()가 지운다).
func _spawn_room_features(floor_room: FloorLayout.Room) -> void:
	_features.clear()
	match floor_room.room_type:
		RoomTemplate.RoomType.TREASURE:
			_add_feature(RoomInteractable.Kind.CHEST, _reward_cell(), floor_room.reward_claimed)
		RoomTemplate.RoomType.REST:
			_add_feature(RoomInteractable.Kind.CAMPFIRE, _reward_cell(), floor_room.rest_used)
		RoomTemplate.RoomType.BOSS:
			if floor_room.cleared:
				_spawn_boss_rewards(floor_room)


func _spawn_boss_rewards(floor_room: FloorLayout.Room) -> void:
	var chest_cell: Vector2i = _reward_cell()
	_add_feature(RoomInteractable.Kind.CHEST, chest_cell, floor_room.reward_claimed, true)
	var exclude: Array[Vector2i] = [chest_cell]
	var stairs_cell: Vector2i = room.find_standing_cell(_room_center_cell(), exclude, STAIRS_MIN_GAP)
	_add_feature(RoomInteractable.Kind.STAIRS, stairs_cell if stairs_cell.x >= 0 else chest_cell)


## 보상 위치(T)가 있으면 그곳, 없으면 방 중앙에 가장 가까운 바닥.
func _reward_cell() -> Vector2i:
	if not room.treasure_cells.is_empty():
		return room.treasure_cells[0]
	var cell: Vector2i = room.find_standing_cell(_room_center_cell())
	return cell if cell.x >= 0 else _room_center_cell()


func _room_center_cell() -> Vector2i:
	return Vector2i(floori(room.rows[0].length() * 0.5), floori(room.rows.size() * 0.5))


func _add_feature(kind: RoomInteractable.Kind, cell: Vector2i, used: bool = false, highlight: bool = false) -> RoomInteractable:
	var feature: RoomInteractable = RoomInteractable.new().setup(kind, used, highlight)
	feature.name = "Feature%s" % RoomInteractable.Kind.keys()[kind].capitalize()
	feature.position = room.cell_to_floor_position(cell)
	room.add_child(feature)
	feature.interacted.connect(_on_feature_interacted)
	_features.append(feature)
	return feature


func _on_feature_interacted(feature: RoomInteractable) -> void:
	var floor_room: FloorLayout.Room = layout.get_room(current_pos)
	match feature.kind:
		RoomInteractable.Kind.CHEST:
			_open_chest(floor_room, feature)
		RoomInteractable.Kind.CAMPFIRE:
			_rest(floor_room, feature)
		RoomInteractable.Kind.STAIRS:
			_descend()


func _open_chest(floor_room: FloorLayout.Room, chest: RoomInteractable) -> void:
	if floor_room.reward_claimed or reward_panel.is_open():
		return
	var is_boss: bool = floor_room.room_type == RoomTemplate.RoomType.BOSS
	if floor_room.reward_choices.is_empty():
		var source: LootGenerator.DropSource = LootGenerator.DropSource.BOSS if is_boss else LootGenerator.DropSource.CHEST
		floor_room.reward_choices = loot_manager.roll_choices(source, REWARD_CHOICE_COUNT)
	_reward_room = floor_room
	_reward_chest = chest
	var title: String = "보스 보상 — 하나를 고르세요" if is_boss else "보물 상자 — 하나를 고르세요"
	reward_panel.open(floor_room.reward_choices, title)


func _on_reward_chosen(_index: int, _item: ItemInstance) -> void:
	if _reward_room != null:
		_reward_room.reward_claimed = true
		_reward_room.reward_choices.clear()
	if _reward_chest != null and is_instance_valid(_reward_chest):
		_reward_chest.mark_used()
	_reward_room = null
	_reward_chest = null


func _rest(floor_room: FloorLayout.Room, campfire: RoomInteractable) -> void:
	if floor_room.rest_used:
		return
	floor_room.rest_used = true
	campfire.mark_used()
	var amount: int = ceili(player.health.max_health * REST_HEAL_RATIO)
	var restored: int = player.health.heal(amount)
	player_hud.show_combat_text("휴식 — 체력 +%d" % restored, HEAL_COLOR)


func _descend() -> void:
	if _transitioning:
		return
	_transitioning = true
	start_floor.call_deferred(_random_seed(), floor_index + 1)


# --- 진행 ---

func _on_door_entered(_door_index: int, side: StringName) -> void:
	if _transitioning:
		return
	var next: Vector2i = layout.neighbor_pos(current_pos, side)
	if not layout.has_room(next):
		return
	_transitioning = true
	enter_room.call_deferred(next, side)


func _on_room_cleared() -> void:
	var floor_room: FloorLayout.Room = layout.get_room(current_pos)
	floor_room.cleared = true
	_update_info()
	if current_pos == layout.boss_pos:
		_spawn_boss_rewards(floor_room)
		player_hud.show_combat_text("%d층 보스 처치! 보상 상자를 열고 계단으로 내려가세요" % floor_index, INFO_COLOR)
	else:
		player_hud.show_combat_text("방 클리어 — 문 개방", CLEAR_COLOR)


func _on_player_died() -> void:
	player_hud.show_death()
	await get_tree().create_timer(RESTART_DELAY, true, false, true).timeout
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()


func _random_seed() -> int:
	return randi_range(1, 2147483646)
