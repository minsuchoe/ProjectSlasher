class_name RoomTiles
extends RefCounted
## 방 격자 문자 범례. 초안 생성기·에디터·검증기·빌더가 모두 이 정의를 공유한다.
## 격자는 사람이 텍스트로도 읽고 고칠 수 있도록 한 칸 = 한 글자로 표현한다.

const EMPTY: String = "."
const SOLID: String = "#"
const PLATFORM: String = "="
const RANDOM_SOLID: String = "?"
const DOOR: String = "D"
const PLAYER_SPAWN: String = "P"
const ENEMY: String = "E"
const ENEMY_OPTIONAL: String = "e"
const TREASURE: String = "T"

## 에디터 팔레트 순서 및 표시 정보.
const PALETTE: Array[Dictionary] = [
	{"char": SOLID, "name": "벽/바닥", "color": Color(0.32, 0.36, 0.46)},
	{"char": PLATFORM, "name": "일방향 발판", "color": Color(0.52, 0.65, 0.85)},
	{"char": RANDOM_SOLID, "name": "랜덤 블록(50%)", "color": Color(0.55, 0.45, 0.7)},
	{"char": DOOR, "name": "문(가장자리)", "color": Color(0.95, 0.7, 0.25)},
	{"char": PLAYER_SPAWN, "name": "플레이어 시작", "color": Color(0.2, 0.82, 0.96)},
	{"char": ENEMY, "name": "적(확정)", "color": Color(0.92, 0.3, 0.3)},
	{"char": ENEMY_OPTIONAL, "name": "적(50%)", "color": Color(0.85, 0.5, 0.45)},
	{"char": TREASURE, "name": "보상", "color": Color(1.0, 0.88, 0.3)},
	{"char": EMPTY, "name": "지우개(빈칸)", "color": Color(0.09, 0.1, 0.14)},
]

const VALID_CHARS: String = ".#=?DPEeT"


static func is_valid(c: String) -> bool:
	return c.length() == 1 and VALID_CHARS.contains(c)


static func color_of(c: String) -> Color:
	for entry: Dictionary in PALETTE:
		if entry["char"] == c:
			return entry["color"]
	return Color(1.0, 0.0, 1.0)


static func name_of(c: String) -> String:
	for entry: Dictionary in PALETTE:
		if entry["char"] == c:
			return entry["name"]
	return "알 수 없음"


## 지형으로 취급되는 칸 (마커는 빈 공간 위에 놓인 것으로 본다).
static func is_marker(c: String) -> bool:
	return c == PLAYER_SPAWN or c == ENEMY or c == ENEMY_OPTIONAL or c == TREASURE
