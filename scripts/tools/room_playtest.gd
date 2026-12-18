class_name RoomPlaytest
extends Node2D
## 맵 에디터에서 작업 중인 방을 바로 플레이해 보는 씬.
## Esc(editor_back): 에디터로 복귀 / F5(playtest_reroll): 랜덤 요소(?, e)를 새 시드로 다시 굴리기.

const RESTART_DELAY: float = 1.5
const FALLBACK_ROOM: String = "res://resources/rooms/combat_ruins_hall_01.tres"
const ACTION_BACK: StringName = &"editor_back"
const ACTION_REROLL: StringName = &"playtest_reroll"
const INFO_COLOR: Color = Color(0.95, 0.88, 0.45, 1.0)

## 에디터가 씬 전환 전에 채워 두는 값. 씬이 바뀌어도 유지된다.
static var pending_template: RoomTemplate = null
static var return_scene: String = ""

var _template: RoomTemplate = null
var _seed: int = 0

@onready var room: RoomBuilder = $Room
@onready var player: Player = $Player
@onready var camera: Camera2D = $Camera2D
@onready var player_hud: PlayerHud = $HUD/PlayerHud
@onready var info_label: Label = $HUD/InfoLabel


func _ready() -> void:
	Engine.time_scale = 1.0
	_template = pending_template if pending_template != null else RoomLibrary.load_template(FALLBACK_ROOM)
	player.health_changed.connect(player_hud.set_health)
	player.died.connect(_on_player_died)
	room.room_cleared.connect(_on_room_cleared)
	room.door_entered.connect(_on_door_entered)
	player_hud.set_health(player.health.current_health, player.health.max_health)
	rebuild(randi())


func rebuild(seed_value: int) -> void:
	if _template == null:
		info_label.text = "플레이테스트할 방이 없습니다."
		return
	_seed = seed_value
	room.build(_template, _seed)
	_respawn_player(room.get_player_spawn())
	var size: Vector2 = room.get_size_px()
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(size.x)
	camera.limit_bottom = int(size.y)
	camera.reset_smoothing()
	_update_info()


func _physics_process(_delta: float) -> void:
	camera.global_position = player.global_position


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(ACTION_BACK) and not return_scene.is_empty():
		get_viewport().set_input_as_handled()
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file(return_scene)
	elif event.is_action_pressed(ACTION_REROLL):
		get_viewport().set_input_as_handled()
		rebuild(randi())


func _respawn_player(at: Vector2) -> void:
	player.global_position = at
	player.velocity = Vector2.ZERO
	camera.global_position = at


func _update_info() -> void:
	var back_hint: String = "Esc: 에디터로   " if not return_scene.is_empty() else ""
	info_label.text = "플레이테스트: %s  [%s · %s]   시드 %d   남은 적 %d   |   %sF5: 랜덤 요소 다시 굴리기" % [
		_template.id,
		RoomTemplate.TYPE_NAMES[_template.room_type],
		RoomTemplate.STATUS_NAMES[_template.status],
		_seed,
		room.get_alive_enemy_count(),
		back_hint,
	]


func _on_room_cleared() -> void:
	player_hud.show_combat_text("방 클리어 — 문 개방", INFO_COLOR)
	_update_info()


func _on_door_entered(_door_index: int, side: StringName) -> void:
	player_hud.show_combat_text("%s 문 도달 — 다음 방으로 (테스트: 원위치)" % RoomTemplate.SIDE_NAMES.get(side, "?"), INFO_COLOR)
	_respawn_player.call_deferred(room.get_player_spawn())
	_update_info()


func _on_player_died() -> void:
	player_hud.show_death()
	await get_tree().create_timer(RESTART_DELAY, true, false, true).timeout
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()
