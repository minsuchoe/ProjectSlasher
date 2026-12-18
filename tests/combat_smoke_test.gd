extends SceneTree
## M1 전투 코어 스모크 테스트 (헤드리스).
## 실행: "$GODOT" --headless --path . --script res://tests/combat_smoke_test.gd

const ARENA_SCENE: String = "res://scenes/test_arena.tscn"

var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_unparried_slash_hurts_player()
	await _test_parry_blocks_and_staggers()
	await _test_groggy_doubles_damage()
	await _test_dash_iframes_evade()
	await _test_player_stats_from_equipment()
	print("RESULT: %s (%d failure(s))" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   - ", label)
	else:
		failures += 1
		print("  FAIL - ", label)


func _setup_arena() -> Node2D:
	Engine.time_scale = 1.0
	var arena: Node2D = (load(ARENA_SCENE) as PackedScene).instantiate() as Node2D
	# Isolate the knight: remove slimes
	for child: Node in arena.get_node("Enemies").get_children():
		if not (child is RuinKnight):
			child.free()
	root.add_child(arena)
	var player: Player = arena.get_node("Player") as Player
	player.global_position = Vector2(880.0, 560.0)
	await _frames(2)
	return arena


func _teardown(arena: Node2D) -> void:
	for action: StringName in [&"parry", &"dash", &"attack"]:
		Input.action_release(action)
	arena.queue_free()
	await _frames(2)
	Engine.time_scale = 1.0


func _frames(count: int) -> void:
	for i: int in count:
		await physics_frame


func _wait_until(predicate: Callable, max_frames: int) -> bool:
	for i: int in max_frames:
		if predicate.call():
			return true
		await physics_frame
	return false


func _press(action: StringName) -> void:
	Input.action_press(action)
	await physics_frame
	Input.action_release(action)


func _test_unparried_slash_hurts_player() -> void:
	print("[1] 패링하지 않으면 베기에 맞는다")
	var arena: Node2D = await _setup_arena()
	var player: Player = arena.get_node("Player") as Player
	var knight: RuinKnight = arena.get_node("Enemies/RuinKnight") as RuinKnight
	var started: bool = await _wait_until(func() -> bool: return knight.state == RuinKnight.State.WINDUP, 240)
	_check(started, "기사가 예고 동작(WINDUP)에 들어감")
	_check(knight.attack_type == RuinKnight.AttackType.SLASH, "근거리에서는 흰색(패링 가능) 베기를 선택")
	var hurt: bool = await _wait_until(func() -> bool: return player.health.current_health < 100, 120)
	_check(hurt, "플레이어 체력 감소 (현재 %d)" % player.health.current_health)
	_check(player.health.is_invincible(), "피격 후 무적 시간 부여")
	await _teardown(arena)


func _test_parry_blocks_and_staggers() -> void:
	print("[2] 타이밍 맞춘 패링은 피해 없이 적을 경직시킨다")
	var arena: Node2D = await _setup_arena()
	var player: Player = arena.get_node("Player") as Player
	var knight: RuinKnight = arena.get_node("Enemies/RuinKnight") as RuinKnight
	var parried_count: Array[int] = [0]
	player.parried.connect(func(_s: Node2D) -> void: parried_count[0] += 1)
	await _wait_until(func() -> bool: return knight.state == RuinKnight.State.WINDUP and knight.state_timer <= 0.06, 240)
	# 대시를 모두 쓴 상태에서 패링 → 1회 환급되어야 함
	player.dash_charges = 0
	player.dash_recharge_timer = 10.0
	await _press(&"parry")
	var resolved: bool = await _wait_until(func() -> bool: return knight.state == RuinKnight.State.STUNNED, 30)
	_check(resolved, "기사가 패링당해 STUNNED 상태")
	_check(parried_count[0] == 1, "parried 시그널 1회 발생")
	_check(player.health.current_health == 100, "플레이어 체력 유지 (현재 %d)" % player.health.current_health)
	_check(knight.stagger.current_stagger > 0.0, "기사 그로기 게이지 누적 (%.1f)" % knight.stagger.current_stagger)
	_check(player.counter_timer > 0.0, "반격 보너스 준비")
	_check(player.dash_charges == 1, "패링 성공 → 대시 1회 환급 (현재 %d)" % player.dash_charges)
	await _teardown(arena)


func _test_groggy_doubles_damage() -> void:
	print("[3] 그로기 중에는 받는 피해 2배")
	var arena: Node2D = await _setup_arena()
	var knight: RuinKnight = arena.get_node("Enemies/RuinKnight") as RuinKnight
	knight.stagger.add_stagger(1000.0)
	await _frames(1)
	_check(knight.state == RuinKnight.State.GROGGY, "게이지가 차면 GROGGY 상태")
	var before: int = knight.health.current_health
	knight.take_damage(25, 1.0)
	_check(before - knight.health.current_health == 50, "25 피해 → 50 적용 (실제 %d)" % (before - knight.health.current_health))
	await _teardown(arena)


func _test_dash_iframes_evade() -> void:
	print("[4] 공격 직전 대시는 무적으로 회피된다")
	var arena: Node2D = await _setup_arena()
	var player: Player = arena.get_node("Player") as Player
	var knight: RuinKnight = arena.get_node("Enemies/RuinKnight") as RuinKnight
	var dodged: Array[int] = [0]
	player.perfect_dodged.connect(func() -> void: dodged[0] += 1)
	await _wait_until(func() -> bool: return knight.state == RuinKnight.State.WINDUP and knight.state_timer <= 0.02, 240)
	# Dash toward the knight (through it) so the i-frames cover the active frames
	Input.action_press(&"move_right")
	await _press(&"dash")
	Input.action_release(&"move_right")
	await _wait_until(func() -> bool: return knight.state == RuinKnight.State.RECOVERY, 60)
	_check(player.health.current_health == 100, "대시 무적으로 피해 없음 (현재 %d)" % player.health.current_health)
	_check(dodged[0] == 1, "저스트 회피 발동")
	_check(player.dash_charges == player.get_max_dash_charges(), "저스트 회피 → 소모한 대시 환급 (현재 %d)" % player.dash_charges)
	await _teardown(arena)


func _test_player_stats_from_equipment() -> void:
	print("[5] 장비 스탯이 플레이어 전투 수치에 반영된다")
	var arena: Node2D = await _setup_arena()
	for enemy: Node in arena.get_node("Enemies").get_children():
		enemy.free()  # 피격·히트스톱이 수치·재충전 시간 검증을 흔들지 않도록
	var player: Player = arena.get_node("Player") as Player
	var table: LootTable = load("res://resources/loot/loot_table.tres") as LootTable
	var stats: StatBlock = player.stats

	_check(player.equipment.get_item(EquipmentComponent.EquipSlot.WEAPON_1) != null, "시작 무기(한손검) 장착")
	_check(player.compute_attack_damage(false, false) == 25, "한손검 기본 피해 25 (실제 %d)" % player.compute_attack_damage(false, false))
	_check(player.compute_attack_damage(true, false) == 50, "반격 ×2 = 50")
	_check(player.compute_attack_damage(false, true) == 38, "치명타 ×1.5 = 38 (37.5 반올림)")

	var ring: ItemInstance = ItemInstance.new()
	ring.base = table.find_base("ring")
	ring.affixes.append(RolledAffix.new(table.find_affix("atk_pct"), 0, 0.1))
	ring.affixes.append(RolledAffix.new(table.find_affix("max_hp"), 0, 10.0))
	ring.affixes.append(RolledAffix.new(table.find_affix("defense"), 0, 4.0))
	ring.affixes.append(RolledAffix.new(table.find_affix("dash_charges"), 0, 1.0))
	player.equipment.equip(ring, EquipmentComponent.EquipSlot.TRINKET_1)
	_check(player.compute_attack_damage(false, false) == 28, "공격력 +10%% → 28 (27.5 반올림, 실제 %d)" % player.compute_attack_damage(false, false))
	_check(player.health.max_health == 110 and player.health.current_health == 110, "최대 체력 +10 → 110/110")
	_check(player.reduce_incoming_damage(26) == 25, "방어력 4: 26 피해 → 25")
	_check(player.get_max_dash_charges() == 3 and player.dash_charges == 3, "대시 횟수 +1 → 3회 충전")

	player.equipment.unequip(EquipmentComponent.EquipSlot.TRINKET_1)
	_check(player.health.max_health == 100 and player.health.current_health == 100, "해제 시 최대 체력 100 복귀")
	_check(player.dash_charges == 2, "해제 시 대시 충전 2회로 제한")

	stats.add_modifier(StatModifier.new(StatIds.MOVE_SPEED, StatModifier.Type.PERCENT, 0.1, self))
	_check(is_equal_approx(player.get_move_speed(), 418.0), "이동 속도 +10% → 418")
	stats.remove_modifiers_from_source(self)

	# 대시 충전 소모 → 재충전
	await _press(&"dash")
	await _frames(1)
	_check(player.dash_charges == 1, "대시 1회 → 충전 1 남음")
	var recharge_total: float = Player.DASH_RECHARGE_TIME + Player.DASH_RECHARGE_DELAY
	await _frames(int(recharge_total * 60.0) - 15)
	_check(player.dash_charges == 1, "지연+재충전 시간 전에는 아직 1")
	await _frames(25)
	_check(player.dash_charges == 2, "%.1f초(지연 포함) 후 재충전 → 2" % recharge_total)
	await _teardown(arena)
