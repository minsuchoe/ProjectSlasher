extends SceneTree
## 런 가방 · 무기 교체(Tab) · 인벤토리 화면 스모크 테스트 (헤드리스).
## 실행: "$GODOT" --headless --path . --script res://tests/inventory_test.gd

const ARENA_SCENE: String = "res://scenes/test_arena.tscn"
const W1: EquipmentComponent.EquipSlot = EquipmentComponent.EquipSlot.WEAPON_1
const W2: EquipmentComponent.EquipSlot = EquipmentComponent.EquipSlot.WEAPON_2
const T1: EquipmentComponent.EquipSlot = EquipmentComponent.EquipSlot.TRINKET_1

var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_store_and_full_bag()
	await _test_weapon_swap()
	await _test_inventory_panel()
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


func _press(action: StringName) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)
	await _frames(1)


func _send_action(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	var release: InputEventAction = InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)
	await process_frame


func _setup_arena() -> Node2D:
	Engine.time_scale = 1.0
	var arena: Node2D = (load(ARENA_SCENE) as PackedScene).instantiate() as Node2D
	root.add_child(arena)
	await _frames(2)
	for enemy: Node in arena.get_node("Enemies").get_children():
		enemy.free()
	await _frames(20)  # 착지
	return arena


func _teardown(arena: Node2D) -> void:
	paused = false
	arena.queue_free()
	await _frames(2)
	Engine.time_scale = 1.0


func _make(table: LootTable, base_id: String) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new()
	item.base = table.find_base(base_id)
	return item


func _test_store_and_full_bag() -> void:
	print("[1] G: 가방에 넣기 / 가방이 가득 차면 거부, 교체된 장비는 바닥으로")
	var arena: Node2D = await _setup_arena()
	var manager: LootManager = arena.get_node("LootManager") as LootManager
	var player: Player = arena.get_node("Player") as Player
	var parent: Node = arena.get_node("Enemies")

	var ring: ItemInstance = _make(manager.table, "ring")
	var pickup: ItemPickup = manager.spawn_pickup(ring, player.global_position, parent)
	await _frames(2)
	_check(pickup.tooltip_text.get_parsed_text().contains("가방에 넣기"), "툴팁에 [G] 가방에 넣기 안내")
	await _press(&"store_item")
	_check(player.bag.get_item(0) == ring and player.equipment.get_item(T1) == null, "G: 장착하지 않고 가방에 넣음")
	_check(manager.get_pickups().is_empty(), "넣은 아이템은 바닥에서 사라짐")

	while player.bag.has_room():
		player.bag.add(_make(manager.table, "amulet"))
	_check(player.bag.get_count() == RunBagComponent.DEFAULT_CAPACITY, "가방 용량 %d" % RunBagComponent.DEFAULT_CAPACITY)
	var spear: ItemInstance = _make(manager.table, "spear")
	var spear_pickup: ItemPickup = manager.spawn_pickup(spear, player.global_position, parent)
	_check(not manager.store_pickup(spear_pickup) and is_instance_valid(spear_pickup), "가방이 가득 차면 넣기 거부 (아이템은 바닥에 남음)")

	# 무기 2 채운 뒤 활성 무기 교체 → 가방이 가득이라 기존 무기는 바닥으로
	player.equipment.equip(_make(manager.table, "dagger"), W2)
	var old_sword: ItemInstance = player.equipment.get_item(W1)
	manager.pick_up(spear_pickup)
	await _frames(1)
	var floor_items: Array[ItemPickup] = manager.get_pickups()
	_check(player.equipment.get_item(W1) == spear and floor_items.size() == 1 and floor_items[0].item == old_sword,
		"가방이 가득 차면 교체된 무기는 바닥에 내려놓음")
	await _teardown(arena)


func _test_weapon_swap() -> void:
	print("[2] Tab: 무기 1 ↔ 무기 2 교체 (비활성 무기는 스탯 미적용)")
	var arena: Node2D = await _setup_arena()
	var manager: LootManager = arena.get_node("LootManager") as LootManager
	var player: Player = arena.get_node("Player") as Player

	await _press(&"swap_weapon")
	_check(player.equipment.active_weapon == W1, "무기 2가 비어 있으면 교체하지 않음")

	player.equipment.equip(_make(manager.table, "greatsword"), W2)
	_check(player.compute_attack_damage(false, false) == 25, "비활성 대검은 스탯 미적용 (피해 25)")
	var swapped: Array[ItemInstance] = []
	player.weapon_swapped.connect(func(item: ItemInstance) -> void: swapped.append(item))
	await _press(&"swap_weapon")
	_check(player.equipment.active_weapon == W2 and player.compute_attack_damage(false, false) == 40, "Tab → 대검 활성 (피해 40)")
	_check(swapped.size() == 1, "weapon_swapped 시그널")
	await _press(&"swap_weapon")
	_check(player.equipment.active_weapon == W1 and player.compute_attack_damage(false, false) == 25, "다시 Tab → 한손검")

	player.is_attacking = true
	_check(not player.try_swap_weapon(), "공격 중에는 교체 불가")
	player.is_attacking = false
	await _teardown(arena)


func _test_inventory_panel() -> void:
	print("[3] I: 인벤토리 — 일시정지, 가방에서 장착, 해제, 버리기")
	var arena: Node2D = await _setup_arena()
	var manager: LootManager = arena.get_node("LootManager") as LootManager
	var player: Player = arena.get_node("Player") as Player
	var panel: InventoryPanel = arena.get_node("HUD/InventoryPanel") as InventoryPanel
	_check(panel != null and not panel.visible, "인벤토리 패널 존재 (닫힌 상태)")

	var ring: ItemInstance = _make(manager.table, "ring")
	var greatsword: ItemInstance = _make(manager.table, "greatsword")
	player.bag.add(ring)
	player.bag.add(greatsword)

	await _send_action(&"inventory")
	_check(panel.visible and paused, "I: 열리면 게임 일시정지")

	# 가방의 반지 장착 → 빈 장신구 1 슬롯, 가방에서 빠짐
	panel.select(InventoryPanel.KIND_BAG, 0)
	_check(panel.get_detail_text().contains("장착 시 변화") and panel.get_detail_text().contains("장신구 1"), "상세: 비교 + 장착될 슬롯 표시")
	_check(panel.activate_selected() and player.equipment.get_item(T1) == ring, "가방 → 장착 (장신구 1)")
	_check(player.bag.get_count() == 1 and player.bag.get_item(0) == greatsword, "장착한 아이템은 가방에서 빠짐")

	# 대검 장착: 무기 2가 비어 있으니 무기 2로
	panel.select(InventoryPanel.KIND_BAG, 0)
	panel.activate_selected()
	_check(player.equipment.get_item(W2) == greatsword and player.bag.get_count() == 0, "대검 → 빈 무기 2 슬롯")

	# 활성 무기는 해제·버리기 불가
	panel.select(InventoryPanel.KIND_EQUIP, W1)
	_check(not panel.activate_selected() and player.equipment.get_item(W1) != null, "활성 무기 해제 불가")
	_check(not panel.drop_selected(), "활성 무기 버리기 불가")

	# Tab(패널 안) → 대검 활성, 이제 한손검은 해제 가능
	await _send_action(&"swap_weapon")
	_check(player.equipment.active_weapon == W2, "패널에서 Tab으로 무기 교체")
	var sword: ItemInstance = player.equipment.get_item(W1)
	panel.select(InventoryPanel.KIND_EQUIP, W1)
	_check(panel.activate_selected() and player.equipment.get_item(W1) == null and player.bag.get_item(0) == sword, "비활성 무기 해제 → 가방")

	# 버리기 → 플레이어 앞 바닥에 생김
	panel.select(InventoryPanel.KIND_BAG, 0)
	_check(panel.drop_selected() and player.bag.get_count() == 0, "가방 아이템 버리기")
	_check(manager.get_pickups().size() == 1 and manager.get_pickups()[0].item == sword, "버린 아이템이 바닥에 생성")

	await _send_action(&"inventory")
	_check(not panel.visible and not paused, "I: 닫으면 일시정지 해제")
	await _teardown(arena)
