class_name FloorGenerator
extends RefCounted
## 층 조립기. 시드 하나로 방 그래프(주경로 + 분기)를 만들고, 각 방에 조건(종류 + 연결 방향)에
## 맞는 승인된 방 조각을 가중치로 뽑아 배치한다.
## 맞는 방이 없으면 그 조합으로 AI 초안을 즉석 생성해 채우고 content_gaps에 기록한다
## → 디자이너가 "어떤 방이 부족한지"를 바로 알 수 있다.

const DEFAULT_PARAMS: Dictionary = {
	"total_min": 8,
	"total_max": 12,
	"main_min": 6,
	"main_max": 8,
	"branches_min": 2,
	"branches_max": 3,
	## 주경로 이동 가중치: 진행 방향 / 아래로 / 반대 방향. 위로는 가지 않는다(지하로 내려가는 구조).
	"main_forward_weight": 0.65,
	"main_down_weight": 0.35,
	"main_back_weight": 0.08,
	## 분기 이동 가중치: 좌우 / 아래 / 위.
	"branch_side_weight": 0.4,
	"branch_down_weight": 0.15,
	"branch_up_weight": 0.08,
	"allow_fallback": true,
	"floor_index": 1,
}
const MAX_ATTEMPTS: int = 60
## 조건보다 문이 많은 방(남는 문은 벽으로 막힘)의 가중치 배율.
const EXTRA_DOOR_WEIGHT: float = 0.35
## 이번 층에서 이미 쓴 방의 가중치 배율 (반복 방지).
const REPEAT_WEIGHT: float = 0.25
## 분기 끝 방 종류 (분기 순서대로).
const BRANCH_END_TYPES: Array[int] = [
	RoomTemplate.RoomType.TREASURE,
	RoomTemplate.RoomType.SHOP,
	RoomTemplate.RoomType.EVENT,
]


static func generate(seed_value: int, templates: Array[RoomTemplate], params: Dictionary = {}) -> FloorLayout:
	var p: Dictionary = DEFAULT_PARAMS.duplicate()
	p.merge(params, true)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var layout: FloorLayout = null
	for attempt: int in MAX_ATTEMPTS:
		layout = _try_layout(rng, p)
		if layout != null:
			break
	if layout == null:
		push_error("FloorGenerator: 방 그래프 생성 실패 (seed %d)" % seed_value)
		return FloorLayout.new()
	layout.floor_seed = seed_value
	layout.floor_index = int(p["floor_index"])
	_assign_templates(layout, templates, rng, p)
	return layout


## 여러 시드로 층을 만들어 보고, 주어진 방들로 채울 수 없는 조합(종류 + 문 방향)을 빈도순으로 돌려준다.
## 반환: [{type: int, sides: Array[StringName], key: String, floors: int, slots: int}] (floors = 등장한 층 수)
static func analyze_gaps(templates: Array[RoomTemplate], seed_count: int, base_seed: int = 1) -> Array[Dictionary]:
	var gaps: Dictionary = {}
	for i: int in seed_count:
		var layout: FloorLayout = generate(base_seed + i * 977, templates, {"allow_fallback": false})
		var seen_this_floor: Dictionary = {}
		for pos: Vector2i in layout.order:
			var room: FloorLayout.Room = layout.get_room(pos)
			if room.template != null:
				continue
			var key: String = combo_key(room.room_type, room.sides)
			if not gaps.has(key):
				gaps[key] = {"type": room.room_type, "sides": room.sides.duplicate(), "key": key, "floors": 0, "slots": 0}
			gaps[key]["slots"] += 1
			if not seen_this_floor.has(key):
				seen_this_floor[key] = true
				gaps[key]["floors"] += 1
	var result: Array[Dictionary] = []
	result.assign(gaps.values())
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["slots"] > b["slots"] if a["slots"] != b["slots"] else a["key"] < b["key"])
	return result


## 사람이 읽을 수 있는 조합 이름. 예: "전투 [왼쪽,아래쪽]"
static func combo_key(room_type: int, sides: Array[StringName]) -> String:
	return "%s [%s]" % [RoomTemplate.TYPE_NAMES[room_type], ",".join(_side_strings(sides))]


# ---------------------------------------------------------------- 그래프

static func _try_layout(rng: RandomNumberGenerator, p: Dictionary) -> FloorLayout:
	var layout: FloorLayout = FloorLayout.new()
	var total: int = rng.randi_range(int(p["total_min"]), int(p["total_max"]))
	var branch_count: int = rng.randi_range(int(p["branches_min"]), int(p["branches_max"]))
	var main_len: int = clampi(rng.randi_range(int(p["main_min"]), int(p["main_max"])), 3, total - branch_count)

	# 주경로: 시작 → … → 휴식 → 보스. 한쪽 수평 방향으로 진행하며 가끔 아래로 내려간다.
	var forward: StringName = &"right" if rng.randf() < 0.5 else &"left"
	var backward: StringName = FloorLayout.OPPOSITE[forward]
	var pos: Vector2i = Vector2i.ZERO
	layout.add_room(pos, RoomTemplate.RoomType.START, true)
	layout.main_path.append(pos)
	var last_side: StringName = &""
	while layout.main_path.size() < main_len:
		var choices: Dictionary = {
			forward: float(p["main_forward_weight"]),
			&"bottom": float(p["main_down_weight"]) * (0.4 if last_side == &"bottom" else 1.0),
			backward: float(p["main_back_weight"]) if last_side == &"bottom" else 0.0,
		}
		var side: StringName = _pick_free_side(layout, pos, choices, rng)
		if side == &"":
			return null
		var next: Vector2i = layout.neighbor_pos(pos, side)
		var index: int = layout.main_path.size()
		var room_type: int = RoomTemplate.RoomType.COMBAT
		if index == main_len - 1:
			room_type = RoomTemplate.RoomType.BOSS
		elif index == main_len - 2:
			room_type = RoomTemplate.RoomType.REST
		layout.add_room(next, room_type, true)
		layout.connect_rooms(pos, next)
		layout.main_path.append(next)
		pos = next
		last_side = side
	layout.start_pos = layout.main_path[0]
	layout.boss_pos = layout.main_path[main_len - 1]

	# 분기: 주경로 중간 방(시작·휴식·보스 제외)에서 뻗어 나가 보물/상점/이벤트로 끝난다.
	var branch_rooms: int = total - main_len
	var lengths: Array[int] = []
	for i: int in branch_count:
		lengths.append(1)
	for i: int in maxi(0, branch_rooms - branch_count):
		var target: int = rng.randi_range(0, branch_count - 1)
		if lengths[target] < 3:
			lengths[target] += 1
	var hosts: Array[Vector2i] = layout.main_path.slice(1, main_len - 2)
	for b: int in branch_count:
		if not _grow_branch(layout, hosts, lengths[b], BRANCH_END_TYPES[b % BRANCH_END_TYPES.size()], rng, p):
			return null
	return layout


static func _grow_branch(layout: FloorLayout, hosts: Array[Vector2i], length: int, end_type: int,
		rng: RandomNumberGenerator, p: Dictionary) -> bool:
	var choices: Dictionary = {
		&"left": float(p["branch_side_weight"]),
		&"right": float(p["branch_side_weight"]),
		&"bottom": float(p["branch_down_weight"]),
		&"top": float(p["branch_up_weight"]),
	}
	var candidates: Array[Vector2i] = hosts.duplicate()
	_shuffle(candidates, rng)
	for host: Vector2i in candidates:
		if _pick_free_side(layout, host, choices, rng, true) == &"":
			continue
		var pos: Vector2i = host
		var created: Array[Vector2i] = []
		for i: int in length:
			var side: StringName = _pick_free_side(layout, pos, choices, rng)
			if side == &"":
				break
			var next: Vector2i = layout.neighbor_pos(pos, side)
			layout.add_room(next, RoomTemplate.RoomType.COMBAT, false)
			layout.connect_rooms(pos, next)
			created.append(next)
			pos = next
		if not created.is_empty():
			layout.get_room(created[created.size() - 1]).room_type = end_type
			return true
	return false


## 비어 있는 이웃 방향을 가중치로 고른다. peek=true면 선택 가능 여부만 확인(난수 소비 없음).
static func _pick_free_side(layout: FloorLayout, pos: Vector2i, weights: Dictionary,
		rng: RandomNumberGenerator, peek: bool = false) -> StringName:
	var total: float = 0.0
	var options: Array[StringName] = []
	for side: StringName in weights:
		var weight: float = weights[side]
		if weight > 0.0 and not layout.has_room(layout.neighbor_pos(pos, side)):
			options.append(side)
			total += weight
	if options.is_empty():
		return &""
	if peek:
		return options[0]
	var roll: float = rng.randf() * total
	for side: StringName in options:
		roll -= float(weights[side])
		if roll <= 0.0:
			return side
	return options[options.size() - 1]


static func _shuffle(items: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i: int in range(items.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = items[i]
		items[i] = items[j]
		items[j] = tmp


# ---------------------------------------------------------------- 방 조각 배치

static func _assign_templates(layout: FloorLayout, templates: Array[RoomTemplate],
		rng: RandomNumberGenerator, p: Dictionary) -> void:
	var used: Dictionary = {}
	for pos: Vector2i in layout.order:
		var room: FloorLayout.Room = layout.get_room(pos)
		room.build_seed = rng.randi()
		var candidates: Array[RoomTemplate] = RoomLibrary.filter(templates, room.room_type, room.sides)
		var picked: RoomTemplate = _pick_template(candidates, room.sides, used, rng)
		if picked == null and bool(p["allow_fallback"]):
			picked = RoomDraftGenerator.generate({
				"doors": room.sides,
				"room_type": room.room_type,
				"enemy_count": 5 if room.room_type == RoomTemplate.RoomType.BOSS else rng.randi_range(2, 4),
				"seed": rng.randi_range(1, 999999),
				"id_prefix": "auto",
			})
			room.is_fallback = true
			var gap: String = combo_key(room.room_type, room.sides)
			if not layout.content_gaps.has(gap):
				layout.content_gaps.append(gap)
		room.template = picked
		if picked != null:
			used[picked] = int(used.get(picked, 0)) + 1


static func _pick_template(candidates: Array[RoomTemplate], sides: Array[StringName],
		used: Dictionary, rng: RandomNumberGenerator) -> RoomTemplate:
	if candidates.is_empty():
		return null
	var weights: PackedFloat32Array = PackedFloat32Array()
	var total: float = 0.0
	for template: RoomTemplate in candidates:
		var weight: float = maxf(template.weight, 0.0)
		if template.get_door_sides().size() > sides.size():
			weight *= EXTRA_DOOR_WEIGHT
		weight *= pow(REPEAT_WEIGHT, int(used.get(template, 0)))
		weights.append(weight)
		total += weight
	var roll: float = rng.randf() * total
	for i: int in candidates.size():
		roll -= weights[i]
		if roll <= 0.0:
			return candidates[i]
	return candidates[candidates.size() - 1]


static func _side_strings(sides: Array[StringName]) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for side: StringName in FloorLayout.SIDE_DIRS:
		if sides.has(side):
			out.append(RoomTemplate.SIDE_NAMES[side])
	return out
