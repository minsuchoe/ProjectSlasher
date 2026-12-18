class_name RoomValidator
extends RefCounted
## 방 격자 검증기. 형식 오류와 "플레이어가 실제로 지나갈 수 있는가"(도달성)를 검사한다.
## 도달성은 플레이어 점프 물리(Player 상수)에서 계산한 높이로 근사하며,
## 랜덤 블록(?)은 "전부 막힘"/"전부 빔" 두 경우를 모두 통과해야 한다.
## 결과: {"issues": Array[Dictionary{severity, message, cells}], "reachable": Dictionary[Vector2i, bool]}

const SEVERITY_ERROR: String = "error"
const SEVERITY_WARNING: String = "warning"
const MIN_WIDTH: int = 12
const MIN_HEIGHT: int = 8
const MIN_DOOR_SIZE: int = 3
## 위로 점프할 때 수평 최대 칸 수 / 같은 높이·아래로 점프할 때.
const JUMP_DX_UP: int = 6
const JUMP_DX_FLAT: int = 9
const INVALID_CELL: Vector2i = Vector2i(-1, -1)
## 아래쪽 문으로 들어올 때 착지 칸을 찾는 반경(칸).
const BOTTOM_ENTRY_RANGE: int = 6


## 2단 점프 최대 상승 높이(칸). Player 물리 상수가 바뀌면 자동으로 따라간다.
static func max_rise_tiles() -> int:
	var g: float = Player.GRAVITY
	var rise_px: float = (pow(Player.JUMP_VELOCITY, 2.0) + pow(Player.DOUBLE_JUMP_VELOCITY, 2.0)) / (2.0 * g)
	return floori(rise_px / float(RoomTemplate.TILE_SIZE))


static func validate(template: RoomTemplate) -> Dictionary:
	return validate_rows(template.get_rows(), template.room_type)


static func has_errors(result: Dictionary) -> bool:
	for issue: Dictionary in result["issues"]:
		if issue["severity"] == SEVERITY_ERROR:
			return true
	return false


static func validate_rows(rows: PackedStringArray, room_type: int) -> Dictionary:
	var issues: Array[Dictionary] = []
	var result: Dictionary = {"issues": issues, "reachable": {}}
	if rows.size() < MIN_HEIGHT:
		_add(issues, SEVERITY_ERROR, "높이가 %d칸 — 최소 %d칸 필요" % [rows.size(), MIN_HEIGHT])
		return result
	var w: int = rows[0].length()
	var h: int = rows.size()
	for y: int in h:
		if rows[y].length() != w:
			_add(issues, SEVERITY_ERROR, "%d번째 줄 길이 %d칸 (첫 줄은 %d칸)" % [y, rows[y].length(), w])
			return result
	if w < MIN_WIDTH:
		_add(issues, SEVERITY_ERROR, "너비가 %d칸 — 최소 %d칸 필요" % [w, MIN_WIDTH])
		return result

	var unknown: Array[Vector2i] = []
	var bad_border: Array[Vector2i] = []
	var bad_door: Array[Vector2i] = []
	for y: int in h:
		for x: int in w:
			var c: String = rows[y][x]
			var cell: Vector2i = Vector2i(x, y)
			var on_border: bool = x == 0 or y == 0 or x == w - 1 or y == h - 1
			var is_corner: bool = (x == 0 or x == w - 1) and (y == 0 or y == h - 1)
			if not RoomTiles.is_valid(c):
				unknown.append(cell)
			elif on_border and c != RoomTiles.SOLID and c != RoomTiles.DOOR:
				bad_border.append(cell)
			elif c == RoomTiles.DOOR and (not on_border or is_corner):
				bad_door.append(cell)
	if not unknown.is_empty():
		_add(issues, SEVERITY_ERROR, "알 수 없는 문자 %d칸" % unknown.size(), unknown)
	if not bad_border.is_empty():
		_add(issues, SEVERITY_ERROR, "가장자리는 벽(#) 또는 문(D)만 가능 — %d칸 위반" % bad_border.size(), bad_border)
	if not bad_door.is_empty():
		_add(issues, SEVERITY_ERROR, "문(D)은 모서리가 아닌 가장자리에만 둘 수 있음", bad_door)

	var doors: Array[Dictionary] = RoomTemplate.find_doors(rows)
	if doors.is_empty():
		_add(issues, SEVERITY_ERROR, "문이 하나도 없음 — 다른 방과 연결할 수 없음")
	for door: Dictionary in doors:
		var cells: Array[Vector2i] = door["cells"]
		if cells.size() < MIN_DOOR_SIZE:
			_add(issues, SEVERITY_WARNING, "%s 문 폭 %d칸 — 최소 %d칸 권장" % [_side_name(door), cells.size(), MIN_DOOR_SIZE], cells)

	var spawns: Array[Vector2i] = RoomTemplate.find_chars(rows, RoomTiles.PLAYER_SPAWN)
	if spawns.size() > 1:
		_add(issues, SEVERITY_WARNING, "플레이어 시작(P)이 %d개 — 첫 번째만 사용" % spawns.size(), spawns)
	var enemies: Array[Vector2i] = RoomTemplate.find_chars(rows, RoomTiles.ENEMY + RoomTiles.ENEMY_OPTIONAL)
	if room_type == RoomTemplate.RoomType.COMBAT and RoomTemplate.find_chars(rows, RoomTiles.ENEMY).is_empty():
		_add(issues, SEVERITY_WARNING, "전투방인데 확정 적(E)이 없음")
	var treasures: Array[Vector2i] = RoomTemplate.find_chars(rows, RoomTiles.TREASURE)
	if room_type == RoomTemplate.RoomType.TREASURE and treasures.is_empty():
		_add(issues, SEVERITY_WARNING, "보물방인데 보상(T)이 없음")

	if has_errors(result):
		return result

	var max_rise: int = max_rise_tiles()
	var reachable_union: Dictionary = {}
	for pass_index: int in 2:
		var random_as_solid: bool = pass_index == 0
		var suffix: String = "" if RoomTemplate.find_chars(rows, RoomTiles.RANDOM_SOLID).is_empty() \
			else ("  (랜덤 블록 전부 막힘 시)" if random_as_solid else "  (랜덤 블록 전부 빔 시)")
		var grid: Grid = Grid.new(rows, random_as_solid)
		var visited_all: Dictionary = {}
		for i: int in doors.size():
			var entry: Vector2i = _door_entry(grid, doors[i])
			if entry == INVALID_CELL:
				_add(issues, SEVERITY_ERROR, "%s 문으로 들어오면 설 곳이 없음%s" % [_side_name(doors[i]), suffix], doors[i]["cells"])
				continue
			var explored: Dictionary = _explore(grid, [entry], max_rise)
			visited_all.merge(explored["visited"])
			for j: int in doors.size():
				if j != i and not _door_reached(doors[j], explored["exits"]):
					_add(issues, SEVERITY_ERROR, "%s 문 → %s 문으로 갈 수 없음%s" % [_side_name(doors[i]), _side_name(doors[j]), suffix], doors[j]["cells"])
		for spawn: Vector2i in spawns.slice(0, 1):
			var land: int = grid.fall(spawn.x, spawn.y)
			if land >= 0:
				var explored_p: Dictionary = _explore(grid, [Vector2i(spawn.x, land)], max_rise)
				visited_all.merge(explored_p["visited"])
				for door: Dictionary in doors:
					if not _door_reached(door, explored_p["exits"]):
						_add(issues, SEVERITY_WARNING, "시작 위치(P)에서 %s 문으로 갈 수 없음%s" % [_side_name(door), suffix], door["cells"])
		var unreachable: Array[Vector2i] = []
		for marker: Vector2i in enemies + treasures:
			var land_m: int = grid.fall(marker.x, marker.y)
			if land_m < 0 or not visited_all.has(Vector2i(marker.x, land_m)):
				unreachable.append(marker)
		if not unreachable.is_empty():
			_add(issues, SEVERITY_WARNING, "플레이어가 닿을 수 없는 적/보상 %d개%s" % [unreachable.size(), suffix], unreachable)
		if random_as_solid:
			reachable_union = visited_all
	result["reachable"] = reachable_union
	return result


static func _add(issues: Array[Dictionary], severity: String, message: String, cells: Array[Vector2i] = []) -> void:
	for existing: Dictionary in issues:
		if existing["message"] == message:
			return
	issues.append({"severity": severity, "message": message, "cells": cells})


static func _side_name(door: Dictionary) -> String:
	return RoomTemplate.SIDE_NAMES.get(door["side"], "?")


## 문으로 들어왔을 때 플레이어가 서게 되는 발 위치.
## 런타임 빌더도 같은 규칙으로 진입 위치를 정한다 (rows는 '?'가 해석된 격자여도 됨).
static func find_entry_cell(rows: PackedStringArray, door: Dictionary) -> Vector2i:
	return _door_entry(Grid.new(rows, true), door)


static func _door_entry(grid: Grid, door: Dictionary) -> Vector2i:
	var cells: Array[Vector2i] = door["cells"]
	var side: StringName = door["side"]
	if side == RoomTemplate.SIDE_BOTTOM:
		# 아래에서 올라오는 경우: 구멍 옆, 가장 가까운 설 수 있는 칸에 내려놓는다
		var center: Vector2i = cells[cells.size() >> 1]
		var best: Vector2i = INVALID_CELL
		var best_dist: int = BOTTOM_ENTRY_RANGE * BOTTOM_ENTRY_RANGE + 1
		for y: int in range(maxi(1, grid.h - 1 - BOTTOM_ENTRY_RANGE), grid.h - 1):
			for x: int in range(maxi(1, center.x - BOTTOM_ENTRY_RANGE), mini(grid.w - 1, center.x + BOTTOM_ENTRY_RANGE + 1)):
				var dist: int = (x - center.x) * (x - center.x) + (grid.h - 1 - y) * (grid.h - 1 - y)
				if dist < best_dist and grid.standable(x, y):
					best_dist = dist
					best = Vector2i(x, y)
		return best
	var ordered: Array[Vector2i] = cells.duplicate()
	ordered.reverse()  # 아래쪽 문 칸부터 시도
	for cell: Vector2i in ordered:
		var probe: Vector2i = cell
		match side:
			RoomTemplate.SIDE_LEFT:
				probe = Vector2i(1, cell.y)
			RoomTemplate.SIDE_RIGHT:
				probe = Vector2i(grid.w - 2, cell.y)
			RoomTemplate.SIDE_TOP:
				probe = Vector2i(cell.x, 2)
		if grid.clear(probe.x, probe.y):
			var land: int = grid.fall(probe.x, probe.y)
			if land >= 0:
				return Vector2i(probe.x, land)
	return INVALID_CELL


static func _door_reached(door: Dictionary, exits: Dictionary) -> bool:
	for cell: Vector2i in door["cells"]:
		if exits.has(cell):
			return true
	return false


## 발 위치 그래프 BFS. visited: 설 수 있는 도달 칸, exits: 닿은 문 칸.
## 이웃 계산은 Grid에 메모되므로 같은 패스의 여러 문에서 탐색해도 한 번만 계산된다.
static func _explore(grid: Grid, starts: Array[Vector2i], _max_rise: int = 0) -> Dictionary:
	var visited: Dictionary = {}
	var exits: Dictionary = {}
	var queue: PackedInt32Array = PackedInt32Array()
	for start: Vector2i in starts:
		var start_id: int = start.y * grid.w + start.x
		if grid.standable(start.x, start.y) and not visited.has(start):
			visited[start] = true
			queue.append(start_id)
	var head: int = 0
	while head < queue.size():
		var id: int = queue[head]
		head += 1
		for exit_cell: Vector2i in grid.exits_of(id):
			exits[exit_cell] = true
		for next_id: int in grid.neighbors_of(id):
			var cell: Vector2i = Vector2i(next_id % grid.w, next_id / grid.w)
			if not visited.has(cell):
				visited[cell] = true
				queue.append(next_id)
	return {"visited": visited, "exits": exits}


## 충돌 판정용 격자 스냅샷 + 이동 그래프(지연 계산·메모).
class Grid:
	var w: int = 0
	var h: int = 0
	var max_rise: int = 0
	var rows: PackedStringArray
	var solid: PackedByteArray = PackedByteArray()
	var floor_top: PackedByteArray = PackedByteArray()
	var clear_map: PackedByteArray = PackedByteArray()
	var stand_map: PackedByteArray = PackedByteArray()
	var _neighbors: Dictionary = {}
	var _exits: Dictionary = {}

	func _init(p_rows: PackedStringArray, random_as_solid: bool) -> void:
		rows = p_rows
		h = rows.size()
		w = rows[0].length()
		max_rise = RoomValidator.max_rise_tiles()
		solid.resize(w * h)
		floor_top.resize(w * h)
		clear_map.resize(w * h)
		stand_map.resize(w * h)
		for y: int in h:
			for x: int in w:
				var c: String = rows[y][x]
				var is_wall: bool = c == RoomTiles.SOLID or (c == RoomTiles.RANDOM_SOLID and random_as_solid)
				solid[y * w + x] = 1 if is_wall else 0
				floor_top[y * w + x] = 1 if is_wall or c == RoomTiles.PLATFORM else 0
		for y: int in h:
			for x: int in w:
				var i: int = y * w + x
				var body_clear: bool = solid[i] == 0 and (y == 0 or solid[i - w] == 0) and y > 0
				clear_map[i] = 1 if body_clear else 0
				stand_map[i] = 1 if body_clear and y + 1 < h and floor_top[i + w] == 1 else 0

	func char_at(x: int, y: int) -> String:
		return rows[y][x]

	func is_solid(x: int, y: int) -> bool:
		if x < 0 or x >= w or y < 0:
			return true
		if y >= h:
			return false
		return solid[y * w + x] == 1

	func can_stand_on(x: int, y: int) -> bool:
		if x < 0 or x >= w or y < 0 or y >= h:
			return false
		return floor_top[y * w + x] == 1

	## 발이 y칸에 있을 때 몸(2칸)이 들어갈 수 있는가.
	func clear(x: int, y: int) -> bool:
		if x < 0 or x >= w or y <= 0:
			return false
		if y >= h:
			return true
		return clear_map[y * w + x] == 1

	func standable(x: int, y: int) -> bool:
		if x < 0 or x >= w or y < 0 or y >= h:
			return false
		return stand_map[y * w + x] == 1

	## 발 위치에서 아래로 떨어져 착지하는 행. 아래로 빠져나가면 -1, 막혀 있으면 -2.
	func fall(x: int, y: int) -> int:
		var r: int = y
		while r < h:
			if is_solid(x, r):
				return -2
			if can_stand_on(x, r + 1):
				return r
			r += 1
		return -1

	func neighbors_of(id: int) -> PackedInt32Array:
		if not _neighbors.has(id):
			_compute(id)
		return _neighbors[id]

	func exits_of(id: int) -> Array[Vector2i]:
		if not _exits.has(id):
			_compute(id)
		return _exits[id]

	func _compute(id: int) -> void:
		var px: int = id % w
		var py: int = id / w
		var result: PackedInt32Array = PackedInt32Array()
		var exits: Array[Vector2i] = []
		# 걷기 / 낭떠러지에서 떨어지기
		for dir: int in [-1, 1]:
			var nx: int = px + dir
			if nx >= 0 and nx < w and clear_map[py * w + nx] == 1:
				var land: int = fall(nx, py)
				if land == -1:
					exits.append(Vector2i(nx, h - 1))
				elif land >= 0:
					result.append(land * w + nx)
		# 점프 (위로는 max_rise, 아래로는 max_rise+2칸까지; 더 깊은 낙하는 걷기로 처리)
		for ty: int in range(maxi(1, py - max_rise), mini(h, py + max_rise + 3)):
			for tx: int in range(maxi(0, px - RoomValidator.JUMP_DX_FLAT), mini(w, px + RoomValidator.JUMP_DX_FLAT + 1)):
				var tid: int = ty * w + tx
				if tid == id or stand_map[tid] == 0:
					continue
				if ty < py and absi(tx - px) > RoomValidator.JUMP_DX_UP:
					continue
				if _arc_clear(px, py, tx, ty):
					result.append(tid)
		_mark_exits(px, py, exits)
		_neighbors[id] = result
		_exits[id] = exits

	func _mark_exits(px: int, py: int, exits: Array[Vector2i]) -> void:
		for r: int in [py, py - 1]:
			if r <= 0 or r >= h - 1:
				continue
			if px <= 1 and rows[r][0] == RoomTiles.DOOR:
				exits.append(Vector2i(0, r))
			if px >= w - 2 and rows[r][w - 1] == RoomTiles.DOOR:
				exits.append(Vector2i(w - 1, r))
		if py > max_rise + 1:
			return
		for tx: int in range(maxi(1, px - 2), mini(w - 1, px + 3)):
			if rows[0][tx] != RoomTiles.DOOR:
				continue
			var open: bool = true
			for r: int in range(1, py + 1):
				if solid[r * w + tx] == 1:
					open = false
					break
			if open:
				exits.append(Vector2i(tx, 0))

	## 점프 궤적 근사: 출발 열에서 정점 높이까지 상승 → 수평 이동 → 목표 열로 하강. 몸은 2칸.
	func _arc_clear(ax: int, ay: int, bx: int, by: int) -> bool:
		var peak: int = mini(ay, by)
		for r: int in range(peak, ay + 1):
			if clear_map[r * w + ax] == 0:
				return false
		var step: int = 1 if bx > ax else -1
		var x: int = ax
		while x != bx:
			x += step
			if clear_map[peak * w + x] == 0:
				return false
		for r: int in range(peak, by + 1):
			if clear_map[r * w + bx] == 0:
				return false
		return true