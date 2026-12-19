class_name FloorLayout
extends RefCounted
## 한 층의 방 그래프. 방 하나가 격자 한 칸(grid_pos)을 차지하고, 연결된 방향(sides)으로만 문이 열린다.
## FloorGenerator가 만들고, FloorRun이 런 진행 상태(방문·클리어)를 기록한다.

const SIDE_DIRS: Dictionary = {
	&"left": Vector2i(-1, 0),
	&"right": Vector2i(1, 0),
	&"top": Vector2i(0, -1),
	&"bottom": Vector2i(0, 1),
}
const OPPOSITE: Dictionary = {
	&"left": &"right",
	&"right": &"left",
	&"top": &"bottom",
	&"bottom": &"top",
}

var floor_seed: int = 0
var floor_index: int = 1
## Vector2i -> Room
var rooms: Dictionary = {}
## 생성 순서 (주경로 먼저, 이어서 분기). 결정적 순회용.
var order: Array[Vector2i] = []
var main_path: Array[Vector2i] = []
var start_pos: Vector2i = Vector2i.ZERO
var boss_pos: Vector2i = Vector2i.ZERO
## 승인된 방이 없어 AI 초안으로 대체한 조합 목록 — 디자이너가 만들어야 할 방 목록이 된다.
var content_gaps: PackedStringArray = PackedStringArray()


func get_room(pos: Vector2i) -> Room:
	return rooms.get(pos) as Room


func has_room(pos: Vector2i) -> bool:
	return rooms.has(pos)


func add_room(pos: Vector2i, room_type: int, on_main_path: bool) -> Room:
	var room: Room = Room.new()
	room.grid_pos = pos
	room.room_type = room_type
	room.on_main_path = on_main_path
	rooms[pos] = room
	order.append(pos)
	return room


func connect_rooms(a: Vector2i, b: Vector2i) -> void:
	var side: StringName = side_toward(a, b)
	get_room(a).add_side(side)
	get_room(b).add_side(OPPOSITE[side])


func neighbor_pos(pos: Vector2i, side: StringName) -> Vector2i:
	return pos + (SIDE_DIRS[side] as Vector2i)


static func side_toward(from: Vector2i, to: Vector2i) -> StringName:
	var delta: Vector2i = to - from
	for side: StringName in SIDE_DIRS:
		if SIDE_DIRS[side] == delta:
			return side
	push_error("FloorLayout: 인접하지 않은 방 연결 %s -> %s" % [from, to])
	return &""


func get_bounds() -> Rect2i:
	var rect: Rect2i = Rect2i(start_pos, Vector2i.ONE)
	for pos: Vector2i in order:
		rect = rect.expand(pos).expand(pos + Vector2i.ONE)
	return rect


class Room:
	var grid_pos: Vector2i = Vector2i.ZERO
	var room_type: int = RoomTemplate.RoomType.COMBAT
	var sides: Array[StringName] = []
	var on_main_path: bool = false
	var template: RoomTemplate = null
	## 승인된 방이 없어 런타임 AI 초안으로 채운 방.
	var is_fallback: bool = false
	var build_seed: int = 0
	var visited: bool = false
	var cleared: bool = false
	## 보물방·보스방 상자: 처음 열 때 굴린 선택지 (닫았다 다시 열어도 같음), 하나 고르면 claimed.
	var reward_choices: Array[ItemInstance] = []
	var reward_claimed: bool = false
	## 휴식방 모닥불 사용 여부.
	var rest_used: bool = false

	func add_side(side: StringName) -> void:
		if not sides.has(side):
			sides.append(side)
