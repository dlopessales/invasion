extends CanvasLayer

# ============================================================================
#  HUD — apresentação pura. SÓ LÊ o estado, nunca altera nada.
#  Pode ser reescrito inteiro quando a arte chegar, sem tocar no jogo.
#
#  Cena: um nó CanvasLayer chamado "HUD" na main.tscn, com este script.
# ============================================================================

const BAR_W := 130.0
const BAR_H := 8.0
const MARGIN := 12.0

const C_HUNGER  := Color(0.85, 0.55, 0.20)
const C_THIRST  := Color(0.30, 0.62, 0.88)
const C_FATIGUE := Color(0.80, 0.75, 0.30)
const C_HEALTH_OK  := Color(0.35, 0.72, 0.40)
const C_HEALTH_BAD := Color(0.80, 0.25, 0.22)
const C_BATTERY := Color(0.35, 0.85, 0.55)

var _fills := {}
var _values := {}
var _clock: Label
var _status: Label
var _sleep_veil: ColorRect
var _prompt: Label
var _noise: Label
var _danger: Label
var _death_root: Control
var _death_lines: Label
var _death_button: Button
var _death_filled := false
var _vignette_mat: ShaderMaterial
var _hit_pulse := 0.0
var _last_event_id := 0


func _ready() -> void:
	# sobe acima da camada do cone de visão, pra o HUD não ficar embaçado
	layer = 1

	_sleep_veil = ColorRect.new()
	_sleep_veil.color = Color(0, 0, 0, 0.75)
	_sleep_veil.anchor_right = 1.0
	_sleep_veil.anchor_bottom = 1.0
	_sleep_veil.visible = false
	add_child(_sleep_veil)

	_build_needs_panel()
	_build_prompt()
	_build_danger()
	_build_vignette()
	_build_death_screen()


func _build_needs_panel() -> void:
	var panel := ColorRect.new()
	panel.color = Color(0.05, 0.06, 0.08, 0.72)
	panel.position = Vector2(MARGIN, MARGIN)
	panel.size = Vector2(BAR_W + 78, 132)
	add_child(panel)

	var col := VBoxContainer.new()
	col.position = Vector2(MARGIN + 9, MARGIN + 7)
	col.add_theme_constant_override("separation", 2)
	add_child(col)

	_clock = Label.new()
	_clock.add_theme_font_size_override("font_size", 9)
	_clock.modulate = Color(1, 1, 1, 0.75)
	col.add_child(_clock)

	col.add_child(_spacer(4))

	_add_bar(col, "hunger",  "Fome",    C_HUNGER,  -1.0)
	_add_bar(col, "thirst",  "Sede",    C_THIRST,  -1.0)
	_add_bar(col, "fatigue", "Cansaço", C_FATIGUE, Sim.SPRINT_FATIGUE_LIMIT)
	_add_bar(col, "health",  "Vida",    C_HEALTH_OK, -1.0)
	_add_bar(col, "battery", "Pilha",   C_BATTERY, -1.0)

	_noise = Label.new()
	_noise.add_theme_font_size_override("font_size", 8)
	_noise.modulate = Color(1, 1, 1, 0.6)
	col.add_child(_noise)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 9)
	col.add_child(_status)


func _build_prompt() -> void:
	_prompt = Label.new()
	_prompt.add_theme_font_size_override("font_size", 11)
	_prompt.anchor_left = 0.5
	_prompt.anchor_right = 0.5
	_prompt.anchor_top = 1.0
	_prompt.anchor_bottom = 1.0
	_prompt.offset_left = -190
	_prompt.offset_right = 190
	_prompt.offset_top = -44
	_prompt.offset_bottom = -22
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_prompt)


# Aviso de perseguição. Sem áudio ainda, isto é o que impede a morte
# de parecer injusta — o personagem percebe que está sendo caçado.
func _build_danger() -> void:
	_danger = Label.new()
	_danger.add_theme_font_size_override("font_size", 15)
	_danger.anchor_left = 0.5
	_danger.anchor_right = 0.5
	_danger.anchor_top = 0.0
	_danger.anchor_bottom = 0.0
	_danger.offset_left = -200
	_danger.offset_right = 200
	_danger.offset_top = 26
	_danger.offset_bottom = 50
	_danger.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_danger.text = ""
	add_child(_danger)


# PERMADEATH. Recomeçar volta pra CRIAÇÃO DE PERSONAGEM, não pro mesmo
# sobrevivente — é essa a diferença entre "game over" e permadeath.
func _build_death_screen() -> void:
	_death_root = Control.new()
	_death_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death_root.visible = false
	# STOP: bloqueia cliques de chegar no jogo por baixo, e garante que o
	# botão dentro dela receba os eventos
	_death_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_death_root)

	var veil := ColorRect.new()
	veil.color = Color(0.03, 0.015, 0.02, 0.88)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_root.add_child(veil)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_death_root.add_child(center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	center.add_child(box)

	var title := Label.new()
	title.text = "MORREU"
	title.add_theme_font_size_override("font_size", 32)
	title.modulate = C_HEALTH_BAD
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	_death_lines = Label.new()
	_death_lines.add_theme_font_size_override("font_size", 11)
	_death_lines.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_lines.modulate = Color(1, 1, 1, 0.85)
	box.add_child(_death_lines)

	var note := Label.new()
	note.text = "Este sobrevivente não volta."
	note.add_theme_font_size_override("font_size", 10)
	note.modulate = Color(1, 1, 1, 0.4)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(note)

	var btn := Button.new()
	btn.text = "Novo sobrevivente  (Enter)"
	btn.custom_minimum_size = Vector2(210, 32)
	btn.add_theme_font_size_override("font_size", 11)
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.pressed.connect(_on_death_button)
	box.add_child(btn)
	_death_button = btn


# Vinheta vermelha nas bordas: fraca conforme a vida cai, com um pulso a
# cada golpe. Shader criado por código pra não virar mais um arquivo.
func _build_vignette() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float strength = 0.0;
void fragment() {
	vec2 uv = SCREEN_UV - vec2(0.5);
	float d = length(uv) * 1.42;
	float v = smoothstep(0.30, 1.0, d) * strength;
	COLOR = vec4(0.42, 0.02, 0.03, v);
}
"""
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = sh

	var rect := ColorRect.new()
	rect.name = "BloodVignette"
	rect.material = _vignette_mat
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)


func _update_vignette(s, p, delta: float) -> void:
	if _vignette_mat == null:
		return

	# pulso a cada golpe recebido (lê os mesmos eventos que o cliente)
	for e in s.events:
		if e.id <= _last_event_id:
			continue
		_last_event_id = e.id
		if e.type == "hit":
			_hit_pulse = 0.55

	_hit_pulse = maxf(0.0, _hit_pulse - delta * 1.6)

	var base: float = 0.0
	if p.health < 100.0:
		base = (1.0 - p.health / 100.0) * 0.5

	_vignette_mat.set_shader_parameter("strength", clampf(base + _hit_pulse, 0.0, 0.9))


func _on_death_button() -> void:
	_restart()


func _restart() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred("res://main.tscn")


func _input(event: InputEvent) -> void:
	if GameServer.state.player.alive:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER \
				or event.keycode == KEY_SPACE:
			get_viewport().set_input_as_handled()
			_restart()


# Preenche uma vez, no momento da morte: os números ficam congelados.
func _fill_death_text(s, p) -> void:
	var per_day: int = Sim.WorldState.TICKS_PER_DAY
	@warning_ignore("integer_division")
	var days: int = p.death_tick / per_day + 1

	var minutes: int = int(float(p.death_tick % per_day) / float(per_day) * 1440.0)
	@warning_ignore("integer_division")
	var hh: int = minutes / 60
	var mm: int = minutes % 60

	var cause := "de exaustão"
	match p.death_cause:
		"fome": cause = "de fome"
		"sede": cause = "de sede"
		"alien": cause = "para algo na escuridão"
		"queda": cause = "numa queda"

	var lines: Array = [
		"Você morreu %s." % cause,
		"",
		"Sobreviveu %d dia(s) — caiu às %02d:%02d" % [days, hh, mm],
		"Percorreu %d metros" % roundi(p.stat_distance),
		"Consumiu %d item(ns)" % p.stat_items_used,
	]
	_death_lines.text = "\n".join(lines)


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _add_bar(parent: Node, key: String, label_text: String,
		color: Color, marker_at: float) -> void:

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	parent.add_child(row)

	var name_lbl := Label.new()
	name_lbl.text = label_text
	name_lbl.add_theme_font_size_override("font_size", 8)
	name_lbl.custom_minimum_size = Vector2(40, 0)
	row.add_child(name_lbl)

	var track := ColorRect.new()
	track.color = Color(1, 1, 1, 0.10)
	track.custom_minimum_size = Vector2(BAR_W, BAR_H)
	row.add_child(track)

	var fill := ColorRect.new()
	fill.color = color
	fill.position = Vector2.ZERO
	fill.size = Vector2(0, BAR_H)
	track.add_child(fill)
	_fills[key] = fill

	if marker_at >= 0.0:
		var mark := ColorRect.new()
		mark.color = Color(1, 1, 1, 0.55)
		mark.position = Vector2(BAR_W * (marker_at / 100.0) - 0.5, -1.0)
		mark.size = Vector2(1, BAR_H + 2)
		track.add_child(mark)

	var val := Label.new()
	val.add_theme_font_size_override("font_size", 8)
	val.custom_minimum_size = Vector2(20, 0)
	row.add_child(val)
	_values[key] = val


func _process(delta: float) -> void:
	var s = GameServer.state
	var p = s.player

	_set_bar("hunger",  p.hunger)
	_set_bar("thirst",  p.thirst)
	_set_bar("fatigue", p.fatigue)
	_set_bar("health",  p.health)
	_set_bar("battery", p.battery)

	_fills["health"].color = C_HEALTH_BAD.lerp(C_HEALTH_OK, p.health / 100.0)
	_fills["battery"].color = C_BATTERY if p.flashlight_on else C_BATTERY.darkened(0.45)

	var night_tag := "  ·  noite" if s.is_night() else ""
	var floor_tag := ""
	if p.level > 0:
		floor_tag = "  ·  %dº andar" % (p.level + 1)
	elif p.level < 0:
		floor_tag = "  ·  subsolo"
	_clock.text = "Dia %d  —  %s%s%s" % [
		s.day() + 1, _time_of_day(s), night_tag, floor_tag]
	_clock.modulate = Color(0.62, 0.72, 1.0) if s.is_night() else Color(1, 1, 1, 0.75)
	_sleep_veil.visible = p.sleeping

	if not p.alive:
		if not _death_filled:
			_death_filled = true
			_fill_death_text(s, p)
			_death_root.visible = true
			if _death_button != null:
				_death_button.grab_focus()

	_update_vignette(s, p, delta)
	_update_noise(p)
	_update_danger(s, p)
	_update_prompt(s, p)
	_update_status(s, p)


func _update_noise(p) -> void:
	var label := "baixo"
	if p.noise >= Sim.NOISE_SPRINT:
		label = "ALTO"
	elif p.noise >= Sim.NOISE_WALK:
		label = "médio"
	_noise.text = "ruído: %s  (%.0fm)" % [label, p.noise]


func _update_danger(s, p) -> void:
	if not p.alive:
		_danger.text = ""
		return

	var hunting := false
	for a in s.aliens:
		if a.is_hunting():
			hunting = true
			break

	# golpe iminente tem prioridade sobre o aviso de perseguição
	var incoming := false
	for a in s.aliens:
		if a.alive and a.is_winding_up():
			incoming = true
			break

	if incoming:
		_danger.text = "GOLPE VINDO — apare ou recue"
		_danger.modulate = Color(1.0, 0.80, 0.25,
			0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.03))
		return

	if hunting:
		_danger.text = "ALGO ESTÁ TE CAÇANDO"
		_danger.modulate = Color(0.90, 0.22, 0.24, 0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.012))
	else:
		_danger.text = ""


func _update_prompt(s, p) -> void:
	if not p.alive or p.sleeping:
		_prompt.text = ""
		return

	# mesma prioridade do Sim.InteractCommand: porta/janela antes de item
	var oi: int = s.nearest_opening(p.x, p.z, p.level)
	if oi >= 0:
		var o = s.openings[oi]
		var noun: String = "porta" if o.kind == "door" else "janela"
		var verb: String = "fechar" if o.open else "abrir"
		_prompt.text = "E — %s %s" % [verb, noun]
		_prompt.modulate = Color(1, 1, 1, 0.95)
		return

	var idx: int = s.nearest_item(p.x, p.z, p.level)
	if idx >= 0:
		_prompt.text = "E — pegar %s" % s.items[idx].label
		_prompt.modulate = Color(1, 1, 1, 0.95)
	elif not p.inventory.is_empty():
		_prompt.text = "I abre a mochila (%d)" % p.inventory.size()
		_prompt.modulate = Color(1, 1, 1, 0.45)
	else:
		_prompt.text = ""


func _update_status(s, p) -> void:
	if not p.alive:
		_status.text = "MORTO"
		_status.modulate = C_HEALTH_BAD
	elif p.sleeping:
		_status.text = "DORMINDO — R para acordar"
		_status.modulate = Color(0.6, 0.75, 1.0)
	elif p.fatigue >= Sim.SPRINT_FATIGUE_LIMIT:
		_status.text = "EXAUSTO — não consegue correr"
		_status.modulate = C_HEALTH_BAD
	elif p.sitting:
		_status.text = "DESCANSANDO — indefeso"
		_status.modulate = Color(0.55, 0.85, 0.65)
	elif p.airborne():
		_status.text = "NO AR"
		_status.modulate = Color(0.8, 0.9, 1.0)
	elif p.guarding:
		_status.text = "EM GUARDA — protege só a frente"
		_status.modulate = Color(0.60, 0.78, 1.0)
	elif p.fatigue >= Sim.GUARD_FATIGUE_LIMIT:
		_status.text = "EXAUSTO — não consegue erguer a guarda"
		_status.modulate = C_HEALTH_BAD
	elif p.attack_state == "windup":
		_status.text = "GOLPEANDO — comprometido"
		_status.modulate = Color(1.0, 0.85, 0.4)
	elif p.fatigue >= Sim.ATTACK_FATIGUE_LIMIT:
		_status.text = "SEM FORÇA — não consegue golpear"
		_status.modulate = C_HEALTH_BAD
	elif s.lit_by_structure(p.x, p.z, p.level) and s.is_night():
		_status.text = "NA LUZ DA FOGUEIRA — visível de longe"
		_status.modulate = Color(1.0, 0.70, 0.35)
	elif p.flashlight_on and p.battery < Sim.BATTERY_LOW:
		_status.text = "PILHA FRACA — a luz está falhando"
		_status.modulate = C_HEALTH_BAD
	elif p.sprinting:
		_status.text = "CORRENDO — olhando para onde corre"
		_status.modulate = Color(1, 0.85, 0.55)
	else:
		_status.text = p.last_message
		_status.modulate = Color(1, 1, 1, 0.55)


func _set_bar(key: String, value: float) -> void:
	var pct: float = clampf(value / 100.0, 0.0, 1.0)
	_fills[key].size = Vector2(BAR_W * pct, BAR_H)
	_values[key].text = "%d" % roundi(value)


func _time_of_day(s) -> String:
	var per_day: int = Sim.WorldState.TICKS_PER_DAY
	var into: int = s.tick % per_day
	var minutes_total: int = int(float(into) / float(per_day) * 1440.0)
	@warning_ignore("integer_division")
	var h: int = minutes_total / 60
	var m: int = minutes_total % 60
	return "%02d:%02d" % [h, m]
