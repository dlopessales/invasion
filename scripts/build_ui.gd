extends CanvasLayer

# ============================================================================
#  CONSTRUÇÃO — menu (tecla B) e aviso de receita aprendida.
#  Apresentação pura: só LÊ o estado e manda BuildCommand.
#
#  Cena: um nó CanvasLayer chamado "BuildUI" na main.tscn, com este script.
#  Usa layer = 3 pra ficar acima do HUD (1) e do inventário (2).
#
#  O aviso consome a fila `player.new_recipes` — o servidor enfileira quando
#  uma receita é descoberta, e o cliente mostra. Mesmo padrão dos eventos.
# ============================================================================

const ROW_H := 54.0
const PANEL_W := 340.0

var _root: Control
var _list: VBoxContainer
var _open := false
var _rows: Array = []

# aviso de receita nova
var _toast: Panel
var _toast_title: Label
var _toast_body: Label
var _toast_timer := 0.0
var _progress_root: Control
var _progress_fill: ColorRect
var _progress_label: Label
var _place_hint: Label
const TOAST_TIME := 5.0


func _ready() -> void:
	layer = 3
	_build_menu()
	_build_toast()
	_build_progress()
	_root.visible = false


func _build_menu() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_root)

	var veil := ColorRect.new()
	veil.color = Color(0, 0, 0, 0.45)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(veil)

	var panel := Panel.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -PANEL_W * 0.5
	panel.offset_top = -170
	panel.offset_right = PANEL_W * 0.5
	panel.offset_bottom = 170

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.95)
	style.border_color = Color(1, 1, 1, 0.14)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", style)
	_root.add_child(panel)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)

	var title := Label.new()
	title.text = "CONSTRUÇÃO"
	title.add_theme_font_size_override("font_size", 10)
	title.modulate = Color(1, 1, 1, 0.5)
	col.add_child(title)

	col.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(PANEL_W - 24, 250)
	col.add_child(scroll)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)

	var hint := Label.new()
	hint.text = "constrói à sua frente  ·  B ou ESC fecha"
	hint.add_theme_font_size_override("font_size", 8)
	hint.modulate = Color(1, 1, 1, 0.28)
	col.add_child(hint)


# Barra de progresso da montagem + dica do modo de posicionamento.
# Fica embaixo, no centro, longe do HUD de necessidades.
func _build_progress() -> void:
	_progress_root = Control.new()
	_progress_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_progress_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_root.visible = false
	add_child(_progress_root)

	var panel := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.07, 0.9)
	style.border_color = Color(1, 1, 1, 0.18)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	panel.add_theme_stylebox_override("panel", style)

	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -110
	panel.offset_right = 110
	panel.offset_top = -84
	panel.offset_bottom = -46
	_progress_root.add_child(panel)

	_progress_label = Label.new()
	_progress_label.add_theme_font_size_override("font_size", 9)
	_progress_label.position = Vector2(9, 5)
	panel.add_child(_progress_label)

	var track := ColorRect.new()
	track.color = Color(1, 1, 1, 0.10)
	track.position = Vector2(9, 21)
	track.size = Vector2(202, 7)
	panel.add_child(track)

	_progress_fill = ColorRect.new()
	_progress_fill.color = Color(1.0, 0.78, 0.30)
	_progress_fill.position = Vector2.ZERO
	_progress_fill.size = Vector2(0, 7)
	track.add_child(_progress_fill)

	# dica do modo de posicionamento
	_place_hint = Label.new()
	_place_hint.add_theme_font_size_override("font_size", 11)
	_place_hint.anchor_left = 0.5
	_place_hint.anchor_right = 0.5
	_place_hint.anchor_top = 1.0
	_place_hint.anchor_bottom = 1.0
	_place_hint.offset_left = -200
	_place_hint.offset_right = 200
	_place_hint.offset_top = -112
	_place_hint.offset_bottom = -90
	_place_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place_hint.visible = false
	add_child(_place_hint)


func _build_toast() -> void:
	_toast = Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.09, 0.03, 0.95)
	style.border_color = Color(1.0, 0.80, 0.25, 0.75)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	_toast.add_theme_stylebox_override("panel", style)

	# ancorado à DIREITA, pra não competir com o aviso de perigo no centro
	_toast.anchor_left = 1.0
	_toast.anchor_right = 1.0
	_toast.anchor_top = 0.0
	_toast.anchor_bottom = 0.0
	_toast.offset_left = -318
	_toast.offset_right = -18
	_toast.offset_top = 18
	_toast.offset_bottom = 86
	_toast.visible = false
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 12
	box.offset_top = 8
	box.offset_right = -12
	box.add_theme_constant_override("separation", 3)
	_toast.add_child(box)

	var tag := Label.new()
	tag.text = "RECEITA APRENDIDA"
	tag.add_theme_font_size_override("font_size", 9)
	tag.modulate = Color(1.0, 0.80, 0.25)
	box.add_child(tag)

	_toast_title = Label.new()
	_toast_title.add_theme_font_size_override("font_size", 15)
	box.add_child(_toast_title)

	_toast_body = Label.new()
	_toast_body.add_theme_font_size_override("font_size", 9)
	_toast_body.modulate = Color(1, 1, 1, 0.65)
	_toast_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_toast_body)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return

	if event.keycode == KEY_B:
		get_viewport().set_input_as_handled()
		_toggle()
		return

	if event.keycode == KEY_ESCAPE and _open:
		get_viewport().set_input_as_handled()
		_toggle()
		return

	# ESC fora do menu, em modo de posicionamento: cancela a escolha
	if event.keycode == KEY_ESCAPE:
		var p = GameServer.state.player
		if p.pending_build != "" or p.building():
			get_viewport().set_input_as_handled()
			GameServer.submit(Sim.CancelBuildCommand.new())


func _toggle() -> void:
	_open = not _open
	_root.visible = _open
	if _open:
		_rebuild_list()


# Reconstrói a lista de receitas conhecidas. Chamado ao abrir, não a cada
# frame — a lista só muda quando uma receita é aprendida.
func _rebuild_list() -> void:
	for child in _list.get_children():
		child.queue_free()
	_rows.clear()

	var p = GameServer.state.player

	if p.known_recipes.is_empty():
		var empty := Label.new()
		empty.text = "Nenhuma receita conhecida.\nColete materiais para descobrir."
		empty.add_theme_font_size_override("font_size", 9)
		empty.modulate = Color(1, 1, 1, 0.35)
		_list.add_child(empty)
		return

	for key in p.known_recipes:
		if not Sim.RECIPES.has(key):
			continue
		_add_row(key, Sim.RECIPES[key], p)


func _add_row(key: String, recipe: Dictionary, p) -> void:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(PANEL_W - 40, ROW_H)
	btn.pressed.connect(_on_build.bind(key))
	_list.add_child(btn)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.position = Vector2(8, 6)
	box.add_theme_constant_override("separation", 1)
	btn.add_child(box)

	var name_lbl := Label.new()
	name_lbl.text = recipe["label"]
	name_lbl.add_theme_font_size_override("font_size", 11)
	box.add_child(name_lbl)

	var mats: Array = []
	var ingredients: Dictionary = recipe["ingredients"]
	for ing in ingredients:
		var need: int = int(ingredients[ing])
		var have: int = Sim.count_item(p, ing)
		var label: String = Sim.ITEMS[ing]["label"] if Sim.ITEMS.has(ing) else ing
		mats.append("%s %d/%d" % [label, have, need])

	var mat_lbl := Label.new()
	mat_lbl.text = "  ·  ".join(mats)
	mat_lbl.add_theme_font_size_override("font_size", 8)
	box.add_child(mat_lbl)

	var desc := Label.new()
	desc.text = recipe["desc"]
	desc.add_theme_font_size_override("font_size", 8)
	desc.modulate = Color(1, 1, 1, 0.35)
	box.add_child(desc)

	_rows.append({"key": key, "button": btn, "mats": mat_lbl})


func _on_build(key: String) -> void:
	# NÃO constrói: entra em modo de posicionamento. O menu fecha pra o
	# jogador ver a prévia no cursor.
	GameServer.submit(Sim.SelectBuildCommand.new(key))
	_toggle()


func _process(delta: float) -> void:
	var p = GameServer.state.player

	_consume_new_recipes(p)
	_update_toast(delta)
	_update_progress(p)

	if not _open:
		return

	# atualiza contagem de materiais e habilita/desabilita
	for row in _rows:
		var key: String = row["key"]
		var btn: Button = row["button"]
		var mat_lbl: Label = row["mats"]

		var ok: bool = Sim.can_craft(p, key)
		btn.disabled = not ok
		mat_lbl.modulate = Color(0.55, 0.85, 0.55) if ok else Color(0.90, 0.45, 0.40)

		var mats: Array = []
		var ingredients: Dictionary = Sim.RECIPES[key]["ingredients"]
		for ing in ingredients:
			var need: int = int(ingredients[ing])
			var have: int = Sim.count_item(p, ing)
			var label: String = Sim.ITEMS[ing]["label"] if Sim.ITEMS.has(ing) else ing
			mats.append("%s %d/%d" % [label, have, need])
		mat_lbl.text = "  ·  ".join(mats)


func _update_progress(p) -> void:
	# --- montagem em andamento ---
	if p.building():
		var recipe: Dictionary = Sim.RECIPES.get(p.build_kind, {})
		var label: String = recipe.get("label", p.build_kind)
		_progress_root.visible = true
		_progress_label.text = "montando %s  (mover cancela)" % label
		_progress_fill.size = Vector2(202.0 * p.build_progress(), 7)
	else:
		_progress_root.visible = false

	# --- modo de posicionamento ---
	if p.pending_build != "" and not p.building():
		var r: Dictionary = Sim.RECIPES.get(p.pending_build, {})
		_place_hint.visible = true
		_place_hint.text = "%s — clique para posicionar  ·  direito ou ESC cancela" \
			% r.get("label", p.pending_build)
		_place_hint.modulate = Color(1.0, 0.90, 0.55)
	else:
		_place_hint.visible = false


# Consome a fila que o servidor enfileira ao descobrir uma receita.
func _consume_new_recipes(p) -> void:
	if p.new_recipes.is_empty():
		return

	var key: String = p.new_recipes.pop_front()
	if not Sim.RECIPES.has(key):
		return

	var recipe: Dictionary = Sim.RECIPES[key]
	_toast_title.text = recipe["label"]
	_toast_body.text = "%s\nAperte B para construir." % recipe["desc"]
	_toast_timer = TOAST_TIME
	_toast.visible = true
	if _rows.size() > 0 or _open:
		_rebuild_list()


func _update_toast(delta: float) -> void:
	if _toast_timer <= 0.0:
		return

	_toast_timer -= delta
	if _toast_timer <= 0.0:
		_toast.visible = false
		return

	# pulsa no começo, desvanece no fim
	var alpha := 1.0
	if _toast_timer < 1.0:
		alpha = _toast_timer
	elif _toast_timer > TOAST_TIME - 0.6:
		alpha = 0.4 + 0.6 * abs(sin(Time.get_ticks_msec() * 0.02))
	_toast.modulate = Color(1, 1, 1, alpha)
