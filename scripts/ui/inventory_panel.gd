class_name InventoryPanel
extends Control
## 인벤토리 화면 (I / 패드 Back): 장비 7칸 + 런 가방 + 상세(비교) + 캐릭터 스탯.
## 열려 있는 동안 게임을 일시정지한다. 키보드·패드·마우스 모두 버튼 포커스로 조작.
## - 가방 아이템: [Enter/F] 장착 (기존 장비는 그 가방 칸으로)  [Q] 버리기
## - 장착 아이템: [Enter/F] 해제 → 가방  [Q] 버리기   (활성 무기는 해제·버리기 불가)

signal opened()
signal closed()

const ACTION_TOGGLE: StringName = &"inventory"
const ACTION_CANCEL: StringName = &"ui_cancel"
const ACTION_INTERACT: StringName = &"interact"
const ACTION_DROP: StringName = &"item_drop"
const ACTION_SWAP: StringName = &"swap_weapon"

const KIND_EQUIP: StringName = &"equip"
const KIND_BAG: StringName = &"bag"

const SLOT_LABELS: Dictionary = {
	EquipmentComponent.EquipSlot.WEAPON_1: "무기 1",
	EquipmentComponent.EquipSlot.WEAPON_2: "무기 2",
	EquipmentComponent.EquipSlot.OFFHAND: "보조",
	EquipmentComponent.EquipSlot.TRINKET_1: "장신구 1",
	EquipmentComponent.EquipSlot.TRINKET_2: "장신구 2",
	EquipmentComponent.EquipSlot.TRINKET_3: "장신구 3",
	EquipmentComponent.EquipSlot.TRINKET_4: "장신구 4",
}
const SUMMARY_STATS: Array[String] = [
	StatIds.MAX_HP, StatIds.DEFENSE, StatIds.ATTACK_SPEED, StatIds.CRIT_CHANCE,
	StatIds.CRIT_DAMAGE, StatIds.ELEMENT_POWER, StatIds.MOVE_SPEED, StatIds.DASH_CHARGES, StatIds.MAGIC_FIND,
]
const EQUIP_BUTTON_SIZE: Vector2 = Vector2(250.0, 32.0)
const BAG_BUTTON_SIZE: Vector2 = Vector2(160.0, 32.0)
const COLOR_EMPTY: Color = Color(0.45, 0.45, 0.52)

@export var player_path: NodePath

var player: Player = null

var _equip_buttons: Dictionary = {}  # EquipSlot -> Button
var _bag_buttons: Array[Button] = []
var _selected_kind: StringName = KIND_EQUIP
var _selected_index: int = EquipmentComponent.EquipSlot.WEAPON_1
var _paused_before: bool = false
var _status_text: String = ""

@onready var equip_list: VBoxContainer = %EquipList
@onready var bag_grid: GridContainer = %BagGrid
@onready var bag_title: Label = %BagTitle
@onready var detail_text: RichTextLabel = %DetailText
@onready var stats_text: RichTextLabel = %StatsText
@onready var footer_label: Label = %FooterLabel


func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bind_player()


func _bind_player() -> bool:
	if player != null and is_instance_valid(player):
		return true
	if not player_path.is_empty():
		player = get_node_or_null(player_path) as Player
	if player == null:
		player = get_tree().get_first_node_in_group(&"player") as Player
	if player == null:
		return false
	player.equipment.equipment_changed.connect(_on_inventory_changed)
	player.equipment.active_weapon_changed.connect(_on_inventory_changed)
	player.bag.bag_changed.connect(_on_inventory_changed.bind(-1, null))
	player.stats.stats_changed.connect(_on_inventory_changed.bind(-1, null))
	_build_buttons()
	return true


func is_open() -> bool:
	return visible


func open() -> void:
	if visible or not _bind_player() or player.is_dead:
		return
	_paused_before = get_tree().paused
	get_tree().paused = true
	visible = true
	_status_text = ""
	_refresh()
	_focus_selected()
	opened.emit()


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = _paused_before
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner != null and is_ancestor_of(focus_owner):
		focus_owner.release_focus()
	closed.emit()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


# --- 입력 ---

func _unhandled_input(event: InputEvent) -> void:
	if not visible and event.is_action_pressed(ACTION_TOGGLE):
		get_viewport().set_input_as_handled()
		open()


## 열려 있을 때는 GUI 포커스 이동(Tab = ui_focus_next 등)보다 먼저 가로챈다.
func _input(event: InputEvent) -> void:
	if not visible or event.is_echo():
		return
	if event.is_action_pressed(ACTION_TOGGLE) or event.is_action_pressed(ACTION_CANCEL):
		close()
	elif event.is_action_pressed(ACTION_SWAP):
		if not player.try_swap_weapon():
			_set_status("교체할 무기가 없습니다 (무기 2 슬롯 비어 있음)")
	elif event.is_action_pressed(ACTION_DROP):
		drop_selected()
	elif event.is_action_pressed(ACTION_INTERACT):
		activate_selected()
	else:
		return
	get_viewport().set_input_as_handled()


# --- 동작 (테스트에서도 직접 호출) ---

func select(kind: StringName, index: int) -> void:
	_selected_kind = kind
	_selected_index = index
	_refresh_detail()


## 가방 아이템이면 장착, 장착 아이템이면 해제(가방으로).
func activate_selected() -> bool:
	var ok: bool = equip_from_bag(_selected_index) if _selected_kind == KIND_BAG else unequip_to_bag(_selected_index)
	_focus_selected()
	return ok


func equip_from_bag(bag_index: int) -> bool:
	var item: ItemInstance = player.bag.get_item(bag_index)
	if item == null:
		return false
	var target_slot: EquipmentComponent.EquipSlot = player.equipment.get_target_slot(item)
	var replaced: ItemInstance = player.equipment.equip(item, target_slot)
	player.bag.replace_at(bag_index, replaced)
	_set_status("장착: %s" % item.get_display_name())
	return true


func unequip_to_bag(equip_slot: int) -> bool:
	var item: ItemInstance = player.equipment.get_item(equip_slot as EquipmentComponent.EquipSlot)
	if item == null:
		return false
	if _is_locked(equip_slot):
		_set_status("사용 중인 무기는 해제할 수 없습니다 (Tab으로 교체 후)")
		return false
	if not player.bag.has_room():
		_set_status("가방이 가득 찼습니다")
		return false
	player.equipment.unequip(equip_slot as EquipmentComponent.EquipSlot)
	player.bag.add(item)
	_set_status("해제: %s" % item.get_display_name())
	return true


## 선택한 아이템을 바닥에 버린다 (LootManager가 플레이어 앞에 내려놓음).
func drop_selected() -> bool:
	var manager: LootManager = get_tree().get_first_node_in_group(LootManager.GROUP) as LootManager
	if manager == null:
		return false
	var item: ItemInstance = null
	if _selected_kind == KIND_BAG:
		item = player.bag.remove_at(_selected_index)
	else:
		if _is_locked(_selected_index):
			_set_status("사용 중인 무기는 버릴 수 없습니다 (Tab으로 교체 후)")
			return false
		item = player.equipment.unequip(_selected_index as EquipmentComponent.EquipSlot)
	if item == null:
		return false
	manager.drop_item(item)
	_set_status("버림: %s" % item.get_display_name())
	_focus_selected()
	return true


func get_selected_item() -> ItemInstance:
	if _selected_kind == KIND_BAG:
		return player.bag.get_item(_selected_index)
	return player.equipment.get_item(_selected_index as EquipmentComponent.EquipSlot)


func get_detail_text() -> String:
	return detail_text.get_parsed_text()


# --- 화면 구성 ---

func _build_buttons() -> void:
	for child: Node in equip_list.get_children():
		child.queue_free()
	for child: Node in bag_grid.get_children():
		child.queue_free()
	_equip_buttons.clear()
	_bag_buttons.clear()
	for equip_slot: int in SLOT_LABELS.keys():
		var button: Button = _make_button(EQUIP_BUTTON_SIZE)
		button.focus_entered.connect(select.bind(KIND_EQUIP, equip_slot))
		button.pressed.connect(_on_button_pressed.bind(KIND_EQUIP, equip_slot))
		equip_list.add_child(button)
		_equip_buttons[equip_slot] = button
	for i: int in range(player.bag.capacity):
		var button: Button = _make_button(BAG_BUTTON_SIZE)
		button.focus_entered.connect(select.bind(KIND_BAG, i))
		button.pressed.connect(_on_button_pressed.bind(KIND_BAG, i))
		bag_grid.add_child(button)
		_bag_buttons.append(button)


func _make_button(min_size: Vector2) -> Button:
	var button: Button = Button.new()
	button.custom_minimum_size = min_size
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.add_theme_font_size_override("font_size", 14)
	button.mouse_entered.connect(button.grab_focus)
	return button


func _refresh() -> void:
	if player == null:
		return
	for equip_slot: int in _equip_buttons.keys():
		var button: Button = _equip_buttons[equip_slot]
		var item: ItemInstance = player.equipment.get_item(equip_slot as EquipmentComponent.EquipSlot)
		var marker: String = "▶ " if equip_slot == player.equipment.active_weapon else ""
		_style_button(button, "%s%s  %s" % [marker, SLOT_LABELS[equip_slot],
			item.get_display_name() if item != null else "—"], item)
	for i: int in range(_bag_buttons.size()):
		var item: ItemInstance = player.bag.get_item(i)
		_style_button(_bag_buttons[i], item.get_display_name() if item != null else "(빈 칸)", item)
	bag_title.text = "런 가방  %d / %d" % [player.bag.get_count(), player.bag.capacity]
	_refresh_detail()
	_refresh_stats()


func _style_button(button: Button, text: String, item: ItemInstance) -> void:
	button.text = text
	var color: Color = Rarity.get_color(item.rarity) if item != null else COLOR_EMPTY
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		button.add_theme_color_override(state, color if state == "font_color" else color.lightened(0.25))


func _refresh_detail() -> void:
	if player == null or detail_text == null:
		return
	var lines: Array[String] = []
	var item: ItemInstance = get_selected_item()
	if item == null:
		var where: String = String(SLOT_LABELS.get(_selected_index, "")) if _selected_kind == KIND_EQUIP else "가방"
		lines.append(ItemTooltip.dim("%s — 비어 있음" % where))
	else:
		lines.append_array(ItemTooltip.build_info_lines(item))
		if _selected_kind == KIND_BAG:
			var target_slot: EquipmentComponent.EquipSlot = player.equipment.get_target_slot(item)
			lines.append_array(ItemTooltip.build_compare_lines(item, player.equipment.get_item(target_slot)))
			lines.append(ItemTooltip.dim("→ %s 슬롯에 장착" % SLOT_LABELS[target_slot]))
		elif _is_weapon_slot(_selected_index) and _selected_index != player.equipment.active_weapon:
			lines.append(ItemTooltip.warn("보조 무기 — Tab으로 교체하기 전까지 스탯 미적용"))
	detail_text.text = "\n".join(lines)
	_refresh_footer()


func _refresh_stats() -> void:
	var lines: Array[String] = []
	lines.append("[b]캐릭터[/b]")
	lines.append("공격 피해  %d" % player.compute_attack_damage(false, false))
	for stat: String in SUMMARY_STATS:
		lines.append(StatIds.format_total(stat, player.stats.get_stat(stat)))
	stats_text.text = "\n".join(lines)


func _refresh_footer() -> void:
	var accept: String = "장착" if _selected_kind == KIND_BAG else "해제"
	var hint: String = "[Enter/F] %s   [Q] 버리기   [Tab] 무기 교체   [I/Esc] 닫기" % accept
	footer_label.text = hint if _status_text.is_empty() else "%s\n%s" % [_status_text, hint]


func _set_status(text: String) -> void:
	_status_text = text
	_refresh_footer()


func _focus_selected() -> void:
	var button: Button = null
	if _selected_kind == KIND_BAG:
		_selected_index = clampi(_selected_index, 0, _bag_buttons.size() - 1)
		button = _bag_buttons[_selected_index]
	else:
		button = _equip_buttons.get(_selected_index, null) as Button
	if button != null and visible:
		button.grab_focus()
	_refresh_detail()


func _is_weapon_slot(equip_slot: int) -> bool:
	return equip_slot == EquipmentComponent.EquipSlot.WEAPON_1 or equip_slot == EquipmentComponent.EquipSlot.WEAPON_2


func _is_locked(equip_slot: int) -> bool:
	return equip_slot == player.equipment.active_weapon


func _on_button_pressed(kind: StringName, index: int) -> void:
	select(kind, index)
	activate_selected()


func _on_inventory_changed(_slot: int = -1, _item: ItemInstance = null) -> void:
	if visible:
		_refresh()
