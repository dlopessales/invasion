extends CanvasLayer

# ============================================================================
#  INVENTÁRIO EM GRADE — estilo RPG. Apresentação pura: só LÊ o estado e
#  manda comandos. Nenhuma regra de jogo vive aqui.
#
#  Arquivo separado do hud.gd de propósito: aquele já estava grande, e as duas
#  coisas têm ciclos de vida diferentes (o HUD é sempre visível, este abre
#  e fecha).
#
#  Cena: um nó CanvasLayer chamado "InventoryUI" na main.tscn, com este script.
#  Precisa de layer = 2 pra ficar acima do HUD.
#
#  Os quadrados usam a cor do tipo do item. Quando houver arte, troque o
#  ColorRect por TextureRect e nada mais muda.
# ============================================================================

const COLS := 5
const ROWS := 4
const SLOT := 46.0
const GAP := 4.0
const PAD := 12.0

# Mesmas cores dos itens no chão, pra o jogador associar
const ITEM_COLORS := {
	"agua_garrafa": Color(0.30, 0.62, 0.88),
	"agua_lata": Color(0.45, 0.72, 0.90),
	"lata_feijao": Color(0.72, 0.45, 0.25),
	"lata_sardinha": Color(0.60, 0.58, 0.40),
	"barra_cereal": Color(0.85, 0.70, 0.35),
	"refrigerante": Color(0.80, 0.30, 0.35),
	"pilha": Color(0.35, 0.85, 0.55),
	"faca": Color(0.70, 0.72, 0.78),
	"bastao": Color(0.55, 0.40, 0.24),
	"pe_de_cabra": Color(0.80, 0.35, 0.20),
	"machado": Color(0.62, 0.66, 0.72),
}

var _root: Control
var _slots: Array = []          # de Dictionary com os nós de cada slot
var _tooltip: Panel
var _tip_label: Label
var _weight_label: Label
var _hover := -1
var _open := false


func _ready() -> void:
	layer = 2
	_build()
	_root.visible = false


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_root)

	var grid_w: float = COLS * SLOT + (COLS - 1) * GAP
	var grid_h: float = ROWS * SLOT + (ROWS - 1) * GAP

	# painel de fundo, centralizado
	var panel := Panel.new()
	panel.custom_minimum_size = Vector2(grid_w + PAD * 2, grid_h + PAD * 2 + 46)
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -(grid_w + PAD * 2) * 0.5
	panel.offset_top = -(grid_h + PAD * 2 + 46) * 0.5
	panel.offset_right = (grid_w + PAD * 2) * 0.5
	panel.offset_bottom = (grid_h + PAD * 2 + 46) * 0.5

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.94)
	style.border_color = Color(1, 1, 1, 0.12)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", style)
	_root.add_child(panel)

	var title := Label.new()
	title.text = "MOCHILA"
	title.add_theme_font_size_override("font_size", 10)
	title.modulate = Color(1, 1, 1, 0.5)
	title.position = Vector2(PAD, 8)
	panel.add_child(title)

	_weight_label = Label.new()
	_weight_label.add_theme_font_size_override("font_size", 9)
	_weight_label.modulate = Color(1, 1, 1, 0.45)
	_weight_label.position = Vector2(PAD, 22)
	panel.add_child(_weight_label)

	# --- os slots ---
	for i in COLS * ROWS:
		var col: int = i % COLS
		var row: int = i / COLS
		var pos := Vector2(
			PAD + col * (SLOT + GAP),
			PAD + 40 + row * (SLOT + GAP)
		)

		var frame := Panel.new()
		frame.position = pos
		frame.custom_minimum_size = Vector2(SLOT, SLOT)
		frame.size = Vector2(SLOT, SLOT)

		var fstyle := StyleBoxFlat.new()
		fstyle.bg_color = Color(1, 1, 1, 0.05)
		fstyle.border_color = Color(1, 1, 1, 0.10)
		fstyle.set_border_width_all(1)
		fstyle.set_corner_radius_all(3)
		frame.add_theme_stylebox_override("panel", fstyle)
		panel.add_child(frame)

		# o quadrado colorido — vira TextureRect quando houver arte
		var icon := ColorRect.new()
		icon.position = Vector2(6, 6)
		icon.size = Vector2(SLOT - 12, SLOT - 12)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.visible = false
		frame.add_child(icon)

		# marcador de arma equipada
		var eq := ColorRect.new()
		eq.color = Color(1.0, 0.85, 0.30)
		eq.position = Vector2(0, SLOT - 3)
		eq.size = Vector2(SLOT, 3)
		eq.mouse_filter = Control.MOUSE_FILTER_IGNORE
		eq.visible = false
		frame.add_child(eq)

		# número da tecla de atalho (só nos 5 primeiros)
		var num := Label.new()
		num.text = str(i + 1) if i < 5 else ""
		num.add_theme_font_size_override("font_size", 8)
		num.modulate = Color(1, 1, 1, 0.30)
		num.position = Vector2(3, -1)
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(num)

		frame.mouse_entered.connect(_on_slot_enter.bind(i))
		frame.mouse_exited.connect(_on_slot_exit.bind(i))
		frame.gui_input.connect(_on_slot_input.bind(i))

		_slots.append({"frame": frame, "icon": icon, "eq": eq, "style": fstyle})

	var hint := Label.new()
	hint.text = "esquerdo usa/equipa  ·  direito solta  ·  I, Tab ou ESC fecha"
	hint.add_theme_font_size_override("font_size", 8)
	hint.modulate = Color(1, 1, 1, 0.28)
	hint.position = Vector2(PAD, grid_h + PAD + 42)
	panel.add_child(hint)

	_build_tooltip()


func _build_tooltip() -> void:
	_tooltip = Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.03, 0.04, 0.96)
	style.border_color = Color(1, 1, 1, 0.18)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	_tooltip.add_theme_stylebox_override("panel", style)
	_tooltip.custom_minimum_size = Vector2(190, 0)
	_tooltip.visible = false
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_tooltip)

	_tip_label = Label.new()
	_tip_label.add_theme_font_size_override("font_size", 9)
	_tip_label.position = Vector2(7, 5)
	_tooltip.add_child(_tip_label)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return

	# I e Tab alternam
	if event.keycode == KEY_I or event.keycode == KEY_TAB:
		get_viewport().set_input_as_handled()
		_toggle()
		return

	# ESC apenas FECHA — e marca como tratado, senão pode disparar
	# outras ações (ui_cancel) ou fechar o jogo
	if event.keycode == KEY_ESCAPE and _open:
		get_viewport().set_input_as_handled()
		_toggle()


func _toggle() -> void:
	_open = not _open
	_root.visible = _open
	if not _open:
		_tooltip.visible = false
		_hover = -1


func _on_slot_enter(i: int) -> void:
	_hover = i


func _on_slot_exit(i: int) -> void:
	if _hover == i:
		_hover = -1
		_tooltip.visible = false


func _on_slot_input(event: InputEvent, i: int) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return

	var inv = GameServer.state.player.inventory
	if i >= inv.size():
		return

	if event.button_index == MOUSE_BUTTON_LEFT:
		GameServer.submit(Sim.ConsumeCommand.new(i))
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		GameServer.submit(Sim.DropCommand.new(i))


func _process(_delta: float) -> void:
	if not _open:
		return

	var p = GameServer.state.player
	var inv = p.inventory
	var equipped = p.equipped

	_weight_label.text = "%.1f / %.1f kg" % [p.carried_weight(), p.max_carry]

	for i in _slots.size():
		var slot: Dictionary = _slots[i]
		var icon: ColorRect = slot["icon"]
		var eq: ColorRect = slot["eq"]
		var style: StyleBoxFlat = slot["style"]

		if i < inv.size():
			var it = inv[i]
			icon.visible = true
			icon.color = ITEM_COLORS.get(it.kind, Color(0.8, 0.8, 0.8))
			eq.visible = (equipped == it)
			style.bg_color = Color(1, 1, 1, 0.09)
		else:
			icon.visible = false
			eq.visible = false
			style.bg_color = Color(1, 1, 1, 0.04)

		# destaque no slot sob o cursor
		if i == _hover:
			style.border_color = Color(1, 1, 1, 0.45)
		else:
			style.border_color = Color(1, 1, 1, 0.10)

	_update_tooltip(inv, equipped)


func _update_tooltip(inv, equipped) -> void:
	if _hover < 0 or _hover >= inv.size():
		_tooltip.visible = false
		return

	var it = inv[_hover]
	var lines: Array = [it.label]

	if it.is_weapon:
		lines.append("dano %d  ·  alcance %.2fm" % [int(it.damage), it.reach])
		lines.append("apara %d%%  ·  cansaço %.1f" % [int(it.block * 100.0),
			it.fatigue_cost])
		if it.durability > 0:
			lines.append("durabilidade %d" % it.durability)
		if equipped == it:
			lines.append("— empunhada —")
	else:
		if it.hunger_delta < 0.0:
			lines.append("fome %d" % int(it.hunger_delta))
		if it.thirst_delta < 0.0:
			lines.append("sede %d" % int(it.thirst_delta))
		if it.thirst_delta > 0.0:
			lines.append("AUMENTA sede em %d" % int(it.thirst_delta))
		if it.battery_delta > 0.0:
			lines.append("pilha +%d" % int(it.battery_delta))

	lines.append("peso %.2f kg" % it.weight)

	_tip_label.text = "\n".join(lines)
	_tooltip.size = Vector2(190, 14 + lines.size() * 12)

	var slot: Dictionary = _slots[_hover]
	var frame: Panel = slot["frame"]
	_tooltip.visible = true
	_tooltip.global_position = frame.global_position + Vector2(SLOT + 6, 0)
