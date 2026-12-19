extends SceneTree
## 방 종류별 기능 테스트 (헤드리스): 보물방 3택1 · 휴식방 모닥불 · 보스 상자 + 계단.
## 실행: "$GODOT" --headless --path . --script res://tests/reward_room_test.gd

const FLOOR_SCENE: String = "res://scenes/floor_run.tscn"
const TEST_SEED: int = 4242

var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_roll_choices()
	var run: FloorRun = await _setup_run()
	await _test_treasure_room(run)
	await _test_rest_room(run)
	await _test_boss_room(run)
	run.queue_free()
	FloorRun.forced_seed = 0
	paused = false
	await _frames(2)
	print("RESULT: %s (%d failure(s))" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   - ", label)
	else:
		failures += 1
		print("  FAIL - ", label)


func _frames(count: int) -> void:
	for i: int in count:
		await physics_frame


func _setup_run() -> FloorRun:
	FloorRun.forced_seed = TEST_SEED
	var run: FloorRun = (load(FLOOR_SCENE) as PackedScene).instantiate() as FloorRun
	root.add_child(run)
	await _frames(10)
	return run


func _find_room(run: FloorRun, room_type: int) -> Vector2i:
	for pos: Vector2i in run.layout.order:
		if run.layout.get_room(pos).room_type == room_type:
			return pos
	return Vector2i(-999, -999)


func _feature(run: FloorRun, kind: RoomInteractable.Kind) -> RoomInteractable:
	for feature: RoomInteractable in run.get_features():
		if feature.kind == kind:
			return feature
	return null


func _test_roll_choices() -> void:
	print("[1] 선택지 생성: 3개, 최저 등급 보장, 기반 중복 없음")
	var table: LootTable = load("res://resources/loot/loot_table.tres") as LootTable
	var generator: LootGenerator = LootGenerator.new(table, 7)
	var ok_count: bool = true
	var ok_rarity: bool = true
	var ok_distinct: bool = true
	for i: int in range(50):
		var source: LootGenerator.DropSource = LootGenerator.DropSource.BOSS if i % 2 == 0 else LootGenerator.DropSource.CHEST
		var choices: Array[ItemInstance] = generator.roll_choices(source, 3, 5)
		ok_count = ok_count and choices.size() == 3
		var bases: Array[String] = []
		for item: ItemInstance in choices:
			ok_rarity = ok_rarity and item.rarity >= int(LootGenerator.DROP_RULES[source]["min_rarity"])
			ok_distinct = ok_distinct and not bases.has(item.base.id)
			bases.append(item.base.id)
	_check(ok_count, "항상 3개")
	_check(ok_rarity, "보물 고급 이상 / 보스 희귀 이상")
	_check(ok_distinct, "같은 선택지 안에 기반 중복 없음")


func _test_treasure_room(run: FloorRun) -> void:
	print("[2] 보물방: 상자 → 3택1 패널 → 장착 / 다시 열 수 없음")
	var pos: Vector2i = _find_room(run, RoomTemplate.RoomType.TREASURE)
	_check(run.layout.has_room(pos), "층에 보물방 존재")
	if not run.layout.has_room(pos):
		return
	run.enter_room(pos, &"")
	await _frames(3)
	var chest: RoomInteractable = _feature(run, RoomInteractable.Kind.CHEST)
	_check(chest != null and chest.is_usable(), "보물방에 열 수 있는 상자")
	if chest == null:
		return
	var cell: Vector2i = Vector2i(chest.position / RoomTemplate.TILE_SIZE) - Vector2i(0, 1)
	_check(run.room.rows[cell.y][cell.x] != RoomTiles.SOLID, "상자가 벽 속이 아님")

	# 열었다 닫으면 선택지 유지
	chest.interact()
	await process_frame
	_check(run.reward_panel.is_open() and paused, "패널 열림 + 일시정지")
	var floor_room: FloorLayout.Room = run.layout.get_room(pos)
	var first_choices: Array[ItemInstance] = floor_room.reward_choices.duplicate()
	_check(first_choices.size() == 3, "선택지 3개")
	run.reward_panel.close()
	_check(not paused, "닫으면 일시정지 해제")
	chest.interact()
	await process_frame
	_check(floor_room.reward_choices == first_choices, "다시 열어도 같은 선택지 (재굴림 없음)")

	var picked: ItemInstance = first_choices[1]
	var ok: bool = run.reward_panel.choose(1, true)
	await process_frame
	var equipped: bool = false
	for s: int in EquipmentComponent.EquipSlot.values():
		if run.player.equipment.get_item(s as EquipmentComponent.EquipSlot) == picked:
			equipped = true
	_check(ok and equipped, "고른 아이템 장착")
	_check(not run.reward_panel.is_open() and not paused, "선택 후 패널 닫힘")
	_check(floor_room.reward_claimed and not chest.is_usable(), "상자 사용 처리")
	_check(not chest.interact() and not run.reward_panel.is_open(), "빈 상자는 다시 열리지 않음")

	# 방을 다시 지어도 빈 상자 유지
	run.enter_room(pos, &"")
	await _frames(2)
	var rebuilt: RoomInteractable = _feature(run, RoomInteractable.Kind.CHEST)
	_check(rebuilt != null and not rebuilt.is_usable(), "재입장 시 빈 상자로 표시")


func _test_rest_room(run: FloorRun) -> void:
	print("[3] 휴식방: 모닥불로 체력 회복 (1회)")
	var pos: Vector2i = _find_room(run, RoomTemplate.RoomType.REST)
	_check(run.layout.has_room(pos), "층에 휴식방 존재")
	if not run.layout.has_room(pos):
		return
	run.enter_room(pos, &"")
	await _frames(3)
	var fire: RoomInteractable = _feature(run, RoomInteractable.Kind.CAMPFIRE)
	_check(fire != null and fire.is_usable(), "휴식방에 모닥불")
	if fire == null:
		return
	var health: HealthComponent = run.player.health
	health.current_health = 1
	fire.interact()
	var expected: int = mini(health.max_health, 1 + ceili(health.max_health * FloorRun.REST_HEAL_RATIO))
	_check(health.current_health == expected, "최대 체력의 50%% 회복 (%d → %d)" % [1, health.current_health])
	var before: int = health.current_health
	fire.interact()
	_check(health.current_health == before and not fire.is_usable(), "두 번째는 회복 없음")


func _test_boss_room(run: FloorRun) -> void:
	print("[4] 보스방: 클리어 → 보스 상자(희귀 이상) + 계단 → 다음 층")
	var pos: Vector2i = run.layout.boss_pos
	run.enter_room(pos, &"")
	await _frames(3)
	var had_enemies: bool = run.room.get_alive_enemy_count() > 0
	if had_enemies:
		_check(_feature(run, RoomInteractable.Kind.STAIRS) == null, "클리어 전에는 계단 없음")
		for enemy: Node in run.room.get_node("Enemies").get_children():
			if enemy.has_signal(&"died"):
				enemy.emit_signal(&"died")
			enemy.queue_free()
		await _frames(2)
	var chest: RoomInteractable = _feature(run, RoomInteractable.Kind.CHEST)
	var stairs: RoomInteractable = _feature(run, RoomInteractable.Kind.STAIRS)
	_check(chest != null and stairs != null, "보스 상자·계단 등장")
	if chest == null or stairs == null:
		return
	_check(chest.position.distance_to(stairs.position) >= RoomTemplate.TILE_SIZE * 2, "상자와 계단이 겹치지 않음")
	chest.interact()
	await process_frame
	var choices: Array[ItemInstance] = run.layout.get_room(pos).reward_choices
	var rare_ok: bool = choices.size() == 3
	for item: ItemInstance in choices:
		rare_ok = rare_ok and item.rarity >= Rarity.Tier.RARE
	_check(rare_ok, "보스 선택지 3개 모두 희귀 이상")
	var bag_before: int = run.player.bag.get_count()
	_check(run.reward_panel.choose(0, false), "G: 가방에 넣기")
	_check(run.player.bag.get_count() == bag_before + 1, "가방에 1개 추가")

	stairs.interact()
	await _frames(3)
	_check(run.floor_index == 2 and run.current_pos == run.layout.start_pos, "계단 → 2층 시작방")
	_check(run.loot_manager.item_level == 1 + LootManager.ITEM_LEVEL_PER_FLOOR, "2층 아이템 레벨 반영")
