class_name FloorMinimap
extends Control
## 우상단 미니맵. 방문한 방은 채워서, 방문한 방과 연결된 방은 테두리로만 표시한다.
## 방 종류 색: 시작(흰) 보스(빨강) 보물(노랑) 상점(초록) 휴식(파랑) 이벤트(보라).
## show_all=true면 전체 공개(디버그). AI 대체 방은 작은 분홍 점으로 표시(개발용).

const CELL: float = 18.0
const GAP: float = 6.0
const PADDING: float = 8.0
const BACKGROUND_COLOR: Color = Color(0.0, 0.0, 0.0, 0.45)
const ROOM_COLOR: Color = Color(0.45, 0.5, 0.62, 1.0)
const UNKNOWN_COLOR: Color = Color(0.45, 0.5, 0.62, 0.6)
const CURRENT_COLOR: Color = Color(1.0, 1.0, 1.0, 1.0)
const LINK_COLOR: Color = Color(0.7, 0.75, 0.85, 0.8)
const FALLBACK_COLOR: Color = Color(1.0, 0.3, 0.8, 1.0)
const TYPE_COLORS: Dictionary = {
	RoomTemplate.RoomType.START: Color(0.95, 0.95, 0.95),
	RoomTemplate.RoomType.BOSS: Color(0.95, 0.3, 0.3),
	RoomTemplate.RoomType.TREASURE: Color(1.0, 0.85, 0.3),
	RoomTemplate.RoomType.SHOP: Color(0.4, 0.9, 0.5),
	RoomTemplate.RoomType.REST: Color(0.4, 0.7, 1.0),
	RoomTemplate.RoomType.EVENT: Color(0.75, 0.5, 1.0),
}

var layout: FloorLayout = null
var current: Vector2i = Vector2i.ZERO
var show_all: bool = false
var show_fallback: bool = true


func set_state(p_layout: FloorLayout, p_current: Vector2i) -> void:
	layout = p_layout
	current = p_current
	if layout != null:
		var bounds: Rect2i = layout.get_bounds()
		custom_minimum_size = Vector2(bounds.size) * (CELL + GAP) - Vector2(GAP, GAP) + Vector2(PADDING, PADDING) * 2.0
		reset_size()
	queue_redraw()


func is_room_known(pos: Vector2i) -> bool:
	if show_all:
		return true
	var room: FloorLayout.Room = layout.get_room(pos)
	if room.visited:
		return true
	for side: StringName in room.sides:
		var neighbor: FloorLayout.Room = layout.get_room(layout.neighbor_pos(pos, side))
		if neighbor != null and neighbor.visited:
			return true
	return false


func _cell_rect(pos: Vector2i) -> Rect2:
	var bounds: Rect2i = layout.get_bounds()
	var origin: Vector2 = Vector2(PADDING, PADDING) + Vector2(pos - bounds.position) * (CELL + GAP)
	return Rect2(origin, Vector2(CELL, CELL))


func _draw() -> void:
	if layout == null or layout.rooms.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND_COLOR)
	for pos: Vector2i in layout.order:
		if not is_room_known(pos):
			continue
		var room: FloorLayout.Room = layout.get_room(pos)
		var rect: Rect2 = _cell_rect(pos)
		for side: StringName in room.sides:
			var other: Vector2i = layout.neighbor_pos(pos, side)
			if is_room_known(other) and (room.visited or layout.get_room(other).visited or show_all):
				draw_line(rect.get_center(), _cell_rect(other).get_center(), LINK_COLOR, 2.0)
	for pos: Vector2i in layout.order:
		if not is_room_known(pos):
			continue
		var room_d: FloorLayout.Room = layout.get_room(pos)
		var rect_d: Rect2 = _cell_rect(pos)
		var color: Color = TYPE_COLORS.get(room_d.room_type, ROOM_COLOR)
		if room_d.visited or show_all:
			draw_rect(rect_d, color.darkened(0.15) if room_d.visited else color.darkened(0.5))
		else:
			draw_rect(rect_d, BACKGROUND_COLOR)
			draw_rect(rect_d, UNKNOWN_COLOR if not TYPE_COLORS.has(room_d.room_type) else color, false, 2.0)
		if pos == current:
			draw_rect(rect_d.grow(3.0), CURRENT_COLOR, false, 2.0)
		if show_fallback and room_d.is_fallback and (room_d.visited or show_all):
			draw_circle(rect_d.position + Vector2(CELL - 4.0, 4.0), 3.0, FALLBACK_COLOR)
