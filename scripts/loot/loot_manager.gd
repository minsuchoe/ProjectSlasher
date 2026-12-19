class_name LootManager
extends Node
## 드롭 생성과 줍기를 담당한다 (docs/loot_system.md 3·6장).
## - LootDropper가 그룹 호출로 request_drop()을 요청 → LootGenerator로 굴려 ItemPickup 생성
## - 플레이어 근처의 가장 가까운 아이템에 비교 툴팁 표시
## - interact(F): 장착, 기존 장비는 런 가방으로 (가득 차면 바닥) / store_item(G): 장착하지 않고 가방에 넣기

signal item_dropped(pickup: ItemPickup)
signal item_picked_up(item: ItemInstance, replaced: ItemInstance)
signal item_stored(item: ItemInstance)

const GROUP: StringName = &"loot_manager"
const PICKUP_SCENE: PackedScene = preload("res://scenes/loot/item_pickup.tscn")
const LOOT_TABLE_PATH: String = "res://resources/loot/loot_table.tres"
const ACTION_INTERACT: StringName = &"interact"
const ACTION_STORE: StringName = &"store_item"
const INTERACT_KEY_HINT: String = "F"
const STORE_KEY_HINT: String = "G"
const PLAYER_DROP_OFFSET_X: float = 28.0

const PICKUP_RANGE_X: float = 48.0
const PICKUP_RANGE_Y: float = 64.0
const DROP_SPREAD_X: float = 56.0
const SWAP_DROP_OFFSET_X: float = 36.0

## 층당 아이템 레벨: 1층 1, 2층 6, 3층 11 … (출처 보너스 별도)
const ITEM_LEVEL_PER_FLOOR: int = 5
const MAX_ITEM_LEVEL: int = 20
const SOURCE_ITEM_LEVEL_BONUS: Dictionary = {
	LootGenerator.DropSource.NORMAL: 0,
	LootGenerator.DropSource.ELITE: 1,
	LootGenerator.DropSource.CHEST: 1,
	LootGenerator.DropSource.BOSS: 3,
}

@export var player_path: NodePath
## 플레이어가 버린 아이템을 붙일 노드 (방). 비우면 플레이어의 부모.
@export var drop_parent_path: NodePath
@export var item_level: int = 1
## 0 이상이면 고정 시드 (테스트·재현용).
@export var drop_seed: int = -1

var player: Player = null
var table: LootTable = null
var generator: LootGenerator = null

var _pickups: Array[ItemPickup] = []
var _focused: ItemPickup = null


func _ready() -> void:
	add_to_group(GROUP)
	table = load(LOOT_TABLE_PATH) as LootTable
	generator = LootGenerator.new(table, drop_seed)
	if not player_path.is_empty():
		player = get_node_or_null(player_path) as Player
	if player == null:
		player = get_tree().get_first_node_in_group(&"player") as Player
	if player != null:
		player.equipment.equipment_changed.connect(_on_equipment_changed)
		player.equipment.active_weapon_changed.connect(_on_equipment_changed)
		player.bag.bag_changed.connect(_refresh_focused_tooltip)


func set_floor(floor_index: int) -> void:
	item_level = clampi(1 + (floor_index - 1) * ITEM_LEVEL_PER_FLOOR, 1, MAX_ITEM_LEVEL)


func get_item_level_for(source: int) -> int:
	return clampi(item_level + int(SOURCE_ITEM_LEVEL_BONUS.get(source, 0)), 1, MAX_ITEM_LEVEL)


## LootDropper가 그룹 호출로 부른다. parent: 아이템을 붙일 노드 (방이 바뀌면 함께 사라짐).
func request_drop(source: int, world_position: Vector2, parent: Node, level_override: int = 0) -> Array[ItemPickup]:
	var spawned: Array[ItemPickup] = []
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return spawned
	var level: int = level_override if level_override > 0 else get_item_level_for(source)
	var magic_find: float = player.get_magic_find() if player != null else 0.0
	var items: Array[ItemInstance] = generator.roll_drops(source as LootGenerator.DropSource, level, magic_find)
	for i: int in range(items.size()):
		# 여러 개면 좌우로 번갈아 퍼뜨린다
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var spread: float = DROP_SPREAD_X * side * (1.0 + floorf(float(i) * 0.5))
		if items.size() == 1:
			spread = DROP_SPREAD_X * (1.0 if generator.rng.randf() < 0.5 else -1.0) * 0.6
		spawned.append(spawn_pickup(items[i], world_position, parent, spread))
	return spawned


func spawn_pickup(item: ItemInstance, world_position: Vector2, parent: Node, pop_offset_x: float = 0.0) -> ItemPickup:
	var pickup: ItemPickup = PICKUP_SCENE.instantiate() as ItemPickup
	parent.add_child(pickup)
	pickup.global_position = world_position
	pickup.setup(item)
	if not is_zero_approx(pop_offset_x):
		pickup.pop(pop_offset_x)
	pickup.tree_exiting.connect(_on_pickup_exiting.bind(pickup), CONNECT_ONE_SHOT)
	_pickups.append(pickup)
	item_dropped.emit(pickup)
	return pickup


func get_pickups() -> Array[ItemPickup]:
	return _pickups


func get_focused_pickup() -> ItemPickup:
	return _focused


func _physics_process(_delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_update_focus()
	if _focused == null or player.is_dead:
		return
	if Input.is_action_just_pressed(ACTION_INTERACT):
		pick_up(_focused)
	elif Input.is_action_just_pressed(ACTION_STORE):
		store_pickup(_focused)


## 아이템을 장착한다. 그 슬롯에 있던 장비는 런 가방으로, 가방이 가득 차면 같은 자리에 내려놓는다.
## 반환: 교체된 기존 장비 (없으면 null).
func pick_up(pickup: ItemPickup) -> ItemInstance:
	if pickup == null or not is_instance_valid(pickup) or player == null:
		return null
	var item: ItemInstance = pickup.item
	var drop_position: Vector2 = pickup.global_position
	var parent: Node = pickup.get_parent()
	_remove_pickup(pickup)

	var target_slot: EquipmentComponent.EquipSlot = player.equipment.get_target_slot(item)
	var replaced: ItemInstance = player.equipment.equip(item, target_slot)
	if replaced != null and not player.bag.add(replaced) and parent != null:
		spawn_pickup(replaced, drop_position, parent, -player.facing_direction * SWAP_DROP_OFFSET_X)

	_announce(item.get_display_name(), Rarity.get_color(item.rarity))
	item_picked_up.emit(item, replaced)
	return replaced


## 장착하지 않고 런 가방에 넣는다. 가방이 가득 차면 false.
func store_pickup(pickup: ItemPickup) -> bool:
	if pickup == null or not is_instance_valid(pickup) or player == null:
		return false
	if not player.bag.has_room():
		_announce("가방이 가득 찼습니다", Color(1.0, 0.45, 0.45))
		return false
	var item: ItemInstance = pickup.item
	_remove_pickup(pickup)
	player.bag.add(item)
	_announce("가방 ← %s" % item.get_display_name(), Rarity.get_color(item.rarity))
	item_stored.emit(item)
	return true


## 보상 선택지(n택1) 생성. 출처별 최저 등급·아이템 레벨 보너스를 따른다.
func roll_choices(source: int, count: int) -> Array[ItemInstance]:
	var magic_find: float = player.get_magic_find() if player != null else 0.0
	return generator.roll_choices(source as LootGenerator.DropSource, count, get_item_level_for(source), magic_find)


## 바닥을 거치지 않고 아이템을 받는다 (보상 선택 등).
## equip=true: 장착, 기존 장비는 가방으로 (가득 차면 발밑에) / false: 가방에 넣기 (가득 차면 false).
func claim_item(item: ItemInstance, equip: bool) -> bool:
	if item == null or player == null:
		return false
	if not equip:
		if not player.bag.add(item):
			_announce("가방이 가득 찼습니다", Color(1.0, 0.45, 0.45))
			return false
		_announce("가방 ← %s" % item.get_display_name(), Rarity.get_color(item.rarity))
		item_stored.emit(item)
		return true
	var replaced: ItemInstance = player.equipment.equip(item, player.equipment.get_target_slot(item))
	if replaced != null and not player.bag.add(replaced):
		drop_item(replaced)
	_announce(item.get_display_name(), Rarity.get_color(item.rarity))
	item_picked_up.emit(item, replaced)
	return true


## 플레이어 발밑(바라보는 방향 앞)에 아이템을 내려놓는다 (인벤토리 '버리기').
func drop_item(item: ItemInstance) -> ItemPickup:
	if item == null or player == null:
		return null
	var parent: Node = _get_drop_parent()
	if parent == null:
		return null
	return spawn_pickup(item, player.global_position, parent, player.facing_direction * PLAYER_DROP_OFFSET_X)


## 툴팁 내용: 아이템 정보 + 장착 중인 장비와의 비교 + 줍기 안내.
func build_tooltip_lines(item: ItemInstance) -> Array[String]:
	var lines: Array[String] = ItemTooltip.build_info_lines(item)
	if player != null:
		var target_slot: EquipmentComponent.EquipSlot = player.equipment.get_target_slot(item)
		lines.append_array(ItemTooltip.build_compare_lines(item, player.equipment.get_item(target_slot)))
		var bag_text: String = "가방 %d/%d" % [player.bag.get_count(), player.bag.capacity]
		if not player.bag.has_room():
			bag_text = ItemTooltip.warn("가방 가득 참")
		lines.append(ItemTooltip.dim("[%s] 장착   [%s] 가방에 넣기 " % [INTERACT_KEY_HINT, STORE_KEY_HINT]) + "(" + bag_text + ")")
	else:
		lines.append(ItemTooltip.dim("[%s] 장착" % INTERACT_KEY_HINT))
	return lines


func _remove_pickup(pickup: ItemPickup) -> void:
	_pickups.erase(pickup)
	if _focused == pickup:
		_focused = null
	pickup.queue_free()


func _get_drop_parent() -> Node:
	if not drop_parent_path.is_empty():
		var node: Node = get_node_or_null(drop_parent_path)
		if node != null:
			return node
	return player.get_parent() if player != null else null


func _announce(text: String, color: Color) -> void:
	if player != null and player.get_parent() != null:
		FloatingText.spawn(player.get_parent(), player.global_position + Vector2(0.0, -56.0), text, color, 16)


func _update_focus() -> void:
	var best: ItemPickup = null
	var best_distance: float = INF
	for pickup: ItemPickup in _pickups:
		if not is_instance_valid(pickup):
			continue
		var offset: Vector2 = pickup.global_position - player.global_position
		if absf(offset.x) > PICKUP_RANGE_X or absf(offset.y) > PICKUP_RANGE_Y:
			continue
		if offset.length() < best_distance:
			best_distance = offset.length()
			best = pickup
	if best == _focused:
		return
	if _focused != null and is_instance_valid(_focused):
		_focused.set_focused(false)
	_focused = best
	_refresh_focused_tooltip()


func _refresh_focused_tooltip() -> void:
	if _focused != null and is_instance_valid(_focused):
		_focused.set_focused(true, build_tooltip_lines(_focused.item))


func _on_equipment_changed(_slot: int, _item: ItemInstance = null) -> void:
	_refresh_focused_tooltip()


func _on_pickup_exiting(pickup: ItemPickup) -> void:
	_pickups.erase(pickup)
	if _focused == pickup:
		_focused = null
