class_name RewardChoicePanel
extends Control
## 보상 n택1 화면 (보물방·보스 상자). 열려 있는 동안 게임을 일시정지한다.
## 카드마다 아이템 정보 + 장착 중인 장비와의 비교를 보여 준다.
## [←/→] 고르기  [Enter/F/클릭] 장착  [G] 가방에 넣기  [Esc] 나중에 (선택지는 그대로 남음)

signal chosen(index: int, item: ItemInstance)
signal closed()

const ACTION_CANCEL: StringName = &"ui_cancel"
const ACTION_INTERACT: StringName = &"interact"
const ACTION_STORE: StringName = &"store_item"
const ACTION_INVENTORY: StringName = &"inventory"

const CARD_SIZE: Vector2 = Vector2(280.0, 300.0)
const FOOTER_HINT: String = "[←/→] 고르기   [Enter/F] 장착   [G] 가방에 넣기   [Esc] 나중에"

var choices: Array[ItemInstance] = []
var loot_manager: LootManager = null

var _buttons: Array[Button] = []
var _details: Array[RichTextLabel] = []
var _selected: int = 0
var _paused_before: bool = false

@onready var title_label: Label = %TitleLabel
@onready var cards: HBoxContainer = %Cards
@onready var footer_label: Label = %FooterLabel


func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS


func is_open() -> bool:
	return visible


func open(items: Array[ItemInstance], title: String) -> bool:
	if visible or items.is_empty():
		return false
	loot_manager = get_tree().get_first_node_in_group(LootManager.GROUP) as LootManager
	if loot_manager == null or loot_manager.player == null or loot_manager.player.is_dead:
		return false
	choices = items
	title_label.text = title
	_build_cards()
	_paused_before = get_tree().paused
	get_tree().paused = true
	visible = true
	_set_status("")
	select(0)
	_buttons[0].grab_focus()
	return true


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = _paused_before
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner != null and is_ancestor_of(focus_owner):
		focus_owner.release_focus()
	closed.emit()


func select(index: int) -> void:
	_selected = clampi(index, 0, choices.size() - 1)


func get_selected() -> int:
	return _selected


## index번 보상을 받는다. equip=false면 가방에 넣기 (가득 차면 실패하고 화면 유지).
func choose(index: int, equip: bool) -> bool:
	if not visible or index < 0 or index >= choices.size():
		return false
	var item: ItemInstance = choices[index]
	if not loot_manager.claim_item(item, equip):
		_set_status("가방이 가득 찼습니다 — 장착하거나 인벤토리를 정리하세요")
		return false
	close()
	chosen.emit(index, item)
	return true


## 열려 있을 때는 GUI 포커스 이동보다 먼저 가로챈다. 다른 창(인벤토리)이 열리지 않도록 그 키도 먹는다.
func _input(event: InputEvent) -> void:
	if not visible or event.is_echo():
		return
	if event.is_action_pressed(ACTION_CANCEL):
		close()
	elif event.is_action_pressed(ACTION_INTERACT):
		choose(_selected, true)
	elif event.is_action_pressed(ACTION_STORE):
		choose(_selected, false)
	elif not event.is_action_pressed(ACTION_INVENTORY):
		return
	get_viewport().set_input_as_handled()


func _build_cards() -> void:
	for child: Node in cards.get_children():
		cards.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_details.clear()
	var player: Player = loot_manager.player
	for i: int in range(choices.size()):
		var item: ItemInstance = choices[i]
		var card: VBoxContainer = VBoxContainer.new()
		card.custom_minimum_size = CARD_SIZE
		card.add_theme_constant_override("separation", 6)

		var button: Button = Button.new()
		button.text = item.get_display_name()
		button.custom_minimum_size = Vector2(CARD_SIZE.x, 36.0)
		button.clip_text = true
		button.add_theme_font_size_override("font_size", 15)
		var color: Color = Rarity.get_color(item.rarity)
		for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			button.add_theme_color_override(state, color if state == "font_color" else color.lightened(0.25))
		button.focus_entered.connect(select.bind(i))
		button.mouse_entered.connect(button.grab_focus)
		button.pressed.connect(_on_card_pressed.bind(i))
		card.add_child(button)

		var detail: RichTextLabel = RichTextLabel.new()
		detail.bbcode_enabled = true
		detail.fit_content = true
		detail.scroll_active = false
		detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
		detail.add_theme_font_size_override("normal_font_size", 13)
		detail.add_theme_font_size_override("bold_font_size", 14)
		var lines: Array[String] = ItemTooltip.build_info_lines(item)
		var target_slot: EquipmentComponent.EquipSlot = player.equipment.get_target_slot(item)
		lines.append_array(ItemTooltip.build_compare_lines(item, player.equipment.get_item(target_slot)))
		detail.text = "\n".join(lines)
		card.add_child(detail)

		cards.add_child(card)
		_buttons.append(button)
		_details.append(detail)


func _set_status(text: String) -> void:
	var bag_text: String = ""
	if loot_manager != null and loot_manager.player != null:
		var bag: RunBagComponent = loot_manager.player.bag
		bag_text = "   (가방 %d/%d)" % [bag.get_count(), bag.capacity]
	footer_label.text = FOOTER_HINT + bag_text if text.is_empty() else "%s\n%s%s" % [text, FOOTER_HINT, bag_text]


func _on_card_pressed(index: int) -> void:
	select(index)
	choose(index, true)
