class_name AttackInfo
extends RefCounted
## 공격 1회의 정보. 피격자는 receive_hit(info)로 받아 Result를 돌려준다.

## BLOCKED = 가드(홀드)로 막음: 체력 피해 없음, 체간 게이지 누적
enum Result { HIT, PARRIED, EVADED, IGNORED, BLOCKED }

var damage: int = 0
## 넉백 방향 (+1 오른쪽, -1 왼쪽)
var direction: float = 1.0
## 흰색 예고(true) = 패링·가드 가능, 빨간색 예고(false) = 가드 불가, 회피 필수
var parryable: bool = true
var source: Node2D = null


static func create(p_damage: int, p_source: Node2D, p_direction: float, p_parryable: bool) -> AttackInfo:
	var info: AttackInfo = AttackInfo.new()
	info.damage = p_damage
	info.source = p_source
	info.direction = 1.0 if p_direction >= 0.0 else -1.0
	info.parryable = p_parryable
	return info
