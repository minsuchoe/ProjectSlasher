class_name RoomCanvas
extends Control
## 맵 에디터 격자 캔버스.
## 좌클릭 드래그: 현재 브러시로 칠하기 / 우클릭 드래그: 지우기 / Shift+드래그: 사각형 채우기.

signal stroke_started()
signal grid_changed()
signal cell_hovered(cell: Vector2i)

const GRID_LINE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.06)
const BORDER_LINE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.25)
const REACHABLE_COLOR: Color = Color(0.4, 1.0, 0.55, 0.55)
const HIGHLIGHT_COLOR: Color = Color(1.0, 0.25, 0.25, 0.95)
const HOVER_COLOR: Color = Color(1.0, 1.0, 1.0, 0.7)
const LETTER_CHARS: String = "?DPEeT"

var rows: PackedStringArray = PackedStringArray()
var brush: String = RoomTiles.SOLID
var show_reachable: bool = true
var reachable: Dictionary = {}
var highlight_cells: Array[Vector2i] = []

var _paint_char: String = ""
var _last_cell: Vector2i = Vector2i(-1, -1)
var _rect_start: Vector2i = Vector2i(-1, -1)
var _hover: Vector2i = Vector2i(-1, -1)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(queue_redraw)


func set_rows(new_rows: PackedStringArray) -> void:
	rows = new_rows.duplicate()
	queue_redraw()


func grid_width() -> int:
	return 0 if rows.is_empty() else rows[0].length()


func grid_height() -> int:
	return rows.size()


func cell_size() -> float:
	if rows.is_empty():
		return 1.0
	return maxf(4.0, floorf(minf(size.x / grid_width(), size.y / grid_height())))


func grid_origin() -> Vector2:
	var cs: float = cell_size()
	return ((size - Vector2(grid_width(), grid_height()) * cs) * 0.5).floor()


func cell_at(local_pos: Vector2) -> Vector2i:
	var cs: float = cell_size()
	var p: Vector2 = (local_pos - grid_origin()) / cs
	var cell: Vector2i = Vector2i(floori(p.x), floori(p.y))
	if cell.x < 0 or cell.y < 0 or cell.x >= grid_width() or cell.y >= grid_height():
		return Vector2i(-1, -1)
	return cell


func _gui_input(event: InputEvent) -> void:
	if rows.is_empty():
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
		var cell: Vector2i = cell_at(mb.position)
		if mb.pressed and cell.x >= 0 and _paint_char.is_empty():
			_paint_char = brush if mb.button_index == MOUSE_BUTTON_LEFT else RoomTiles.EMPTY
			stroke_started.emit()
			if mb.shift_pressed:
				_rect_start = cell
			else:
				_last_cell = cell
				if _set_cell(cell, _paint_char):
					grid_changed.emit()
		elif not mb.pressed and not _paint_char.is_empty():
			if _rect_start.x >= 0:
				var end: Vector2i = cell if cell.x >= 0 else _hover
				if end.x >= 0:
					_fill_rect(_rect_start, end, _paint_char)
					grid_changed.emit()
			_paint_char = ""
			_rect_start = Vector2i(-1, -1)
			_last_cell = Vector2i(-1, -1)
		accept_event()
		queue_redraw()
		return
	var mm: InputEventMouseMotion = event as InputEventMouseMotion
	if mm != null:
		var cell_m: Vector2i = cell_at(mm.position)
		if cell_m != _hover:
			_hover = cell_m
			cell_hovered.emit(cell_m)
			queue_redraw()
		if not _paint_char.is_empty() and _rect_start.x < 0 and cell_m.x >= 0 and _last_cell.x >= 0:
			var changed: bool = false
			for c: Vector2i in Geometry2D.bresenham_line(_last_cell, cell_m):
				changed = _set_cell(c, _paint_char) or changed
			_last_cell = cell_m
			if changed:
				grid_changed.emit()


func _set_cell(cell: Vector2i, c: String) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.y >= rows.size() or cell.x >= rows[cell.y].length():
		return false
	var row: String = rows[cell.y]
	if row[cell.x] == c:
		return false
	rows[cell.y] = row.substr(0, cell.x) + c + row.substr(cell.x + 1)
	queue_redraw()
	return true


func _fill_rect(a: Vector2i, b: Vector2i, c: String) -> void:
	for y: int in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x: int in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			_set_cell(Vector2i(x, y), c)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.05, 0.07))
	if rows.is_empty():
		return
	var cs: float = cell_size()
	var origin: Vector2 = grid_origin()
	var font: Font = ThemeDB.fallback_font
	var font_size: int = int(cs * 0.6)
	var w: int = grid_width()
	var h: int = grid_height()
	for y: int in h:
		for x: int in rows[y].length():
			var c: String = rows[y][x]
			var rect: Rect2 = Rect2(origin + Vector2(x, y) * cs, Vector2(cs, cs))
			if c == RoomTiles.PLATFORM:
				draw_rect(rect, RoomTiles.color_of(RoomTiles.EMPTY))
				draw_rect(Rect2(rect.position, Vector2(cs, maxf(3.0, cs * 0.3))), RoomTiles.color_of(c))
			elif RoomTiles.is_marker(c):
				draw_rect(rect, RoomTiles.color_of(RoomTiles.EMPTY))
				draw_rect(rect.grow(-cs * 0.15), RoomTiles.color_of(c))
			else:
				draw_rect(rect, RoomTiles.color_of(c))
			if LETTER_CHARS.contains(c) and font_size >= 8:
				draw_string(font, rect.position + Vector2(0.0, cs * 0.75), c, HORIZONTAL_ALIGNMENT_CENTER, cs, font_size, Color(0.05, 0.05, 0.07))
	for x: int in range(w + 1):
		draw_line(origin + Vector2(x * cs, 0.0), origin + Vector2(x * cs, h * cs), GRID_LINE_COLOR)
	for y: int in range(h + 1):
		draw_line(origin + Vector2(0.0, y * cs), origin + Vector2(w * cs, y * cs), GRID_LINE_COLOR)
	draw_rect(Rect2(origin, Vector2(w, h) * cs), BORDER_LINE_COLOR, false, 1.0)
	if show_reachable:
		for cell: Vector2i in reachable:
			draw_circle(origin + (Vector2(cell) + Vector2(0.5, 0.75)) * cs, maxf(1.5, cs * 0.12), REACHABLE_COLOR)
	for cell: Vector2i in highlight_cells:
		draw_rect(Rect2(origin + Vector2(cell) * cs, Vector2(cs, cs)).grow(-1.0), HIGHLIGHT_COLOR, false, 2.0)
	if _rect_start.x >= 0 and _hover.x >= 0:
		var a: Vector2i = Vector2i(mini(_rect_start.x, _hover.x), mini(_rect_start.y, _hover.y))
		var b: Vector2i = Vector2i(maxi(_rect_start.x, _hover.x), maxi(_rect_start.y, _hover.y))
		draw_rect(Rect2(origin + Vector2(a) * cs, Vector2(b - a + Vector2i.ONE) * cs), HOVER_COLOR, false, 2.0)
	elif _hover.x >= 0:
		draw_rect(Rect2(origin + Vector2(_hover) * cs, Vector2(cs, cs)), HOVER_COLOR, false, 1.0)
