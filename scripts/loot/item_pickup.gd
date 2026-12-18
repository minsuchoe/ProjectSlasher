class_name ItemPickup
extends Node2D
## 바닥에 떨어진 아이템. 등급색 보석 + (희귀 이상) 빛기둥, 가까이 가면 비교 툴팁을 띄운다.
## 줍기 판정·입력은 LootManager가 담당한다.

const BOB_HEIGHT: float = 3.0
const BOB_SPEED: float = 3.0
const POP_HEIGHT: float = 46.0
const POP_DURATION: float = 0.45
const BEAM_MIN_RARITY: int = Rarity.Tier.RARE
const TOOLTIP_GAP: float = 34.0

var item: ItemInstance = null
var _bob_time: float = 0.0

@onready var visual: Node2D = $Visual
@onready var beam: Polygon2D = $Visual/Beam
@onready var gem: Polygon2D = $Visual/Gem
@onready var name_label: Label = $NameLabel
@onready var tooltip: PanelContainer = $Tooltip
@onready var tooltip_text: RichTextLabel = $Tooltip/Text


func setup(p_item: ItemInstance) -> void:
	item = p_item
	var color: Color = Rarity.get_color(item.rarity)
	gem.color = color
	beam.visible = item.rarity >= BEAM_MIN_RARITY
	beam.color = Color(color, 0.28)
	name_label.text = item.get_display_name()
	name_label.modulate = color
	name_label.visible = true
	tooltip.visible = false


## 떨어질 때 옆으로 튀어 나가는 연출 (offset_x만큼 이동).
func pop(offset_x: float) -> void:
	var start: Vector2 = position
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "position:x", start.x + offset_x, POP_DURATION)
	tween.tween_property(self, "position:y", start.y - POP_HEIGHT, POP_DURATION * 0.4) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.chain().tween_property(self, "position:y", start.y, POP_DURATION * 0.6) \
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func set_focused(focused: bool, lines: Array[String] = []) -> void:
	tooltip.visible = focused
	name_label.visible = not focused
	if focused:
		tooltip_text.text = "\n".join(lines)
		_layout_tooltip.call_deferred()


func _layout_tooltip() -> void:
	tooltip.reset_size()
	tooltip.position = Vector2(-tooltip.size.x * 0.5, -tooltip.size.y - TOOLTIP_GAP)


func _process(delta: float) -> void:
	_bob_time += delta
	visual.position.y = sin(_bob_time * BOB_SPEED) * BOB_HEIGHT
	gem.rotation = sin(_bob_time * BOB_SPEED * 0.5) * 0.25
