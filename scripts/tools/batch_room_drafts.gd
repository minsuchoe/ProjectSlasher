extends SceneTree
## AI 초안 일괄 생성 (헤드리스 CLI). 결과는 모두 status=DRAFT로 저장되어, 사람이 에디터에서 승인해야 게임에 나온다.
##
## 1) 부족한 조합 자동 채우기 (권장):
##   "$GODOT" --headless --path . --script res://scripts/tools/batch_room_drafts.gd -- mode=gaps
##   층 생성기를 여러 시드로 돌려 "기존 방(초안 포함)으로 못 채우는 조합"을 찾고, 조합마다 초안을 만든다.
##   인자: floors(분석할 층 수, 기본 400), per_common(자주 나오는 조합당 초안 수, 기본 2),
##         per_rare(드문 조합당, 기본 1), common_share(층의 이 비율 이상 등장하면 '자주', 기본 0.15),
##         seed, dry_run=1(저장하지 않고 목록만)
##
## 2) 조건 지정 생성:
##   "$GODOT" --headless --path . --script res://scripts/tools/batch_room_drafts.gd -- count=5 type=combat doors=left,right seed=100
##   인자: count, type(combat|treasure|shop|rest|event|boss|start), doors(left,right,top,bottom), density(0~1), enemies, seed, width, height

const TYPE_KEYS: PackedStringArray = ["combat", "treasure", "shop", "rest", "event", "boss", "start"]
const SIDE_LETTERS: Dictionary = {&"left": "L", &"right": "R", &"top": "T", &"bottom": "B"}
## 방 종류별 기본 크기 (칸). 전투는 넓게, 보스는 더 넓게, 나머지는 작게.
const TYPE_SIZES: Dictionary = {
	RoomTemplate.RoomType.COMBAT: Vector2i(36, 20),
	RoomTemplate.RoomType.BOSS: Vector2i(44, 22),
	RoomTemplate.RoomType.TREASURE: Vector2i(28, 16),
	RoomTemplate.RoomType.SHOP: Vector2i(28, 16),
	RoomTemplate.RoomType.REST: Vector2i(28, 16),
	RoomTemplate.RoomType.EVENT: Vector2i(28, 16),
	RoomTemplate.RoomType.START: Vector2i(28, 16),
}

var _args: Dictionary = {}


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = arg.split("=", true, 1)
		if parts.size() == 2:
			_args[parts[0]] = parts[1]
	if _arg("mode", "") == "gaps":
		_fill_gaps()
	else:
		_generate_fixed()
	quit(0)


func _arg(key: String, default_value: String) -> String:
	return String(_args.get(key, default_value))


func _fill_gaps() -> void:
	var floors: int = int(_arg("floors", "400"))
	var per_common: int = int(_arg("per_common", "2"))
	var per_rare: int = int(_arg("per_rare", "1"))
	var common_share: float = float(_arg("common_share", "0.15"))
	var base_seed: int = int(_arg("seed", "20261218"))
	var dry_run: bool = _arg("dry_run", "0") == "1"
	# 초안까지 포함해 분석: 이미 초안이 있는 조합은 다시 만들지 않는다 (재실행해도 중복 없음)
	var existing: Array[RoomTemplate] = RoomLibrary.load_all(false)
	var gaps: Array[Dictionary] = FloorGenerator.analyze_gaps(existing, floors)
	print("기존 방 %d개 기준, 층 %d개 분석 → 부족한 조합 %d종" % [existing.size(), floors, gaps.size()])
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = base_seed
	var saved: int = 0
	var failed: int = 0
	for gap: Dictionary in gaps:
		var share: float = float(gap["floors"]) / floors
		var count: int = per_common if share >= common_share else per_rare
		var room_type: int = gap["type"]
		var sides: Array[StringName] = []
		sides.assign(gap["sides"])
		print("  %-28s 등장 %5.1f%% 층 → 초안 %d개" % [gap["key"], share * 100.0, count])
		if dry_run:
			continue
		for i: int in count:
			var result: String = _make_draft(room_type, sides, rng, i)
			if result.is_empty():
				failed += 1
			else:
				saved += 1
				print("      saved  %s" % result)
	print("DRAFTS: %d saved, %d failed%s" % [saved, failed, " (dry run)" if dry_run else ""])


## 성공 시 저장 경로, 실패 시 빈 문자열.
func _make_draft(room_type: int, sides: Array[StringName], rng: RandomNumberGenerator, variant: int) -> String:
	var size: Vector2i = TYPE_SIZES.get(room_type, Vector2i(36, 20))
	if variant % 2 == 1 and room_type == RoomTemplate.RoomType.COMBAT:
		size = Vector2i(44, 22)  # 두 번째 변형은 넓은 전투방
	var letters: String = ""
	for side: StringName in [&"left", &"right", &"top", &"bottom"]:
		if sides.has(side):
			letters += SIDE_LETTERS[side]
	var enemies: int = 0
	if room_type == RoomTemplate.RoomType.COMBAT:
		enemies = rng.randi_range(2, 4)
	elif room_type == RoomTemplate.RoomType.BOSS:
		enemies = 5
	for attempt: int in 5:
		var template: RoomTemplate = RoomDraftGenerator.generate({
			"width": size.x,
			"height": size.y,
			"doors": sides,
			"platform_density": rng.randf_range(0.35, 0.75),
			"enemy_count": enemies,
			"room_type": room_type,
			"seed": rng.randi_range(1, 999999),
			"id_prefix": "draft_%s_%s" % [TYPE_KEYS[room_type], letters],
		})
		if RoomValidator.has_errors(RoomValidator.validate(template)):
			continue
		var path: String = RoomLibrary.path_for_id(template.id)
		if FileAccess.file_exists(path):
			continue
		if RoomLibrary.save_template(template, path) == OK:
			return path
	return ""


func _generate_fixed() -> void:
	var count: int = int(_arg("count", "3"))
	var type_index: int = maxi(0, TYPE_KEYS.find(_arg("type", "combat")))
	var doors: Array[StringName] = []
	for side: String in _arg("doors", "left,right").split(",", false):
		doors.append(StringName(side.strip_edges()))
	var base_seed: int = int(_arg("seed", str(randi_range(1, 999999))))
	var saved: int = 0
	for i: int in count:
		var template: RoomTemplate = RoomDraftGenerator.generate({
			"width": int(_arg("width", "36")),
			"height": int(_arg("height", "20")),
			"doors": doors,
			"platform_density": float(_arg("density", "0.55")),
			"enemy_count": int(_arg("enemies", "3")),
			"room_type": type_index,
			"seed": base_seed + i * 101,
			"id_prefix": "draft_" + TYPE_KEYS[type_index],
		})
		var result: Dictionary = RoomValidator.validate(template)
		var path: String = RoomLibrary.path_for_id(template.id)
		if RoomValidator.has_errors(result):
			print("  skip  %s (검증 실패)" % template.id)
			continue
		if FileAccess.file_exists(path):
			print("  skip  %s (이미 있음)" % template.id)
			continue
		var err: Error = RoomLibrary.save_template(template, path)
		print("  %s  %s  경고 %d개" % ["saved" if err == OK else "FAIL ", path, result["issues"].size()])
		if err == OK:
			saved += 1
	print("DRAFTS: %d/%d saved" % [saved, count])
