extends Control

# ============================================================================
#  CRIAÇÃO DE PERSONAGEM
#  Monta um Sim.SurvivorConfig e entrega pro servidor iniciar o mundo.
#  A UI é construída em código pra evitar montar dezenas de nós na mão.
#
#  Cena: um único nó Control (Layout > Full Rect) com este script,
#  salvo como res://char_creation.tscn
#
#  Repare que esta tela NÃO toca no estado do mundo. Ela monta um config e
#  entrega pro servidor — o mesmo caminho que um segundo jogador vai usar
#  pra entrar no coop.
# ============================================================================

const MAX_TRAITS := 2

# Agrupados por tema, só pra leitura ficar melhor. As chaves têm que existir
# em Sim.TRAITS — os textos e efeitos vêm de lá, não são duplicados aqui.
const GROUPS := [
	{"title": "Corpo", "keys": ["glutao", "metabolismo_lento", "sedento"]},
	{"title": "Movimento", "keys": ["veloz", "resistente", "fumante"]},
	{"title": "Descanso", "keys": ["sono_leve", "pedra"]},
	{"title": "Outros", "keys": ["burro_de_carga", "olhos_de_gato"]},
]

var _name_field: LineEdit
var _selected: Array = []
var _warning: Label
var _trait_buttons := {}
var _start_button: Button


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.045, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# margem + rolagem: com 10 traços a lista não cabe em tela pequena
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)

	var scroll := ScrollContainer.new()
	margin.add_child(scroll)

	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(420, 0)
	root.add_theme_constant_override("separation", 5)
	scroll.add_child(root)

	var title := Label.new()
	title.text = "LAST INVASION"
	title.add_theme_font_size_override("font_size", 24)
	root.add_child(title)

	var sub := Label.new()
	sub.text = "Quem é o sobrevivente?"
	sub.add_theme_font_size_override("font_size", 11)
	sub.modulate = Color(1, 1, 1, 0.6)
	root.add_child(sub)

	root.add_child(HSeparator.new())

	var name_label := Label.new()
	name_label.text = "Nome"
	name_label.add_theme_font_size_override("font_size", 10)
	root.add_child(name_label)

	_name_field = LineEdit.new()
	_name_field.placeholder_text = "Sobrevivente"
	_name_field.custom_minimum_size = Vector2(420, 26)
	root.add_child(_name_field)

	root.add_child(_spacer(6))

	var traits_label := Label.new()
	traits_label.text = "Traços — escolha até %d" % MAX_TRAITS
	traits_label.add_theme_font_size_override("font_size", 10)
	root.add_child(traits_label)

	for group in GROUPS:
		var gl := Label.new()
		gl.text = group["title"]
		gl.add_theme_font_size_override("font_size", 9)
		gl.modulate = Color(1, 1, 1, 0.35)
		root.add_child(gl)

		for key in group["keys"]:
			if not Sim.TRAITS.has(key):
				continue
			var info: Dictionary = Sim.TRAITS[key]
			var btn := CheckBox.new()
			btn.text = "%s — %s" % [info["label"], info["desc"]]
			btn.add_theme_font_size_override("font_size", 10)
			btn.toggled.connect(_on_trait_toggled.bind(key))
			root.add_child(btn)
			_trait_buttons[key] = btn

	_warning = Label.new()
	_warning.add_theme_font_size_override("font_size", 10)
	_warning.modulate = Color(1, 0.45, 0.35)
	_warning.text = ""
	root.add_child(_warning)

	root.add_child(HSeparator.new())

	_start_button = Button.new()
	_start_button.text = "Começar a sobreviver   (Enter)"
	_start_button.custom_minimum_size = Vector2(420, 32)
	_start_button.add_theme_font_size_override("font_size", 12)
	_start_button.pressed.connect(_on_start_pressed)
	root.add_child(_start_button)

	var hint := Label.new()
	hint.text = "WASD move · mouse mira · esquerdo golpeia · direito guarda\n" \
		+ "espaço pula · C senta · E pega · I mochila · B constrói · F lanterna · R dorme"
	hint.add_theme_font_size_override("font_size", 9)
	hint.modulate = Color(1, 1, 1, 0.30)
	root.add_child(hint)

	_start_button.grab_focus()


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _input(event: InputEvent) -> void:
	# Enter começa — mas não se o cursor está no campo de nome
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			if not _name_field.has_focus():
				get_viewport().set_input_as_handled()
				_on_start_pressed()


func _on_trait_toggled(pressed: bool, key: String) -> void:
	if pressed:
		if _selected.size() >= MAX_TRAITS:
			_trait_buttons[key].set_pressed_no_signal(false)
			_warning.text = "Máximo de %d traços." % MAX_TRAITS
			return
		_selected.append(key)
	else:
		_selected.erase(key)
	_warning.text = ""


func _on_start_pressed() -> void:
	var config := Sim.SurvivorConfig.new()

	var typed := _name_field.text.strip_edges()
	if typed != "":
		config.display_name = typed

	config.traits = _selected.duplicate()

	GameServer.start_world(config)
	get_tree().change_scene_to_file.call_deferred("res://main.tscn")
