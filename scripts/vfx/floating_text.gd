class_name FloatingText
extends RefCounted
## 월드 좌표에 떠오르는 텍스트(데미지 숫자, 상태 알림 등).


static func spawn(parent: Node, world_position: Vector2, text: String, color: Color, font_size: int = 20) -> void:
	if parent == null:
		return

	var holder: Node2D = Node2D.new()
	holder.z_index = 20

	var label: Label = Label.new()
	label.text = text
	label.position = Vector2(-60.0, -16.0)
	label.custom_minimum_size = Vector2(120.0, 32.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.1, 1.0))
	label.add_theme_constant_override("outline_size", 6)
	holder.add_child(label)

	parent.add_child(holder)
	holder.global_position = world_position + Vector2(randf_range(-8.0, 8.0), 0.0)
	holder.scale = Vector2(1.35, 1.35)

	var target_pos: Vector2 = holder.global_position + Vector2(randf_range(-14.0, 14.0), -44.0)
	var tween: Tween = holder.create_tween()
	tween.set_parallel(true)
	tween.tween_property(holder, "global_position", target_pos, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(holder, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(holder, "modulate:a", 0.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(holder.queue_free)
