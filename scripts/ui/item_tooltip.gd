class_name ItemTooltip
extends RefCounted
## 아이템 툴팁(BBCode) 공용 빌더: 바닥 아이템 툴팁과 인벤토리 상세 패널이 같이 쓴다.

const COLOR_UP: String = "#7cfc8a"
const COLOR_DOWN: String = "#ff6b6b"
const COLOR_DIM: String = "#9a9aa8"
const COLOR_WARN: String = "#ffcf5a"


## 아이템 정보 줄 (이름은 등급색, 종류·레벨은 흐리게).
static func build_info_lines(item: ItemInstance) -> Array[String]:
	var lines: Array[String] = []
	var info: Array[String] = item.get_tooltip_lines()
	lines.append("[color=#%s][b]%s[/b][/color]" % [Rarity.get_color(item.rarity).to_html(false), info[0]])
	for i: int in range(1, info.size()):
		lines.append(info[i] if i > 1 else dim(info[i]))
	return lines


## equipped 대신 item을 장착할 때의 변화 줄. equipped가 null이면 "빈 슬롯"과 비교.
static func build_compare_lines(item: ItemInstance, equipped: ItemInstance) -> Array[String]:
	var lines: Array[String] = []
	lines.append(dim("── 장착 시 변화 (%s) ──" % (equipped.get_display_name() if equipped != null else "빈 슬롯")))
	var diffs: Array[Dictionary] = ItemInstance.compare(item, equipped)
	if diffs.is_empty():
		lines.append(dim("변화 없음"))
	for diff: Dictionary in diffs:
		var color: String = COLOR_UP if float(diff["delta"]) > 0.0 else COLOR_DOWN
		lines.append("[color=%s]%s[/color]" % [color, String(diff["text"])])
	return lines


static func dim(text: String) -> String:
	return "[color=%s]%s[/color]" % [COLOR_DIM, text]


static func warn(text: String) -> String:
	return "[color=%s]%s[/color]" % [COLOR_WARN, text]
