extends SceneTree
## 적 처치 드롭 → 비교 툴팁 → 줍기(장착·교체) 스모크 테스트 (헤드리스).
## 실행: "$GODOT" --headless --path . --script res://tests/loot_drop_test.gd

const ARENA_SCENE: String = "res://scenes/test_arena.tscn"

var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_enemy_death_drops()
	await _test_tooltip_and_pickup()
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


func _setup_arena() -> Node2D:
	Engine.time_scale = 1.0
	var arena: Node2D = (load(ARENA_SCENE) as PackedScene).instantiate() as Node2D
	root.add_child(arena)
	await _frames(2)
	return arena


func _teardown(arena: Node2D) -> void:
	Input.action_release(&"interact")
	arena.queue_free()
	await _frames(2)
	Engine.time_scale = 1.0


func _test_enemy_death_drops() -> void:
	print("[1] 적이 죽으면 LootDropper → LootManager가 아이템을 떨어뜨린다")
	var arena: Node2D = await _setup_arena()
	var manager: LootManager = arena.get_node("LootManager") as LootManager
	var slime: DummySlime = arena.get_node("Enemies/DummySlime1") as DummySlime
	var dropper: LootDropper = slime.get_node("LootDropper") as LootDropper
	_check(dropper != null, "슬라임에 LootDropper 부착")
	var knight_dropper: LootDropper = arena.get_node("Enemies/RuinKnight/LootDropper") as LootDropper
	_check(knight_dropper != null and knight_dropper.drop_source == LootGenerator.DropSource.ELITE, "폐허 기사는 엘리트 드롭")

	dropper.drop_source = LootGenerator.DropSource.BOSS  # 확정 2개·희귀 이상으로 검증
	manager.item_level = 6
	slime.take_damage(9999, 1.0)
	await _frames(3)
	var pickups: Array[ItemPickup] = manager.get_pickups()
	_check(pickups.size() == 2, "보스 규칙 드롭 2개 (실제 %d)" % pickups.size())
	var all_rare: bool = true
	for pickup: ItemPickup in pickups:
		if pickup.item.rarity < Rarity.Tier.RARE or pickup.item.item_level != 6 + 3:
			all_rare = false
	_check(all_rare, "희귀 이상 + 아이템 레벨 6+보스 보너스 3 = 9")
	_check(not pickups.is_empty() and pickups[0].get_parent() == arena.get_node("Enemies"), "아이템은 적이 있던 노드(방)에 붙음")
	_check(not pickups.is_empty() and pickups[0].beam.visible, "희귀 이상은 빛기둥 표시")

	manager.set_floor(3)
	_check(manager.item_level == 11 and manager.get_item_level_for(LootGenerator.DropSource.BOSS) == 14, "3층 아이템 레벨 11, 보스 14")
	await _teardown(arena)


func _test_tooltip_and_pickup() -> void:
	print("[2] 가까이 가면 비교 툴팁, F로 장착하고 기존 장비는 내려놓는다")
	var arena: Node2D = await _setup_arena()
	for enemy: Node in arena.get_node("Enemies").get_children():
		enemy.free()
	var manager: LootManager = arena.get_node("LootManager") as LootManager
	var player: Player = arena.get_node("Player") as Player
	var table: LootTable = manager.table
	var drop_parent: Node = arena.get_node("Enemies")
	await _frames(20)  # 착지

	var greatsword: ItemInstance = ItemInstance.new()
	greatsword.base = table.find_base("greatsword")
	var diffs: Array[Dictionary] = ItemInstance.compare(greatsword, player.equipment.get_item(EquipmentComponent.EquipSlot.WEAPON_1))
	_check(diffs.size() == 1 and String(diffs[0]["text"]) == "공격력 +15", "비교: 대검 vs 한손검 = 공격력 +15")

	# 무기 2 슬롯이 비어 있으므로 그쪽으로 들어가야 한다
	var pickup: ItemPickup = manager.spawn_pickup(greatsword, player.global_position + Vector2(20.0, 0.0), drop_parent)
	await _frames(2)
	_check(manager.get_focused_pickup() == pickup and pickup.tooltip.visible, "근처 아이템에 툴팁 표시")
	var tooltip_text: String = pickup.tooltip_text.get_parsed_text()
	_check(tooltip_text.contains("장착 시 변화") and tooltip_text.contains("빈 슬롯"), "툴팁에 비교 대상(빈 무기 2 슬롯) 표시")

	Input.action_press(&"interact")
	await _frames(2)
	Input.action_release(&"interact")
	await _frames(1)
	_check(player.equipment.get_item(EquipmentComponent.EquipSlot.WEAPON_2) == greatsword, "F: 빈 무기 2 슬롯에 대검 장착")
	_check(manager.get_pickups().is_empty(), "주운 아이템은 바닥에서 사라짐")

	# 무기 슬롯이 가득 → 활성 무기(한손검)와 교체, 한손검은 런 가방으로
	var old_sword: ItemInstance = player.equipment.get_item(EquipmentComponent.EquipSlot.WEAPON_1)
	var dagger: ItemInstance = ItemInstance.new()
	dagger.base = table.find_base("dagger")
	var dagger_pickup: ItemPickup = manager.spawn_pickup(dagger, player.global_position, drop_parent)
	var replaced: ItemInstance = manager.pick_up(dagger_pickup)
	await _frames(1)
	_check(replaced == old_sword and player.equipment.get_item(EquipmentComponent.EquipSlot.WEAPON_1) == dagger, "가득 차면 활성 무기와 교체")
	_check(manager.get_pickups().is_empty() and player.bag.get_item(0) == old_sword, "교체된 한손검은 런 가방으로")
	_check(player.compute_attack_damage(false, false) == 16, "단검 장착 → 피해 16")

	# 장신구는 빈 슬롯부터
	var ring: ItemInstance = ItemInstance.new()
	ring.base = table.find_base("ring")
	manager.pick_up(manager.spawn_pickup(ring, player.global_position, drop_parent))
	_check(player.equipment.get_item(EquipmentComponent.EquipSlot.TRINKET_1) == ring, "반지 → 장신구 1 슬롯")
	await _teardown(arena)
