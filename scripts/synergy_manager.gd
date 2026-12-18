class_name SynergyManager
extends Node

signal relics_updated(equipped_relics: Array[RelicData], tag_counts: Dictionary)

const RELIC_PATHS: Array[String] = [
	"res://resources/relics/shadow_clone.tres",
	"res://resources/relics/shadow_slash.tres",
	"res://resources/relics/thunder_strike.tres"
]

const ID_SHADOW_CLONE: String = "shadow_clone"
const ID_SHADOW_SLASH: String = "shadow_slash"
const ID_THUNDER_STRIKE: String = "thunder_strike"

const CLONE_DURATION: float = 0.5
const SHADOW_SLASH_RADIUS: float = 115.0
const SHADOW_SLASH_DAMAGE: int = 18
const THUNDER_STRIKE_DAMAGE: int = 15

@export var player_path: NodePath
@export var debug_label_path: NodePath

var available_relics: Array[RelicData] = []
var equipped_relics: Array[RelicData] = []
var tag_counts: Dictionary = {}

var player: Player = null
var debug_label: Label = null


func _ready() -> void:
	for path: String in RELIC_PATHS:
		var relic: RelicData = load(path) as RelicData
		if relic != null:
			available_relics.append(relic)

	if not player_path.is_empty():
		player = get_node_or_null(player_path) as Player
	if player == null and get_parent() != null:
		player = get_parent().get_node_or_null("Player") as Player

	if not debug_label_path.is_empty():
		debug_label = get_node_or_null(debug_label_path) as Label
	if debug_label == null and get_parent() != null:
		debug_label = get_parent().get_node_or_null("HUD/SynergyDebugLabel") as Label

	if player != null:
		if not player.dash_started.is_connected(_on_player_dash_started):
			player.dash_started.connect(_on_player_dash_started)
		if not player.attack_hit.is_connected(_on_player_attack_hit):
			player.attack_hit.connect(_on_player_attack_hit)

	_recalculate_tags()
	_update_debug_ui()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.keycode == KEY_1 or key_event.physical_keycode == KEY_1:
			toggle_relic_by_index(0)
		elif key_event.keycode == KEY_2 or key_event.physical_keycode == KEY_2:
			toggle_relic_by_index(1)
		elif key_event.keycode == KEY_3 or key_event.physical_keycode == KEY_3:
			toggle_relic_by_index(2)


func toggle_relic_by_index(index: int) -> void:
	if index < 0 or index >= available_relics.size():
		return

	var target_relic: RelicData = available_relics[index]
	if target_relic in equipped_relics:
		equipped_relics.erase(target_relic)
	else:
		equipped_relics.append(target_relic)

	_recalculate_tags()
	_update_debug_ui()
	relics_updated.emit(equipped_relics, tag_counts)


func has_relic(relic_id: String) -> bool:
	for relic: RelicData in equipped_relics:
		if relic.id == relic_id:
			return true
	return false


func get_tag_count(tag_name: String) -> int:
	return int(tag_counts.get(tag_name, 0))


func _recalculate_tags() -> void:
	tag_counts.clear()
	for relic: RelicData in equipped_relics:
		for tag: String in relic.tags:
			tag_counts[tag] = int(tag_counts.get(tag, 0)) + 1


func _update_debug_ui() -> void:
	if debug_label == null:
		return

	var slot_texts: Array[String] = []
	for i: int in range(available_relics.size()):
		var relic: RelicData = available_relics[i]
		var is_on: bool = relic in equipped_relics
		var status_str: String = "ON" if is_on else "OFF"
		var tags_str: String = ", ".join(relic.tags)
		slot_texts.append("[%d] %s(%s): %s" % [i + 1, relic.relic_name, tags_str, status_str])

	var active_tags_list: Array[String] = []
	for tag_key: String in tag_counts.keys():
		active_tags_list.append("[%s] x%d" % [tag_key, int(tag_counts[tag_key])])
	var active_tags_str: String = "없음" if active_tags_list.is_empty() else "  ".join(active_tags_list)

	debug_label.text = "유물 토글 (숫자키 1/2/3):  " + "   |   ".join(slot_texts) + "\n활성 시너지 태그:  " + active_tags_str


func _on_player_dash_started(direction: float) -> void:
	if not has_relic(ID_SHADOW_CLONE) or player == null:
		return

	_spawn_shadow_clone(player.global_position, direction)


func _on_player_attack_hit(target: Node2D, _damage: int) -> void:
	# Player melee slash is a [참격] attack
	_trigger_slash_synergy_on_target(target)


func _spawn_shadow_clone(spawn_pos: Vector2, direction: float) -> void:
	var arena: Node = get_parent()
	if arena == null:
		return

	var clone: Node2D = Node2D.new()
	clone.global_position = spawn_pos
	clone.scale = Vector2(direction, 1.0)
	clone.z_index = player.z_index - 1

	var clone_body: Polygon2D = Polygon2D.new()
	clone_body.polygon = player.body_polygon.polygon
	clone_body.color = Color(0.28, 0.12, 0.48, 0.82)
	clone.add_child(clone_body)

	var clone_visor: Polygon2D = Polygon2D.new()
	clone_visor.polygon = player.visor_polygon.polygon
	clone_visor.color = Color(0.75, 0.35, 1.0, 0.9)
	clone.add_child(clone_visor)

	var clone_scarf: Polygon2D = Polygon2D.new()
	clone_scarf.polygon = player.scarf_polygon.polygon
	clone_scarf.color = Color(0.45, 0.18, 0.72, 0.75)
	clone.add_child(clone_scarf)

	arena.add_child(clone)

	var tween: Tween = clone.create_tween()
	tween.tween_property(clone, "modulate:a", 0.35, CLONE_DURATION)
	tween.tween_callback(func() -> void:
		var expire_pos: Vector2 = clone.global_position
		clone.queue_free()
		_on_shadow_clone_expired(expire_pos, direction)
	)


func _on_shadow_clone_expired(clone_pos: Vector2, direction: float) -> void:
	if not has_relic(ID_SHADOW_SLASH):
		return

	_spawn_shadow_slash_vfx(clone_pos)

	if player == null or player.get_world_2d() == null:
		return

	var space_state: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var shape: CircleShape2D = CircleShape2D.new()
	shape.radius = SHADOW_SLASH_RADIUS

	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, clone_pos)
	query.collision_mask = 3

	var results: Array[Dictionary] = space_state.intersect_shape(query, 16)
	var hit_bodies: Array[Node2D] = []

	for result: Dictionary in results:
		var collider: Object = result.get("collider")
		if collider is Node2D and collider != player and not (collider in hit_bodies):
			var enemy: Node2D = collider as Node2D
			if enemy.has_method("take_damage"):
				hit_bodies.append(enemy)
				var kb_dir: float = signf(enemy.global_position.x - clone_pos.x)
				if is_zero_approx(kb_dir):
					kb_dir = direction
				enemy.call("take_damage", SHADOW_SLASH_DAMAGE, kb_dir)
				_trigger_slash_synergy_on_target(enemy)


func _trigger_slash_synergy_on_target(target: Node2D) -> void:
	if not has_relic(ID_THUNDER_STRIKE) or not is_instance_valid(target):
		return

	var strike_pos: Vector2 = target.global_position
	var kb_dir: float = player.facing_direction if player != null else 1.0
	_spawn_thunder_strike_vfx(strike_pos)

	var timer: SceneTreeTimer = get_tree().create_timer(0.05)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(target) and target.has_method("take_damage"):
			target.call("take_damage", THUNDER_STRIKE_DAMAGE, kb_dir)
	)


func _spawn_shadow_slash_vfx(center_pos: Vector2) -> void:
	var arena: Node = get_parent()
	if arena == null:
		return

	var vfx_root: Node2D = Node2D.new()
	vfx_root.global_position = center_pos
	vfx_root.z_index = 12
	arena.add_child(vfx_root)

	var slash_ring: Polygon2D = Polygon2D.new()
	var points: PackedVector2Array = PackedVector2Array()
	var segments: int = 20
	for i: int in range(segments):
		var angle: float = (TAU * float(i)) / float(segments)
		var radius: float = SHADOW_SLASH_RADIUS if i % 2 == 0 else SHADOW_SLASH_RADIUS * 0.72
		points.append(Vector2(cos(angle), sin(angle)) * radius)
	slash_ring.polygon = points
	slash_ring.color = Color(0.68, 0.28, 1.0, 0.78)
	vfx_root.add_child(slash_ring)

	var cross_blade_1: Polygon2D = Polygon2D.new()
	cross_blade_1.polygon = PackedVector2Array([
		Vector2(-SHADOW_SLASH_RADIUS, -6),
		Vector2(0, -14),
		Vector2(SHADOW_SLASH_RADIUS, 6),
		Vector2(0, 14)
	])
	cross_blade_1.color = Color(0.92, 0.75, 1.0, 0.95)
	cross_blade_1.rotation = deg_to_rad(-25.0)
	vfx_root.add_child(cross_blade_1)

	var cross_blade_2: Polygon2D = Polygon2D.new()
	cross_blade_2.polygon = cross_blade_1.polygon
	cross_blade_2.color = Color(0.92, 0.75, 1.0, 0.95)
	cross_blade_2.rotation = deg_to_rad(25.0)
	vfx_root.add_child(cross_blade_2)

	vfx_root.scale = Vector2(0.35, 0.35)
	var tween: Tween = vfx_root.create_tween()
	tween.set_parallel(true)
	tween.tween_property(vfx_root, "scale", Vector2(1.08, 1.08), 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(vfx_root, "rotation", deg_to_rad(40.0), 0.18)
	tween.tween_property(vfx_root, "modulate:a", 0.0, 0.22)
	tween.chain().tween_callback(vfx_root.queue_free)


func _spawn_thunder_strike_vfx(strike_pos: Vector2) -> void:
	var arena: Node = get_parent()
	if arena == null:
		return

	var bolt_root: Node2D = Node2D.new()
	bolt_root.global_position = strike_pos
	bolt_root.z_index = 15
	arena.add_child(bolt_root)

	var bolt: Polygon2D = Polygon2D.new()
	bolt.polygon = PackedVector2Array([
		Vector2(-8, -260),
		Vector2(14, -260),
		Vector2(-2, -140),
		Vector2(18, -140),
		Vector2(-10, -45),
		Vector2(10, -45),
		Vector2(-4, 4),
		Vector2(-18, -55),
		Vector2(2, -55),
		Vector2(-16, -150),
		Vector2(4, -150)
	])
	bolt.color = Color(1.0, 0.95, 0.25, 0.98)
	bolt_root.add_child(bolt)

	var impact_flash: Polygon2D = Polygon2D.new()
	impact_flash.polygon = PackedVector2Array([
		Vector2(-32, 0),
		Vector2(-14, -18),
		Vector2(0, -34),
		Vector2(14, -18),
		Vector2(32, 0),
		Vector2(12, 8),
		Vector2(-12, 8)
	])
	impact_flash.color = Color(1.0, 1.0, 0.65, 0.95)
	bolt_root.add_child(impact_flash)

	var tween: Tween = bolt_root.create_tween()
	tween.set_parallel(true)
	tween.tween_property(bolt_root, "scale:x", 0.2, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(bolt_root, "modulate:a", 0.0, 0.22)
	tween.chain().tween_callback(bolt_root.queue_free)
