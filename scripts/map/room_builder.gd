class_name RoomBuilder
extends Node2D
## 런타임 방 빌더: RoomTemplate을 충돌 지형·일방향 발판·문·적으로 실체화한다.
## 랜덤 블록(?)과 선택 적(e)은 build()에 넘긴 시드로 해석되어, 같은 방도 판마다 조금씩 달라진다.
## 전투방은 적이 남아 있는 동안 문이 잠기고, 전멸하면 열린다.

signal room_cleared()
signal door_entered(door_index: int, side: StringName)

const TILE: int = RoomTemplate.TILE_SIZE
const PLATFORM_THICKNESS: float = 10.0
const RANDOM_SOLID_CHANCE: float = 0.5
const OPTIONAL_ENEMY_CHANCE: float = 0.5
const DEFAULT_ENEMY_SCENES: PackedStringArray = [
	"res://scenes/dummy_slime.tscn",
	"res://scenes/enemies/ruin_knight.tscn",
]

const BACKGROUND_COLOR: Color = Color(0.09, 0.1, 0.14, 1.0)
const SOLID_COLOR: Color = Color(0.22, 0.25, 0.32, 1.0)
const SOLID_TRIM_COLOR: Color = Color(0.38, 0.44, 0.56, 1.0)
const PLATFORM_COLOR: Color = Color(0.32, 0.38, 0.5, 1.0)
const PLATFORM_HIGHLIGHT_COLOR: Color = Color(0.52, 0.65, 0.85, 1.0)
const GATE_COLOR: Color = Color(0.85, 0.3, 0.25, 0.9)
const OPEN_DOOR_COLOR: Color = Color(0.95, 0.7, 0.25, 0.25)
const TREASURE_COLOR: Color = Color(1.0, 0.85, 0.3, 1.0)

@export var enemy_scenes: Array[PackedScene] = []
@export var lock_doors_in_combat: bool = true
## 보상 위치(T)를 상자 모양으로 그릴지. 층 플레이처럼 실제 상자 오브젝트를 따로 놓으면 끈다.
@export var draw_treasure_markers: bool = true

var template: RoomTemplate = null
## '?'·'e'까지 해석된 최종 격자.
var rows: PackedStringArray = PackedStringArray()
var doors: Array[Dictionary] = []
var doors_locked: bool = false
var player_spawn_cell: Vector2i = Vector2i(-1, -1)
var treasure_cells: Array[Vector2i] = []

var _solid_rects: Array[Rect2] = []
var _alive_enemies: int = 0
var _build_id: int = 0
var _spawn_enemies: bool = true
var _gates: StaticBody2D = null
var _enemies_root: Node2D = null


## open_sides가 비어 있으면 모든 문을 연다(플레이테스트). 층 안에서는 연결된 방향만 넘기고,
## 나머지 방향의 문은 벽으로 막는다. spawn_enemies=false는 이미 클리어한 방을 다시 들어올 때.
func build(p_template: RoomTemplate, seed_value: int, open_sides: Array[StringName] = [], spawn_enemies: bool = true) -> void:
	clear()
	_build_id += 1
	template = p_template
	_spawn_enemies = spawn_enemies
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	rows = _resolve_random(template.get_rows(), rng)
	if rows.is_empty():
		push_error("RoomBuilder: 빈 격자 (%s)" % template.id)
		return
	if not open_sides.is_empty():
		_seal_doors(open_sides)
	doors = RoomTemplate.find_doors(rows)
	_build_terrain()
	_build_platforms()
	_enemies_root = Node2D.new()
	_enemies_root.name = "Enemies"
	add_child(_enemies_root)
	_spawn_markers(rng)
	_build_doors()
	_set_doors_locked(lock_doors_in_combat and _alive_enemies > 0)
	queue_redraw()


func clear() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	rows = PackedStringArray()
	doors.clear()
	treasure_cells.clear()
	_solid_rects.clear()
	_alive_enemies = 0
	_gates = null
	_enemies_root = null
	player_spawn_cell = Vector2i(-1, -1)
	doors_locked = false


func get_size_px() -> Vector2:
	if rows.is_empty():
		return Vector2.ZERO
	return Vector2(rows[0].length() * TILE, rows.size() * TILE)


func get_alive_enemy_count() -> int:
	return _alive_enemies


## 발이 cell에 오도록 캐릭터 중심 위치를 계산한다.
func cell_to_spawn_position(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * TILE + TILE * 0.5, cell.y * TILE + 8.0)


func get_player_spawn() -> Vector2:
	if player_spawn_cell.x >= 0:
		return cell_to_spawn_position(player_spawn_cell)
	if not doors.is_empty():
		return get_door_entry(0)
	return get_size_px() * 0.5


## 해당 문으로 들어왔을 때의 플레이어 위치. 검증기와 같은 규칙(RoomValidator.find_entry_cell)을 쓴다.
## 아래쪽 문으로 들어오면 구멍 옆의 가장 가까운 발판 위에 선다.
func get_door_entry(door_index: int) -> Vector2:
	var cell: Vector2i = RoomValidator.find_entry_cell(rows, doors[door_index])
	if cell == RoomValidator.INVALID_CELL:
		return get_size_px() * 0.5
	return cell_to_spawn_position(cell)


## 해당 방향의 (첫 번째) 문으로 들어왔을 때의 위치. 그 방향에 문이 없으면 기본 시작 위치.
func get_entry_for_side(side: StringName) -> Vector2:
	for i: int in doors.size():
		if doors[i]["side"] == side:
			return get_door_entry(i)
	return get_player_spawn()


## 셀의 바닥 면 중앙 (오브젝트를 바닥에 세울 때).
func cell_to_floor_position(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * TILE + TILE * 0.5, (cell.y + 1) * TILE)


## 바로 아래가 지형/발판인 빈 칸 중 target에 가장 가까운 칸 (가장자리 2칸·exclude 주변 제외).
## 없으면 (-1, -1).
func find_standing_cell(target: Vector2i, exclude: Array[Vector2i] = [], min_exclude_distance: int = 3) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_distance: float = INF
	for y: int in range(1, rows.size() - 1):
		for x: int in range(2, rows[y].length() - 2):
			var c: String = rows[y][x]
			var below: String = rows[y + 1][x]
			if c == RoomTiles.SOLID or c == RoomTiles.PLATFORM or c == RoomTiles.DOOR:
				continue
			if below != RoomTiles.SOLID and below != RoomTiles.PLATFORM:
				continue
			var blocked: bool = false
			for other: Vector2i in exclude:
				if absi(other.x - x) < min_exclude_distance and absi(other.y - y) <= 1:
					blocked = true
					break
			if blocked:
				continue
			var distance: float = Vector2(Vector2i(x, y) - target).length()
			if distance < best_distance:
				best_distance = distance
				best = Vector2i(x, y)
	return best


func unlock_doors() -> void:
	_set_doors_locked(false)


func _resolve_random(source: PackedStringArray, rng: RandomNumberGenerator) -> PackedStringArray:
	var resolved: PackedStringArray = PackedStringArray()
	for row: String in source:
		var out: String = ""
		for i: int in row.length():
			var c: String = row[i]
			if c == RoomTiles.RANDOM_SOLID:
				c = RoomTiles.SOLID if rng.randf() < RANDOM_SOLID_CHANCE else RoomTiles.EMPTY
			elif c == RoomTiles.ENEMY_OPTIONAL:
				c = RoomTiles.ENEMY if rng.randf() < OPTIONAL_ENEMY_CHANCE else RoomTiles.EMPTY
			out += c
		resolved.append(out)
	return resolved


## 연결되지 않은 방향의 문 칸을 벽으로 바꾼다.
func _seal_doors(open_sides: Array[StringName]) -> void:
	for door: Dictionary in RoomTemplate.find_doors(rows):
		if open_sides.has(door["side"]):
			continue
		for cell: Vector2i in door["cells"]:
			var row: String = rows[cell.y]
			rows[cell.y] = row.substr(0, cell.x) + RoomTiles.SOLID + row.substr(cell.x + 1)


## 벽 칸을 큰 직사각형으로 탐욕적 병합해 충돌 모양 수를 줄인다.
func _build_terrain() -> void:
	var w: int = rows[0].length()
	var h: int = rows.size()
	var used: PackedByteArray = PackedByteArray()
	used.resize(w * h)
	var body: StaticBody2D = StaticBody2D.new()
	body.name = "Terrain"
	add_child(body)
	for y: int in h:
		for x: int in w:
			if used[y * w + x] == 1 or rows[y][x] != RoomTiles.SOLID:
				continue
			var x2: int = x
			while x2 + 1 < w and rows[y][x2 + 1] == RoomTiles.SOLID and used[y * w + x2 + 1] == 0:
				x2 += 1
			var y2: int = y
			while y2 + 1 < h:
				var full: bool = true
				for cx: int in range(x, x2 + 1):
					if rows[y2 + 1][cx] != RoomTiles.SOLID or used[(y2 + 1) * w + cx] == 1:
						full = false
						break
				if not full:
					break
				y2 += 1
			for cy: int in range(y, y2 + 1):
				for cx: int in range(x, x2 + 1):
					used[cy * w + cx] = 1
			var rect: Rect2 = Rect2(x * TILE, y * TILE, (x2 - x + 1) * TILE, (y2 - y + 1) * TILE)
			_solid_rects.append(rect)
			_add_rect_shape(body, rect, false)


func _build_platforms() -> void:
	var body: StaticBody2D = StaticBody2D.new()
	body.name = "Platforms"
	add_child(body)
	for y: int in rows.size():
		var row: String = rows[y]
		var x: int = 0
		while x < row.length():
			if row[x] != RoomTiles.PLATFORM:
				x += 1
				continue
			var start: int = x
			while x < row.length() and row[x] == RoomTiles.PLATFORM:
				x += 1
			_add_rect_shape(body, Rect2(start * TILE, y * TILE, (x - start) * TILE, PLATFORM_THICKNESS), true)


func _build_doors() -> void:
	_gates = StaticBody2D.new()
	_gates.name = "Gates"
	add_child(_gates)
	for i: int in doors.size():
		var rect: Rect2 = _door_rect(doors[i])
		_add_rect_shape(_gates, rect, false)
		var trigger: Area2D = Area2D.new()
		trigger.name = "DoorTrigger%d" % i
		trigger.monitorable = false
		add_child(trigger)
		_add_rect_shape(trigger, rect, false)
		trigger.body_entered.connect(_on_door_body_entered.bind(i))


func _spawn_markers(rng: RandomNumberGenerator) -> void:
	var pool: Array[PackedScene] = enemy_scenes.duplicate()
	if pool.is_empty():
		for path: String in DEFAULT_ENEMY_SCENES:
			var scene: PackedScene = load(path) as PackedScene
			if scene != null:
				pool.append(scene)
	for y: int in rows.size():
		for x: int in rows[y].length():
			var c: String = rows[y][x]
			if c == RoomTiles.PLAYER_SPAWN and player_spawn_cell.x < 0:
				player_spawn_cell = Vector2i(x, y)
			elif c == RoomTiles.TREASURE:
				treasure_cells.append(Vector2i(x, y))
			elif c == RoomTiles.ENEMY and _spawn_enemies and not pool.is_empty():
				var enemy: Node2D = pool[rng.randi_range(0, pool.size() - 1)].instantiate() as Node2D
				enemy.position = Vector2(x * TILE + TILE * 0.5, y * TILE)
				_enemies_root.add_child(enemy)
				_alive_enemies += 1
				var on_died: Callable = _on_enemy_died.bind(_build_id)
				if enemy.has_signal(&"died"):
					enemy.connect(&"died", on_died, CONNECT_ONE_SHOT)
				else:
					enemy.tree_exiting.connect(on_died, CONNECT_ONE_SHOT)


func _set_doors_locked(locked: bool) -> void:
	doors_locked = locked
	if _gates != null:
		for shape: Node in _gates.get_children():
			(shape as CollisionShape2D).set_deferred(&"disabled", not locked)
	queue_redraw()


func _door_rect(door: Dictionary) -> Rect2:
	var cells: Array[Vector2i] = door["cells"]
	var rect: Rect2 = Rect2(Vector2(cells[0] * TILE), Vector2(TILE, TILE))
	for cell: Vector2i in cells:
		rect = rect.merge(Rect2(Vector2(cell * TILE), Vector2(TILE, TILE)))
	return rect


func _add_rect_shape(parent: CollisionObject2D, rect: Rect2, one_way: bool) -> void:
	var shape: CollisionShape2D = CollisionShape2D.new()
	var rect_shape: RectangleShape2D = RectangleShape2D.new()
	rect_shape.size = rect.size
	shape.shape = rect_shape
	shape.position = rect.get_center()
	shape.one_way_collision = one_way
	parent.add_child(shape)


func _on_enemy_died(build_id: int) -> void:
	if build_id != _build_id:
		return  # 재빌드 전에 스폰된 적
	_alive_enemies = maxi(0, _alive_enemies - 1)
	if _alive_enemies == 0:
		_set_doors_locked(false)
		room_cleared.emit()


func _on_door_body_entered(body: Node2D, door_index: int) -> void:
	if doors_locked or not body.is_in_group(&"player"):
		return
	door_entered.emit(door_index, doors[door_index]["side"])


func _draw() -> void:
	if rows.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, get_size_px()), BACKGROUND_COLOR)
	for rect: Rect2 in _solid_rects:
		draw_rect(rect, SOLID_COLOR)
	for y: int in rows.size():
		for x: int in rows[y].length():
			var c: String = rows[y][x]
			var origin: Vector2 = Vector2(x * TILE, y * TILE)
			if c == RoomTiles.SOLID and y > 0 and rows[y - 1][x] != RoomTiles.SOLID:
				draw_rect(Rect2(origin, Vector2(TILE, 5.0)), SOLID_TRIM_COLOR)
			elif c == RoomTiles.PLATFORM:
				draw_rect(Rect2(origin, Vector2(TILE, PLATFORM_THICKNESS)), PLATFORM_COLOR)
				draw_rect(Rect2(origin, Vector2(TILE, 3.0)), PLATFORM_HIGHLIGHT_COLOR)
	for cell: Vector2i in treasure_cells:
		if not draw_treasure_markers:
			break
		var base: Vector2 = Vector2(cell.x * TILE + 4.0, cell.y * TILE + 10.0)
		draw_rect(Rect2(base, Vector2(TILE - 8.0, TILE - 10.0)), TREASURE_COLOR)
		draw_rect(Rect2(base + Vector2(0.0, 6.0), Vector2(TILE - 8.0, 3.0)), Color(0.5, 0.35, 0.1))
	for door: Dictionary in doors:
		var rect: Rect2 = _door_rect(door)
		if doors_locked:
			draw_rect(rect, GATE_COLOR.darkened(0.5))
			var vertical: bool = door["side"] == RoomTemplate.SIDE_LEFT or door["side"] == RoomTemplate.SIDE_RIGHT
			var bars: int = 4
			for i: int in bars:
				var t: float = (i + 0.5) / bars
				if vertical:
					var by: float = rect.position.y + rect.size.y * t
					draw_line(Vector2(rect.position.x, by), Vector2(rect.end.x, by), GATE_COLOR, 4.0)
				else:
					var bx: float = rect.position.x + rect.size.x * t
					draw_line(Vector2(bx, rect.position.y), Vector2(bx, rect.end.y), GATE_COLOR, 4.0)
		else:
			draw_rect(rect, OPEN_DOOR_COLOR)
