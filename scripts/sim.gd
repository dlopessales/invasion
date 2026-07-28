class_name Sim
extends RefCounted

# ============================================================================
#  A SIMULAÇÃO — só dados e regras. Nada de render, input ou câmera aqui.
#
#  ESCALA DO MUNDO (travado — passar pro artista):
#    1 unidade = 1 metro | sobrevivente adulto = 1.8 unidades de altura
#    modelo olhando pro -Z | origem entre os pés
#
#  MOVIMENTO: o comando só registra INTENÇÃO. Quem move é o step(), todo tick.
#
#  SONO: o Sim só sabe que o sobrevivente dorme. ACELERAR O TEMPO é do servidor.
#
#  CICLO DO DIA: daylight() é DADO DE SIMULAÇÃO (o alien vai usar pra ficar mais
#  agressivo à noite). Como o mundo PARECE de noite é decisão do cliente.
#
#  LANTERNA: ligada/desligada e bateria são simulação (é recurso, e o alien vai
#  enxergar a luz). O facho de luz em si é apresentação.
#
#  NOTA: os métodos de WorldState (blocked, sight, can_see...) NUNCA
#  referenciam "Sim" por nome — evita dependência cíclica no parser do Godot.
#  Os Commands já referenciam ("Sim.can_craft", etc.) e isso sempre funcionou.
#
#  ARQUITETURA: sim.gd guarda os DADOS (WorldState e as classes que ele
#  contém), os Commands e a criação do mundo — é a API pública, referenciada
#  como Sim.X por todo o resto do projeto. O COMPORTAMENTO de cada tick foi
#  extraído pra três arquivos que dependem de Sim (nunca o contrário):
#    - sim_needs.gd   (SimNeeds)  — necessidades, sono, lanterna, sentar,
#                                    pulo, movimento, escada
#    - sim_combat.gd  (SimCombat) — golpe, guarda, resolução de dano,
#                                    montagem de construção (abort_build)
#    - sim_alien.gd   (SimAlien)  — percepção e comportamento do alien
#  step() apenas orquestra a ordem de chamada dessas três.
# ============================================================================


# --- sprint ---
const SPRINT_FATIGUE_COST := 4.0
const SPRINT_FATIGUE_LIMIT := 85.0
const WALK_FATIGUE_COST := 1.6

# --- sono ---
const SLEEP_MIN_FATIGUE := 15.0
const SLEEP_WAKE_NEED := 95.0
const SLEEP_NEED_SCALE := 0.6

# --- lanterna ---
const BATTERY_DRAIN := 0.022     # por tick com a lanterna acesa
const BATTERY_LOW := 15.0        # abaixo disso a luz começa a falhar

# --- ruído do jogador (raio em metros que o alien escuta) ---
const NOISE_SLEEP := 0.6
const NOISE_IDLE := 1.4
const NOISE_WALK := 5.0
const NOISE_SPRINT := 11.5

# --- combate corpo a corpo ---
# O combate é RUIM DE PROPÓSITO. A alma do jogo é vulnerabilidade: se bater
# funcionar bem, o jogo vira ação e o resto dos sistemas perde sentido.
const ATTACK_FATIGUE_LIMIT := 92.0   # acima disso não consegue nem levantar a arma
const ATTACK_ARC := 1.05             # meio-ângulo do golpe (60 graus)
const ATTACK_MOVE_MULT := 0.45       # lentidão durante preparação e recuperação
const STAGGER_TICKS := 13            # tempo que o alien fica cambaleando
const STAGGER_PUSH := 0.55           # metros que ele recua ao ser acertado
const ALIEN_MAX_HEALTH := 60.0

# --- sentar (descanso rápido) ---
# Preenche a lacuna entre "não fazer nada" e dormir: recupera cansaço sem
# acelerar o tempo, então você continua ciente do que acontece em volta.
# Em troca, sentado você não golpeia nem guarda.
const SIT_RECOVERY := 0.10           # por tick — bem menos que dormir
const SIT_HEAL := 0.008              # cura lenta, se bem alimentado
const SIT_NEED_SCALE := 0.8          # metabolismo desacelera um pouco
const SIT_ALERT_RANGE := 7.5         # alien mais perto que isto: levanta
const NOISE_SIT := 0.5               # sentado você é mais silencioso que parado

# --- pulo ---
# Custa cansaço e tem tempo de ar: não é mobilidade grátis. Serve pra
# TRANSPOR obstáculos baixos (janela, cerca, mureta), abrindo atalhos e
# rotas de fuga — não pra escapar pulando por cima de tudo.
const JUMP_TICKS := 6                # ~0.6s no ar
const JUMP_FATIGUE := 5.5
const JUMP_FATIGUE_LIMIT := 90.0
const JUMP_HEIGHT := 0.85            # altura visual do arco, em metros
const JUMP_SPEED_MULT := 1.15        # leve impulso à frente

# --- andares ---
# Já foram DISCRETOS (índice inteiro, teleporte na escada). Agora `level` é só
# o andar mais próximo (filtra parede/item/luz); a altura de verdade é
# `height`, contínua, subindo suavemente ao longo da escada — ver
# WorldState.stair_progress() e SimNeeds.update_vertical().
const FLOOR_HEIGHT := 2.8       # altura visual de um andar

# --- construção ---
const BUILD_REACH := 3.5              # até onde dá pra posicionar
const BUILD_MIN_SELF := 0.9           # não construir em cima dos próprios pés
const BUILD_MIN_SPACING := 1.3        # distância entre construções
const BUILD_FATIGUE_PER_TICK := 0.07  # montar cansa

# --- defesa (botão direito) ---
# Guardar NÃO é gratuito: se fosse, viraria botão de "não morrer" e desfaria
# a vulnerabilidade que sustenta o jogo.
const GUARD_ARC := 1.15              # meio-ângulo protegido (~66 graus)
const GUARD_MOVE_MULT := 0.35        # guardando você se arrasta
const GUARD_FATIGUE_DRAIN := 0.05    # por tick, só de manter a guarda erguida
const GUARD_FATIGUE_LIMIT := 88.0    # acima disso a guarda quebra sozinha
const GUARD_BLOCK_FATIGUE := 4.5     # custo de absorver um golpe
const GUARD_PUSH := 0.75             # empurra o alien: abre o contra-ataque
const GUARD_STAGGER := 8

# --- alien ---
const ALIEN_RADIUS := 0.35
const ALIEN_PATROL_SPEED := 0.07     # 0.7 m/s — vagando
const ALIEN_CHASE_SPEED := 0.175     # 1.75 m/s — mais rápido que você andando,
									 # mais lento que você em sprint
const ALIEN_VISION_DAY := 9.0
const ALIEN_VISION_NIGHT := 13.0
const ALIEN_VISION_HALF_CONE := deg_to_rad(60.0)
const ALIEN_LIGHT_VISION := 24.0     # lanterna acesa: visível de longe e de qualquer ângulo
const ALIEN_MEMORY_TICKS := 70       # 7s perseguindo depois de perder de vista
const ALIEN_ATTACK_RANGE := 0.85
const ALIEN_ATTACK_DAMAGE := 9.0
const ALIEN_ATTACK_WINDUP := 5       # 0.5s de preparação — a janela pra reagir
const ALIEN_ATTACK_RECOVER := 4      # vulnerável depois de errar ou acertar
const ALIEN_ATTACK_COOLDOWN := 9
const ALIEN_WAKE_RANGE := 6.5        # dormir com ele por perto: você acorda

# --- andares (altura contínua) ---
# Tolerância vertical pra visão/ruído/combate "se alcançarem" entre andares.
# Bem menor que FLOOR_HEIGHT (2.8): longe da escada a diferença de altura
# entre andares é sempre 2.8, então esta checagem nunca passa — só no meio
# da escada, onde a altura interpola suavemente, é que ela se torna válida.
const VERTICAL_REACH := 1.6

# --- queda ---
# Só existe uma forma de cair: pular por uma JANELA ABERTA do 2º andar
# (blocked_for_player deixa passar do lado de fora da laje SE estiver no ar
# — fora isso, on_slab() bloqueia sempre, é a mesma regra de "não sai da
# beirada sozinho" de antes). Uma vez fora da laje, cai de verdade: altura
# decresce com aceleração, sem depender de x/z como a escada.
# g real (9.8 m/s²) daria 0.098/tick — jogado, isso ainda parece devagar
# (mundo real não tem "peso de jogo"). Exagerado bem além do real de propósito,
# pra cair ser rápido/brusco na tela: ~2.8m (2º andar) em poucos ticks.
const FALL_GRAVITY := 0.5         # m/tick², acelera a queda
const FALL_SAFE_HEIGHT := 1.0     # cair até aqui não machuca (é ~o pulo)
const FALL_DAMAGE_PER_METER := 18.0


# ----------------------------------------------------------------------------
#  CATÁLOGO DE ITENS
#  hunger/thirst são DELTAS: negativo alivia, positivo agrava.
#  O feijão mata a fome mas dá sede — é isso que faz as necessidades
#  conversarem em vez de serem barras independentes.
# ----------------------------------------------------------------------------
const ITEMS := {
	"agua_garrafa": {
		"label": "Garrafa de água",
		"hunger": 0.0, "thirst": -45.0, "weight": 1.0,
	},
	"agua_lata": {
		"label": "Latinha de água",
		"hunger": 0.0, "thirst": -20.0, "weight": 0.4,
	},
	"lata_feijao": {
		"label": "Lata de feijão",
		"hunger": -50.0, "thirst": 8.0, "weight": 0.8,
	},
	"lata_sardinha": {
		"label": "Lata de sardinha",
		"hunger": -35.0, "thirst": 14.0, "weight": 0.5,
	},
	"barra_cereal": {
		"label": "Barra de cereal",
		"hunger": -18.0, "thirst": 3.0, "weight": 0.15,
	},
	"refrigerante": {
		"label": "Refrigerante",
		"hunger": -8.0, "thirst": -28.0, "weight": 0.9,
	},
	"pilha": {
		"label": "Pilha",
		"hunger": 0.0, "thirst": 0.0, "weight": 0.1, "battery": 55.0,
	},

	# --- materiais de construção ---
	"pedra": {
		"label": "Pedra", "weight": 1.5,
	},
	"madeira": {
		"label": "Pedaço de madeira", "weight": 1.0,
	},

	# --- armas corpo a corpo ---
	# durability = -1 significa infinita (só os punhos)
	"punhos": {
		"label": "Punhos", "weight": 0.0, "weapon": true,
		"damage": 6.0, "reach": 1.00, "windup": 3, "recover": 4,
		"fatigue": 3.5, "durability": -1, "stagger": 6, "block": 0.20,
	},
	"faca": {
		"label": "Faca de cozinha", "weight": 0.3, "weapon": true,
		"damage": 15.0, "reach": 1.00, "windup": 2, "recover": 3,
		"fatigue": 4.0, "durability": 40, "stagger": 5, "block": 0.35,
	},
	"bastao": {
		"label": "Bastão de madeira", "weight": 1.2, "weapon": true,
		"damage": 17.0, "reach": 1.50, "windup": 4, "recover": 6,
		"fatigue": 6.0, "durability": 60, "stagger": 14, "block": 0.70,
	},
	"pe_de_cabra": {
		"label": "Pé de cabra", "weight": 2.0, "weapon": true,
		"damage": 21.0, "reach": 1.30, "windup": 5, "recover": 6,
		"fatigue": 7.0, "durability": 120, "stagger": 12, "block": 0.80,
	},
	"machado": {
		"label": "Machado", "weight": 2.8, "weapon": true,
		"damage": 32.0, "reach": 1.35, "windup": 7, "recover": 9,
		"fatigue": 9.5, "durability": 70, "stagger": 16, "block": 0.45,
	},
}


# ----------------------------------------------------------------------------
#  RECEITAS
#  Aprendidas por DESCOBERTA: quando o jogador já pegou pelo menos uma vez
#  todos os ingredientes, a receita se revela. A progressão vem da exploração,
#  não de uma árvore de tecnologia.
#
#  "ingredients" são chaves de ITEMS com a quantidade necessária.
#  "builds" é a chave em STRUCTURES.
# ----------------------------------------------------------------------------
const RECIPES := {
	"fogueira": {
		"label": "Fogueira",
		"desc": "Ilumina a área ao redor. Mas luz também atrai.",
		"ingredients": {"pedra": 1, "madeira": 1},
		"builds": "fogueira",
	},
}


# Coisas que podem ser construídas no mundo.
const STRUCTURES = {
	"fogueira": {
		"label": "Fogueira",
		"light_range": 7.5,       # raio de iluminação, em metros
		"radius": 0.45,           # colisão
		"build_ticks": 45,        # 4.5s montando
	},
}


class Item:
	var kind := ""
	var label := ""
	var x := 0.0
	var z := 0.0
	var level := 0
	var taken := false
	var weight := 0.5
	var hunger_delta := 0.0
	var thirst_delta := 0.0
	var battery_delta := 0.0

	# --- arma ---
	var is_weapon := false
	var damage := 0.0
	var reach := 1.0
	var windup := 4          # ticks de preparação (compromisso)
	var recover := 5         # ticks de recuperação
	var fatigue_cost := 5.0
	var durability := -1     # -1 = infinita
	var stagger := 10
	var block := 0.0         # 0 = não bloqueia nada, 1 = bloqueia tudo


class Survivor:
	# --- posição e orientação ---
	var x := 0.0
	var z := 0.0
	var level := 0             # andar MAIS PRÓXIMO (só filtra parede/item/luz)
	var height := 0.0          # altura real e contínua — ver WorldState.stair_progress()
	var facing := 0.0

	# --- queda (janela do 2º andar) ---
	var falling := false
	var fall_speed := 0.0      # m/tick, acelera com FALL_GRAVITY
	var fall_from := 0.0       # altura de onde começou, pra calcular o dano
	var knocked_down := false  # caiu no chão machucado; levanta ao tentar andar

	# --- movimento (unidades por tick) ---
	var vx := 0.0
	var vz := 0.0
	var input_x := 0.0
	var input_z := 0.0
	var input_sprint := false
	var sprinting := false

	var max_speed := 0.16
	var sprint_mult := 2.1
	var accel := 0.075
	var decel := 0.095

	# --- pulo ---
	var input_jump := false
	var air_timer := 0         # ticks restantes no ar
	var jump_height := 0.0     # 0..1, o cliente usa pro arco visual

	func airborne() -> bool:
		return air_timer > 0

	# --- sentar ---
	var sitting := false

	# --- sono ---
	var sleeping := false
	var sleep_recovery := 0.35
	var last_message := ""

	# --- lanterna ---
	var has_flashlight := true
	var flashlight_on := false
	var battery := 70.0
	var night_vision := 0.0     # 0 = normal, 1 = enxerga bem no escuro

	# --- combate / mira ---
	# aim é ESTADO, não pulso: persiste entre ticks. O cliente atualiza quando
	# o mouse move o suficiente (quantizado, pra não virar tráfego contínuo).
	var aim := 0.0
	var equipped = null        # Item equipado, ou null (usa os punhos)
	var fists = null           # Item "punhos", criado na criação do mundo
	var input_attack := false  # intenção deste tick
	var input_guard := false   # intenção deste tick (botão segurado)
	var guarding := false      # resultado real
	var attack_state := ""     # "" | windup | recover
	var attack_timer := 0

	func weapon():
		return equipped if equipped != null else fists

	# --- conhecimento ---
	# tudo que ele JÁ PEGOU pelo menos uma vez (chaves de ITEMS)
	var seen_items: Dictionary = {}
	# receitas já descobertas (chaves de RECIPES)
	var known_recipes: Dictionary = {}
	# fila de receitas recém-aprendidas, pro cliente mostrar o aviso
	var new_recipes: Array = []

	# --- construção ---
	# pending_build mora no Sim (e não no cliente) pra que o menu e a cena 3D
	# não precisem se conhecer. No coop, cada jogador tem o seu.
	var pending_build := ""    # receita escolhida, aguardando posicionamento
	var build_kind := ""       # montagem em andamento
	var build_x := 0.0
	var build_z := 0.0
	var build_ticks := 0
	var build_total := 0
	var build_level := 0

	func building() -> bool:
		return build_kind != ""

	func build_progress() -> float:
		if build_total <= 0:
			return 0.0
		return 1.0 - float(build_ticks) / float(build_total)

	# --- inventário ---
	var inventory: Array = []
	var max_carry := 6.0

	# --- necessidades ---
	var hunger := 0.0
	var thirst := 0.0
	var fatigue := 0.0
	var health := 100.0
	var alive := true

	var hunger_rate := 0.02
	var thirst_rate := 0.03
	var fatigue_rate := 0.015

	# quanto barulho está fazendo agora (raio em metros). Só leitura.
	var noise := 1.4

	# --- registro da run, pra tela de morte ---
	var damage_source := ""     # o que está machucando agora
	var death_cause := ""       # o que matou (congelado na morte)
	var death_tick := 0
	var stat_distance := 0.0    # metros percorridos
	var stat_items_used := 0

	func carried_weight() -> float:
		var total := 0.0
		for it in inventory:
			total += it.weight
		return total


class Alien:
	var x := 0.0
	var z := 0.0
	var level := 0             # andar MAIS PRÓXIMO (ver WorldState.stair_progress)
	var height := 0.0          # altura real e contínua — igual ao Survivor
	var facing := 0.0

	# posição no tick anterior — o cliente interpola com isto
	var prev_x := 0.0
	var prev_z := 0.0
	var prev_height := 0.0

	var alive := true
	var health := 60.0
	var stagger := 0           # ticks cambaleando: não anda nem ataca

	var state := "patrol"      # patrol | chase
	var patrol: Array = []     # de Vector2
	var patrol_index := 0

	var target_x := 0.0
	var target_z := 0.0
	var memory := 0            # ticks restantes perseguindo sem perceber
	var attack_cd := 0

	# máquina de estados do golpe, igual à do jogador
	var attack_state := ""     # "" | windup | recover
	var attack_timer := 0

	func is_winding_up() -> bool:
		return attack_state == "windup"

	func is_hunting() -> bool:
		return state == "chase"


# ----------------------------------------------------------------------------
#  EVENTOS — coisas que ACONTECERAM neste tick. O estado diz como o mundo ESTÁ;
#  os eventos dizem o que MUDOU. O cliente consome pra tocar efeitos (sangue,
#  som, tremor de tela) sem precisar adivinhar comparando estado entre frames.
#
#  É a forma que netcode usa: no coop, todos os clientes recebem os mesmos
#  eventos e portanto veem o mesmo sangue no mesmo lugar.
# ----------------------------------------------------------------------------
class Event:
	var id := 0
	var type := ""        # hit | death
	var x := 0.0
	var z := 0.0
	var amount := 0.0


# Árvore. O TRONCO bloqueia movimento e LINHA DE VISÃO — é isso que dá
# propósito à floresta: esconder-se. Vale nos dois sentidos, o alien também
# deixa de te ver. A copa é só visual.
#
# NÃO chamar de "Tree": é classe nativa do Godot (o controle de UI) e o nome
# está reservado.
class Foliage:
	var x := 0.0
	var z := 0.0
	var radius := 0.27      # tronco: colisão e oclusão
	var height := 3.8
	var canopy := 1.5
	var variant := 0


# Construção colocada no mundo. Mora no estado porque é jogabilidade:
# ilumina, ocupa espaço, e o alien vai reagir à luz.
class Structure:
	var kind := ""
	var label := ""
	var x := 0.0
	var z := 0.0
	var level := 0
	var light_range := 0.0
	var radius := 0.4
	var lit := true


class Wall:
	var x: float
	var z: float
	var w: float
	var d: float
	var low := false      # obstáculo baixo: pode ser transposto pulando
	var level := 0

	func _init(p_x: float, p_z: float, p_w: float, p_d: float,
			p_low: bool = false, p_level: int = 0) -> void:
		x = p_x
		z = p_z
		w = p_w
		d = p_d
		low = p_low
		level = p_level


# Porta ou janela: geometria igual a uma Wall, mas ALTERNÁVEL. Fechada,
# bloqueia movimento e linha de visão/som exatamente como uma parede de
# verdade; aberta, some por completo — sem meio-termo (nada de "vidro
# transparente que bloqueia visão", ficaria confuso). É por isso que dá pra
# usar como abrigo: fechar uma porta atrás de si barra o alien de verdade.
class Opening:
	var kind := "door"       # "door" | "window" — só muda a aparência
	var x: float
	var z: float
	var w: float
	var d: float
	var level := 0
	var open := false

	func _init(p_x: float, p_z: float, p_w: float, p_d: float,
			p_kind: String = "door", p_open: bool = false,
			p_level: int = 0) -> void:
		x = p_x
		z = p_z
		w = p_w
		d = p_d
		kind = p_kind
		open = p_open
		level = p_level


# Piso de um andar. O térreo usa o Ground da cena; os andares acima precisam
# de laje, senão dá pra ver o vácuo por baixo.
class Slab:
	var x: float
	var z: float
	var w: float
	var d: float
	var level: int

	func _init(p_x: float, p_z: float, p_w: float, p_d: float,
			p_level: int) -> void:
		x = p_x
		z = p_z
		w = p_w
		d = p_d
		level = p_level


class WorldState:
	const TICKS_PER_DAY := 6000
	const PLAYER_RADIUS := 0.30
	const REACH := 1.10
	const DOOR_REACH := 1.6

	# Geometria física da escada, DUPLICADA de Sim.STAIR_X/Z/W/D — métodos de
	# WorldState nunca referenciam "Sim" por nome (ver nota no topo do
	# arquivo), então stair_progress() não pode ler as constantes de fora.
	# Se a escada mudar de lugar, mudar as duas.
	const STAIR_X := -4.7
	const STAIR_Z := 0.0
	const STAIR_W := 1.1
	const STAIR_D := 4.0

	const BASEMENT_STAIR_X := 1.0
	const BASEMENT_STAIR_Z := 0.5
	const BASEMENT_STAIR_W := 1.1
	const BASEMENT_STAIR_D := 3.0

	# --- campo de visão do JOGADOR ---
	# Estava no cliente enquanto era só efeito visual. Virou JOGABILIDADE
	# quando passou a decidir coisas (mira, alcance do golpe), então mudou de
	# lado. O cliente agora consulta estas funções em vez de ter cópia.
	const SIGHT_RANGE_DAY := 20.0
	const SIGHT_HALF_CONE_DAY := 0.9599        # 55 graus
	const SIGHT_RANGE_NIGHT := 5.0
	const SIGHT_HALF_CONE_NIGHT := 0.7854      # 45 graus
	const SIGHT_RANGE_FLASH := 15.0
	const SIGHT_HALF_CONE_FLASH := 0.5236      # 30 graus
	const SIGHT_NIGHT_VISION_RANGE := 12.0
	const SIGHT_PERIPHERAL := 2.2



	var tick := 0
	var player := Survivor.new()
	var walls: Array = []
	var slabs: Array = []
	var openings: Array = []
	var items: Array = []
	var aliens: Array = []
	var trees: Array = []
	var structures: Array = []
	var events: Array = []
	var event_seq := 0

	# Registra um evento. Mantém só os últimos 40: o cliente lê a cada frame,
	# então não precisa de histórico longo.
	func push_event(type: String, x: float, z: float, amount: float) -> void:
		event_seq += 1
		var e := Event.new()
		e.id = event_seq
		e.type = type
		e.x = x
		e.z = z
		e.amount = amount
		events.append(e)
		if events.size() > 40:
			events = events.slice(events.size() - 40)

	@warning_ignore("integer_division")
	func day() -> int:
		return tick / TICKS_PER_DAY

	# Hora do dia em decimal (0.0 a 24.0)
	func hour() -> float:
		return float(tick % TICKS_PER_DAY) / float(TICKS_PER_DAY) * 24.0

	# Quanta luz natural existe: 0 = noite fechada, 1 = pleno dia.
	# É DADO DE SIMULAÇÃO: o alien vai usar isto pra decidir comportamento.
	func daylight() -> float:
		var h := hour()
		if h < 5.0:
			return 0.0
		if h < 7.0:
			return (h - 5.0) / 2.0        # amanhecer
		if h < 18.0:
			return 1.0
		if h < 20.0:
			return 1.0 - (h - 18.0) / 2.0 # poente
		return 0.0

	func is_night() -> bool:
		return daylight() < 0.25

	func blocked(px: float, pz: float, level: int = 0) -> bool:
		return blocked_r(px, pz, PLAYER_RADIUS, level)

	# Corrimão da escada: barra os dois lados ao longo de toda a corrida, pra
	# só dar pra entrar/sair pelas pontas (primeiro e último degrau) — nunca
	# pelo lado. É o que impede "pular" pro andar de cima entrando de
	# qualquer altura. Independe de `level`: a escada é uma estrutura só,
	# física, que atravessa os dois andares.
	const STAIR_RAIL_THICKNESS := 0.15

	# Extraído pra ser reaproveitado pelas DUAS escadas (subida e a do
	# subsolo) — mesma regra física, geometria diferente.
	func _rail_blocked_in(px: float, pz: float, r: float,
			sx: float, sz: float, sw: float, sd: float) -> bool:
		if pz < sz or pz > sz + sd:
			return false
		for rx in [sx - STAIR_RAIL_THICKNESS, sx + sw]:
			var cx: float = clampf(px, rx, rx + STAIR_RAIL_THICKNESS)
			var cz: float = clampf(pz, sz, sz + sd)
			var ddx: float = px - cx
			var ddz: float = pz - cz
			if ddx * ddx + ddz * ddz < r * r:
				return true
		return false

	func _stair_rail_blocked(px: float, pz: float, r: float) -> bool:
		return _rail_blocked_in(px, pz, r, STAIR_X, STAIR_Z, STAIR_W, STAIR_D) \
			or _rail_blocked_in(px, pz, r, BASEMENT_STAIR_X, BASEMENT_STAIR_Z,
				BASEMENT_STAIR_W, BASEMENT_STAIR_D)

	# No ar, obstáculos BAIXOS não bloqueiam — é isso que transforma o pulo
	# em atalho em vez de mobilidade genérica.
	func blocked_for_player(px: float, pz: float, airborne: bool,
			level: int = 0) -> bool:
		if _stair_rail_blocked(px, pz, PLAYER_RADIUS):
			return true

		# árvores existem só no térreo, e não se pulam
		if level == 0:
			for t in trees:
				var tdx: float = px - t.x
				var tdz: float = pz - t.z
				var rr: float = PLAYER_RADIUS + t.radius
				if tdx * tdx + tdz * tdz < rr * rr:
					return true

		# Fora da laje de um andar de cima não dá pra andar — EXCETO no ar:
		# é assim que dá pra pular por uma janela aberta e cair de verdade
		# (ver SimNeeds.update_vertical, que detecta "fora da laje" e liga
		# p.falling). De pé, a beirada continua intransponível como sempre.
		if level > 0 and not on_slab(px, pz, level) and not airborne:
			return true

		for wall in walls:
			if wall.level != level:
				continue
			if airborne and wall.low:
				continue
			var cx: float = clampf(px, wall.x, wall.x + wall.w)
			var cz: float = clampf(pz, wall.z, wall.z + wall.d)
			var ddx: float = px - cx
			var ddz: float = pz - cz
			if ddx * ddx + ddz * ddz < PLAYER_RADIUS * PLAYER_RADIUS:
				return true

		# porta/janela FECHADA bloqueia igual a uma parede; aberta, some
		for o in openings:
			if o.open or o.level != level:
				continue
			var ocx: float = clampf(px, o.x, o.x + o.w)
			var ocz: float = clampf(pz, o.z, o.z + o.d)
			var oddx: float = px - ocx
			var oddz: float = pz - ocz
			if oddx * oddx + oddz * oddz < PLAYER_RADIUS * PLAYER_RADIUS:
				return true
		return false

	func blocked_r(px: float, pz: float, r: float, level: int = 0) -> bool:
		if _stair_rail_blocked(px, pz, r):
			return true

		if level == 0:
			for t in trees:
				var ddx: float = px - t.x
				var ddz: float = pz - t.z
				var rr: float = r + t.radius
				if ddx * ddx + ddz * ddz < rr * rr:
					return true

		if level > 0 and not on_slab(px, pz, level):
			return true

		for wall in walls:
			if wall.level != level:
				continue
			var cx: float = clampf(px, wall.x, wall.x + wall.w)
			var cz: float = clampf(pz, wall.z, wall.z + wall.d)
			var ddx: float = px - cx
			var ddz: float = pz - cz
			if ddx * ddx + ddz * ddz < r * r:
				return true

		for o in openings:
			if o.open or o.level != level:
				continue
			var ocx: float = clampf(px, o.x, o.x + o.w)
			var ocz: float = clampf(pz, o.z, o.z + o.d)
			var oddx: float = px - ocx
			var oddz: float = pz - ocz
			if oddx * oddx + oddz * oddz < r * r:
				return true
		return false

	# Existe piso neste ponto, neste andar? Fora da laje não se anda —
	# exceto no vão da escada, que É piso (a rampa), só que sem Slab próprio.
	func on_slab(px: float, pz: float, level: int) -> bool:
		if level <= 0:
			return true
		if stair_progress(px, pz) >= 0.0:
			return true
		for sl in slabs:
			if sl.level != level:
				continue
			if px >= sl.x and px <= sl.x + sl.w \
					and pz >= sl.z and pz <= sl.z + sl.d:
				return true
		return false

	# 0.0..1.0 conforme a posição avança ao longo da escada (norte->sul),
	# ou -1.0 se (px, pz) está fora do retângulo físico dela. É a fonte de
	# verdade da altura contínua: SimNeeds.update_vertical usa isto pra
	# levantar o jogador/alien suavemente em vez de teleportar por andar.
	func stair_progress(px: float, pz: float) -> float:
		if px < STAIR_X or px > STAIR_X + STAIR_W:
			return -1.0
		if pz < STAIR_Z or pz > STAIR_Z + STAIR_D:
			return -1.0
		return clampf((pz - STAIR_Z) / STAIR_D, 0.0, 1.0)

	# Mesma ideia, pra escada de DESCIDA ao subsolo: 0.0 no térreo, 1.0 no
	# fundo. SimNeeds.update_vertical usa o sinal (negativo) pra saber que é
	# descida, não subida.
	func basement_stair_progress(px: float, pz: float) -> float:
		if px < BASEMENT_STAIR_X or px > BASEMENT_STAIR_X + BASEMENT_STAIR_W:
			return -1.0
		if pz < BASEMENT_STAIR_Z or pz > BASEMENT_STAIR_Z + BASEMENT_STAIR_D:
			return -1.0
		return clampf((pz - BASEMENT_STAIR_Z) / BASEMENT_STAIR_D, 0.0, 1.0)

	func seg_hits_circle(x1: float, z1: float, x2: float, z2: float,
			cx: float, cz: float, r: float) -> bool:
		var dx: float = x2 - x1
		var dz: float = z2 - z1
		var len2: float = dx * dx + dz * dz

		var t := 0.0
		if len2 > 0.000001:
			t = clampf(((cx - x1) * dx + (cz - z1) * dz) / len2, 0.0, 1.0)

		var px: float = x1 + dx * t - cx
		var pz: float = z1 + dz * t - cz
		return px * px + pz * pz < r * r

	# Existe obstáculo entre os dois pontos? É isto que faz se esconder
	# funcionar — para o jogador E para o alien.
	# Método dos slabs para paredes, círculo para troncos.
	# Segmento contra caixa alinhada aos eixos (método dos slabs). Extraído
	# pra ser reaproveitado tanto por paredes quanto por portas/janelas
	# fechadas — mesma geometria, mesmo teste.
	func _seg_hits_box(x1: float, z1: float, dx: float, dz: float,
			minx: float, maxx: float, minz: float, maxz: float) -> bool:
		var t0 := 0.0
		var t1 := 1.0

		if absf(dx) < 0.00001:
			if x1 < minx or x1 > maxx:
				return false
		else:
			var ta: float = (minx - x1) / dx
			var tb: float = (maxx - x1) / dx
			t0 = maxf(t0, minf(ta, tb))
			t1 = minf(t1, maxf(ta, tb))
			if t0 > t1:
				return false

		if absf(dz) < 0.00001:
			if z1 < minz or z1 > maxz:
				return false
		else:
			var ta2: float = (minz - z1) / dz
			var tb2: float = (maxz - z1) / dz
			t0 = maxf(t0, minf(ta2, tb2))
			t1 = minf(t1, maxf(ta2, tb2))
			if t0 > t1:
				return false

		return true

	func line_blocked(x1: float, z1: float, x2: float, z2: float,
			level: int = 0) -> bool:
		if level == 0:
			for t in trees:
				if seg_hits_circle(x1, z1, x2, z2, t.x, t.z, t.radius):
					return true

		var dx := x2 - x1
		var dz := z2 - z1

		for wall in walls:
			# obstáculo BAIXO (parapeito, mureta) não esconde de quem olha por
			# cima — só barra andar. Sem isto, o parapeito da janela cegaria
			# a visão pra sempre, com a folha aberta ou não.
			if wall.low or wall.level != level:
				continue
			if _seg_hits_box(x1, z1, dx, dz, wall.x, wall.x + wall.w,
					wall.z, wall.z + wall.d):
				return true

		# porta/janela FECHADA bloqueia a visão/som igual a uma parede
		for o in openings:
			if o.open or o.level != level:
				continue
			if _seg_hits_box(x1, z1, dx, dz, o.x, o.x + o.w,
					o.z, o.z + o.d):
				return true

		return false

	# Alcance e abertura atuais da visão do jogador: Vector2(alcance, meio-ângulo).
	# Travar num alvo ESTREITA o cone — você foca nele e perde o entorno.
	func sight(p) -> Vector2:
		var night_range: float = SIGHT_RANGE_FLASH
		var night_half: float = SIGHT_HALF_CONE_FLASH
		if not p.flashlight_on:
			night_range = lerpf(SIGHT_RANGE_NIGHT, SIGHT_NIGHT_VISION_RANGE,
				p.night_vision)
			night_half = SIGHT_HALF_CONE_NIGHT

			# perto de uma fogueira você enxerga em volta sem gastar pilha
			if lit_by_structure(p.x, p.z, p.level):
				night_range = maxf(night_range, 9.0)
				night_half = maxf(night_half, SIGHT_HALF_CONE_DAY)

		var d: float = clampf(daylight(), 0.0, 1.0)
		return Vector2(
			lerpf(night_range, SIGHT_RANGE_DAY, d),
			lerpf(night_half, SIGHT_HALF_CONE_DAY, d)
		)

	# O jogador enxerga este ponto? Cone à frente + linha de visão livre.
	func can_see(p, tx: float, tz: float) -> bool:
		var ddx: float = tx - p.x
		var ddz: float = tz - p.z
		var dist: float = sqrt(ddx * ddx + ddz * ddz)

		if line_blocked(p.x, p.z, tx, tz, p.level):
			return false

		# periférica: o que está encostado em você, você percebe
		if dist <= SIGHT_PERIPHERAL:
			return true

		var sg: Vector2 = sight(p)
		if dist > sg.x:
			return false

		var to_target: float = atan2(-ddx, -ddz)
		return absf(angle_difference(p.facing, to_target)) <= sg.y

	# Está dentro do alcance de luz de alguma construção acesa?
	# O alien usa isto: fogueira ilumina, mas te entrega.
	func lit_by_structure(px: float, pz: float, level: int = 0) -> bool:
		for st in structures:
			if not st.lit or st.light_range <= 0.0:
				continue
			if st.level != level:
				continue
			var ddx: float = st.x - px
			var ddz: float = st.z - pz
			if ddx * ddx + ddz * ddz <= st.light_range * st.light_range:
				return true
		return false

	func nearest_item(px: float, pz: float, level: int = 0) -> int:
		var best := -1
		var best_dist := REACH * REACH
		for i in items.size():
			var it = items[i]
			if it.taken or it.level != level:
				continue
			var ddx: float = it.x - px
			var ddz: float = it.z - pz
			var d2: float = ddx * ddx + ddz * ddz
			if d2 <= best_dist:
				best_dist = d2
				best = i
		return best

	# Porta/janela ao alcance de "E". Mesma lógica de nearest_item — ponto
	# mais próximo do RETÂNGULO (clamp), não do centro, senão uma porta larga
	# só responderia bem parado exatamente no meio dela.
	func nearest_opening(px: float, pz: float, level: int = 0) -> int:
		var best := -1
		var best_dist := DOOR_REACH * DOOR_REACH
		for i in openings.size():
			var o = openings[i]
			if o.level != level:
				continue
			var cx: float = clampf(px, o.x, o.x + o.w)
			var cz: float = clampf(pz, o.z, o.z + o.d)
			var ddx: float = px - cx
			var ddz: float = pz - cz
			var d2: float = ddx * ddx + ddz * ddz
			if d2 <= best_dist:
				best_dist = d2
				best = i
		return best


# ----------------------------------------------------------------------------
#  COMANDOS — a única porta pra alterar o estado.
# ----------------------------------------------------------------------------
class MoveCommand:
	var dx: float
	var dz: float
	var sprint: bool

	func _init(p_dx: float, p_dz: float, p_sprint: bool = false) -> void:
		dx = p_dx
		dz = p_dz
		sprint = p_sprint

	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping:
			return

		# andar levanta na hora — diferente do sono, que precisa da tecla
		if p.sitting:
			p.sitting = false
			p.last_message = "levantou"

		# idem pra quem caiu machucado: só levanta quando tenta andar de novo
		if p.knocked_down:
			p.knocked_down = false
			p.last_message = "levantou"

		p.input_x = dx
		p.input_z = dz
		p.input_sprint = sprint


class ToggleSleepCommand:
	func apply(s) -> void:
		var p = s.player
		if not p.alive:
			return

		if p.sleeping:
			p.sleeping = false
			p.last_message = "acordou"
			return

		if p.fatigue < 15.0:
			p.last_message = "não está com sono"
			return

		p.vx = 0.0
		p.vz = 0.0
		p.sitting = false
		p.sleeping = true
		p.last_message = "dormindo"


class ToggleFlashlightCommand:
	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping:
			return

		if not p.has_flashlight:
			p.last_message = "sem lanterna"
			return

		if not p.flashlight_on and p.battery <= 0.0:
			p.last_message = "pilha descarregada"
			return

		p.flashlight_on = not p.flashlight_on
		p.last_message = "lanterna acesa" if p.flashlight_on else "lanterna apagada"


# Só REGISTRA INTENÇÃO, igual ao movimento. Quem resolve o golpe é o step(),
# o que mantém o padrão e evita a classe interna precisar de constantes de fora.
class AttackCommand:
	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping:
			return
		p.input_attack = true


# Escolhe uma receita e entra em MODO DE POSICIONAMENTO. Não constrói nada:
# só liga a prévia. Passar "" cancela.
class SelectBuildCommand:
	var key: String

	func _init(p_key: String) -> void:
		key = p_key

	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping:
			return

		if key == "":
			p.pending_build = ""
			return

		if not Sim.can_craft(p, key):
			p.last_message = "faltam materiais"
			return

		p.pending_build = key
		p.last_message = "escolha onde construir"


# Planta no chão e COMEÇA a montagem. Os materiais são consumidos agora;
# cancelar devolve.
class StartBuildCommand:
	var key: String
	var x: float
	var z: float

	func _init(p_key: String, p_x: float, p_z: float) -> void:
		key = p_key
		x = p_x
		z = p_z

	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping or p.building():
			return

		if not Sim.can_craft(p, key):
			p.last_message = "faltam materiais"
			return

		var recipe: Dictionary = Sim.RECIPES[key]
		var struct_kind: String = recipe["builds"]

		if not Sim.can_place(s, p, struct_kind, x, z):
			p.last_message = "não dá para construir aí"
			return

		# consome os materiais
		var ingredients: Dictionary = recipe["ingredients"]
		for ing in ingredients:
			var needed: int = int(ingredients[ing])
			var i := 0
			while i < p.inventory.size() and needed > 0:
				if p.inventory[i].kind == ing:
					p.inventory.remove_at(i)
					needed -= 1
				else:
					i += 1

		var def: Dictionary = Sim.STRUCTURES[struct_kind]
		p.build_kind = key
		p.build_x = x
		p.build_z = z
		p.build_level = p.level
		p.build_total = int(def.get("build_ticks", 30))
		p.build_ticks = p.build_total
		p.pending_build = ""
		p.vx = 0.0
		p.vz = 0.0
		p.last_message = "montando " + recipe["label"]


class CancelBuildCommand:
	func apply(s) -> void:
		var p = s.player
		p.pending_build = ""
		if p.building():
			SimCombat.abort_build(p, "cancelou a montagem")


class ToggleSitCommand:
	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping:
			return

		if p.sitting:
			p.sitting = false
			p.last_message = "levantou"
			return

		if p.airborne() or p.attack_state != "" or p.knocked_down:
			return

		p.vx = 0.0
		p.vz = 0.0
		p.sitting = true
		p.guarding = false
		p.last_message = "sentou para descansar"


class JumpCommand:
	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping or p.knocked_down:
			return
		if p.sitting:
			p.sitting = false
			return                # levanta neste tick, pula no próximo
		p.input_jump = true


# Guarda. Enviado enquanto o botão está segurado, igual ao movimento —
# vale por um tick, então soltar o botão baixa a guarda naturalmente.
class GuardCommand:
	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping:
			return
		p.input_guard = true


# Mira. O cliente manda o ângulo apenas quando ele muda o suficiente
# (quantização), então isto NÃO é uma mensagem por frame.
class AimCommand:
	var angle: float

	func _init(p_angle: float) -> void:
		angle = p_angle

	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping:
			return
		p.aim = angle


# "E": um botão só faz as duas coisas — abrir/fechar porta ou pegar item. A
# decisão mora AQUI (não no cliente): porta/janela ao alcance tem prioridade
# sobre pegar item. Fechar uma porta atrás de si vira abrigo de verdade,
# porque bloqueia movimento/visão/som igual a uma parede — o alien esbarra
# nela como em qualquer coisa sólida.
class InteractCommand:
	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping or p.knocked_down:
			return

		var oi: int = s.nearest_opening(p.x, p.z, p.level)
		if oi >= 0:
			var o = s.openings[oi]
			o.open = not o.open
			var verb: String = "abriu" if o.open else "fechou"
			var noun: String = "a porta" if o.kind == "door" else "a janela"
			p.last_message = verb + " " + noun
			return

		Sim.PickUpCommand.new().apply(s)


class PickUpCommand:
	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping:
			return

		var idx: int = s.nearest_item(p.x, p.z, p.level)
		if idx < 0:
			p.last_message = "nada por aqui"
			return

		var it = s.items[idx]

		if p.carried_weight() + it.weight > p.max_carry:
			p.last_message = "peso demais para carregar"
			return

		it.taken = true
		p.inventory.append(it)
		p.last_message = "pegou " + it.label

		# DESCOBERTA: registra o item e checa se alguma receita se revelou
		Sim.discover(p, it.kind)


class ConsumeCommand:
	var slot: int

	func _init(p_slot: int) -> void:
		slot = p_slot

	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping:
			return
		if slot < 0 or slot >= p.inventory.size():
			return

		var it = p.inventory[slot]

		# arma não se consome: a tecla EQUIPA (ou desequipa, se já for essa)
		if it.is_weapon:
			if p.equipped == it:
				p.equipped = null
				p.last_message = "guardou " + it.label
			else:
				p.equipped = it
				p.last_message = "empunhou " + it.label
			return

		if it.battery_delta > 0.0:
			p.battery = clampf(p.battery + it.battery_delta, 0.0, 100.0)
			p.last_message = "trocou a pilha"
		else:
			p.hunger = clampf(p.hunger + it.hunger_delta, 0.0, 100.0)
			p.thirst = clampf(p.thirst + it.thirst_delta, 0.0, 100.0)
			p.stat_items_used += 1
			p.last_message = "consumiu " + it.label

		p.inventory.remove_at(slot)


class DropCommand:
	var slot: int

	func _init(p_slot: int) -> void:
		slot = p_slot

	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping:
			return
		if slot < 0 or slot >= p.inventory.size():
			return

		var it = p.inventory[slot]
		it.x = p.x
		it.z = p.z
		it.level = p.level
		it.taken = false
		p.inventory.remove_at(slot)
		p.last_message = "soltou " + it.label


# ----------------------------------------------------------------------------
#  RECEITAS — descoberta, checagem de materiais e construção.
# ----------------------------------------------------------------------------

# Registra que o jogador viu este item e revela receitas cujos ingredientes
# ele já conhece TODOS. Chamado ao pegar qualquer item.
static func discover(p: Survivor, kind: String) -> void:
	if kind == "":
		return
	p.seen_items[kind] = true

	for key in RECIPES:
		if p.known_recipes.has(key):
			continue

		var recipe: Dictionary = RECIPES[key]
		var ingredients: Dictionary = recipe["ingredients"]

		var complete := true
		for ing in ingredients:
			if not p.seen_items.has(ing):
				complete = false
				break

		if complete:
			p.known_recipes[key] = true
			p.new_recipes.append(key)      # o cliente consome pro aviso


# Quantos itens de um tipo o jogador carrega.
static func count_item(p: Survivor, kind: String) -> int:
	var n := 0
	for it in p.inventory:
		if it.kind == kind:
			n += 1
	return n


# Tem material suficiente pra esta receita?
static func can_craft(p: Survivor, key: String) -> bool:
	if not RECIPES.has(key) or not p.known_recipes.has(key):
		return false
	var ingredients: Dictionary = RECIPES[key]["ingredients"]
	for ing in ingredients:
		if count_item(p, ing) < int(ingredients[ing]):
			return false
	return true


# Dá pra colocar aqui? O CLIENTE chama isto pra colorir a prévia, e o comando
# chama de novo na hora de plantar — a validação mora num lugar só.
static func can_place(s, p: Survivor, kind: String, x: float, z: float) -> bool:
	if not STRUCTURES.has(kind):
		return false

	var def: Dictionary = STRUCTURES[kind]
	var radius: float = float(def.get("radius", 0.4))

	var ddx: float = x - p.x
	var ddz: float = z - p.z
	var dist: float = sqrt(ddx * ddx + ddz * ddz)

	if dist > BUILD_REACH or dist < BUILD_MIN_SELF:
		return false

	# espaço livre: paredes e troncos
	if s.blocked_r(x, z, radius, p.level):
		return false

	# não plantar do outro lado de uma parede
	if s.line_blocked(p.x, p.z, x, z, p.level):
		return false

	# longe de outras construções
	for st in s.structures:
		if st.level != p.level:
			continue
		var sdx: float = x - st.x
		var sdz: float = z - st.z
		var minimum: float = BUILD_MIN_SPACING + radius + st.radius
		if sdx * sdx + sdz * sdz < minimum * minimum:
			return false

	return true


static func make_structure(kind: String, x: float, z: float,
		level: int = 0) -> Structure:
	var st := Structure.new()
	var def: Dictionary = STRUCTURES[kind]
	st.kind = kind
	st.label = def["label"]
	st.x = x
	st.z = z
	st.level = level
	st.light_range = float(def.get("light_range", 0.0))
	st.radius = float(def.get("radius", 0.4))
	return st


# ----------------------------------------------------------------------------
#  CRIAÇÃO DO MUNDO
# ----------------------------------------------------------------------------
static func make_item(kind: String, x: float, z: float,
		level: int = 0) -> Item:
	var it := Item.new()
	var def: Dictionary = ITEMS[kind]
	it.kind = kind
	it.label = def["label"]
	it.x = x
	it.z = z
	it.level = level
	it.weight = float(def.get("weight", 0.5))
	it.hunger_delta = float(def.get("hunger", 0.0))
	it.thirst_delta = float(def.get("thirst", 0.0))
	it.battery_delta = float(def.get("battery", 0.0))

	it.is_weapon = bool(def.get("weapon", false))
	if it.is_weapon:
		it.damage = float(def.get("damage", 5.0))
		it.reach = float(def.get("reach", 1.0))
		it.windup = int(def.get("windup", 4))
		it.recover = int(def.get("recover", 5))
		it.fatigue_cost = float(def.get("fatigue", 5.0))
		it.durability = int(def.get("durability", -1))
		it.stagger = int(def.get("stagger", 10))
		it.block = float(def.get("block", 0.4))

	return it


static func make_world() -> WorldState:
	var s := WorldState.new()
	var p := s.player

	# começa no fim da tarde: dá tempo de se orientar antes de escurecer
	s.tick = int(WorldState.TICKS_PER_DAY * (16.0 / 24.0))

	p.fists = make_item("punhos", 0.0, 0.0)

	s.trees = _grow_forest()
	s.walls = _build_room()
	s.walls.append_array(_build_basement())
	s.slabs = _build_slabs()
	s.openings = _build_openings()
	s.items = _scatter_items()
	s.aliens = _spawn_aliens()
	return s


# A casa fica numa CLAREIRA no meio da mata. Anel de árvores em volta,
# começando fora da rota de patrulha do alien — waypoint dentro de uma árvore
# deixaria ele preso pra sempre.
#
# Semente fixa: o mundo é o mesmo em toda run, o que ajuda a aprender o mapa
# (e a depurar). Trocar por aleatório é uma linha, quando quiser.
const FOREST_INNER := 12.5     # raio onde a mata começa
const FOREST_OUTER := 27.0
const FOREST_COUNT := 150
const FOREST_SPACING := 1.7    # distância mínima entre troncos

static func _grow_forest() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260727

	var out: Array = []
	var attempts := 0

	while out.size() < FOREST_COUNT and attempts < FOREST_COUNT * 30:
		attempts += 1

		var ang: float = rng.randf_range(0.0, TAU)
		# sqrt na distribuição radial, senão a mata fica densa só por dentro
		var rad: float = sqrt(rng.randf_range(
			FOREST_INNER * FOREST_INNER, FOREST_OUTER * FOREST_OUTER))

		var tx: float = cos(ang) * rad
		var tz: float = sin(ang) * rad

		var too_close := false
		for other in out:
			var ddx: float = tx - other.x
			var ddz: float = tz - other.z
			if ddx * ddx + ddz * ddz < FOREST_SPACING * FOREST_SPACING:
				too_close = true
				break
		if too_close:
			continue

		var t := Foliage.new()
		t.x = tx
		t.z = tz
		t.variant = rng.randi_range(0, 2)
		t.radius = rng.randf_range(0.22, 0.32)
		t.height = rng.randf_range(3.0, 4.6)
		t.canopy = rng.randf_range(1.2, 1.9)
		out.append(t)

	return out


# --- geometria da casa (dois andares) ---
# Vão de x -6..6 e z -5..5 (interior -5.7..5.7 e -4.7..4.7).
#
# A escada CORRE ao longo de +Z, subindo do centro do cômodo (pé perto do
# spawn, z=0) para o sul. 2.8 de subida em 4.0 de corrida dá ~35 graus —
# inclinação de escada de verdade. Afastada das paredes: 1.0m da oeste, 0.7m
# da sul (topo). Invertida nos dois eixos (era leste, norte->sul a partir de
# x=3.6/z=-4.0) — lado oeste e pé perto do spawn, pra facilitar teste.
const STAIR_X := -4.7
const STAIR_Z := 0.0
const STAIR_W := 1.1
const STAIR_D := 4.0            # corrida

# "Bocas" da escada, usadas pelo alien (SimAlien) como waypoint intermediário
# quando ele persegue alguém que está no outro andar: primeiro anda até a
# boca do seu andar, depois entra na escada e sobe/desce que nem o jogador —
# sem isso, ele tentaria andar em linha reta contra a parede.
const STAIR_ENTRY_BOTTOM := Vector2(STAIR_X + STAIR_W * 0.5, STAIR_Z + 0.15)
const STAIR_ENTRY_TOP := Vector2(STAIR_X + STAIR_W * 0.5, STAIR_Z + STAIR_D - 0.15)

# --- subsolo (porão) ---
# Escada separada, DESCENDO do térreo (mesma física da de subir: corrimão
# nos dois lados, só entra/sai pelas pontas — ver WorldState._rail_blocked_in
# e basement_stair_progress). Fica num canto livre do térreo, longe da
# escada de subida e das janelas/porta. level = -1 é o subsolo; por enquanto
# um cômodo pequeno só, sem porta nem janela (ver _build_basement) — a
# escuridão total fora dele (game_client._update_underground_lighting) é o
# que dá a sensação de "só enxergo o cômodo que estou".
const BASEMENT_STAIR_X := 1.0
const BASEMENT_STAIR_Z := 0.5
const BASEMENT_STAIR_W := 1.1
const BASEMENT_STAIR_D := 3.0

# Perímetro do cômodo em si — o cliente usa pra desenhar o piso
# (game_client._build_basement_floor), sem duplicar os números soltos que
# _build_basement() já usa pras paredes.
const BASEMENT_X := -1.5
const BASEMENT_Z := 0.0
const BASEMENT_W := 6.0
const BASEMENT_D := 6.0

static func _build_room() -> Array:
	var t := 0.3
	var out: Array = []
	var door_w := 1.2       # porta de verdade, não mais o vão de 3m inteiro
	var door_half := door_w * 0.5
	var win_w := 1.5        # mesma largura de vão pras três janelas
	var win_half := win_w * 0.5

	# ---------------- térreo ----------------
	# Toda parede com janela segue o mesmo padrão: partida em três, o meio é
	# um muro BAIXO (parapeito, sempre sólido, pulável) — a folha alternável
	# de cada janela mora em _build_openings(), sentada em cima dele.
	out.append(Wall.new(-6.0, -5.0, 6.0 - win_half, t))          # norte (esquerda)
	out.append(Wall.new(-win_half, -5.0, win_w, t, true))        # norte (parapeito)
	out.append(Wall.new(win_half, -5.0, 6.0 - win_half, t))      # norte (direita)

	out.append(Wall.new(-6.0, -5.0, t, 3.5))                    # oeste (norte da janela)
	out.append(Wall.new(-6.0, -1.5, t, 1.5, true))              # oeste (parapeito)
	out.append(Wall.new(-6.0, 0.0, t, 5.0))                     # oeste (sul da janela)

	out.append(Wall.new(6.0 - t, -5.0, t, 5.0 - win_half))              # leste (norte)
	out.append(Wall.new(6.0 - t, -win_half, t, win_w, true))            # leste (parapeito)
	out.append(Wall.new(6.0 - t, win_half, t, 5.0 - win_half))          # leste (sul)

	out.append(Wall.new(-6.0, 5.0 - t, 6.0 - door_half, t))          # sul (esquerda)
	out.append(Wall.new(door_half, 5.0 - t, 6.0 - door_half, t))     # sul (direita) -> porta

	# ---------------- 2º andar ----------------
	# Mesmo perímetro do térreo, mesmo padrão de janela nas quatro paredes
	# (parapeito baixo + folha em _build_openings()). SEM porta: lá em cima
	# a única saída pra dentro de casa é a escada — mas uma janela ABERTA
	# aqui é a única forma de CAIR pra fora (ver Sim.FALL_* / SimNeeds.step_fall).
	out.append(Wall.new(-6.0, -5.0, 6.0 - win_half, t, false, 1))        # norte (esquerda)
	out.append(Wall.new(-win_half, -5.0, win_w, t, true, 1))             # norte (parapeito)
	out.append(Wall.new(win_half, -5.0, 6.0 - win_half, t, false, 1))    # norte (direita)

	out.append(Wall.new(-6.0, -5.0, t, 3.5, false, 1))                  # oeste (norte da janela)
	out.append(Wall.new(-6.0, -1.5, t, 1.5, true, 1))                   # oeste (parapeito)
	out.append(Wall.new(-6.0, 0.0, t, 5.0, false, 1))                   # oeste (sul da janela)

	out.append(Wall.new(6.0 - t, -5.0, t, 5.0 - win_half, false, 1))            # leste (norte)
	out.append(Wall.new(6.0 - t, -win_half, t, win_w, true, 1))                 # leste (parapeito)
	out.append(Wall.new(6.0 - t, win_half, t, 5.0 - win_half, false, 1))        # leste (sul)

	out.append(Wall.new(-6.0, 5.0 - t, 6.0 - win_half, t, false, 1))        # sul (esquerda)
	out.append(Wall.new(-win_half, 5.0 - t, win_w, t, true, 1))             # sul (parapeito)
	out.append(Wall.new(win_half, 5.0 - t, 6.0 - win_half, t, false, 1))    # sul (direita)

	# NOTA: a mecânica de obstáculo baixo continua pronta — Wall aceita
	# low = true e blocked_for_player() já o ignora quem está no ar. Bons
	# candidatos pra mais instâncias: cerca de fazenda, tronco caído.
	return out


# ---------------- subsolo ----------------
# Só um cômodo pequeno, retângulo fechado sem porta nem janela — a única
# entrada é a escada (BASEMENT_STAIR_*), que fica bem no interior, longe de
# qualquer parede. Perímetro pequeno de propósito: mais cômodos é trabalho
# de luz (escuridão além do que está iluminado) antes de ser trabalho de
# parede — ver game_client._update_underground_lighting.
static func _build_basement() -> Array:
	var t := 0.3
	var out: Array = []
	out.append(Wall.new(BASEMENT_X, BASEMENT_Z, BASEMENT_W, t, false, -1))
	out.append(Wall.new(BASEMENT_X, BASEMENT_Z + BASEMENT_D - t,
		BASEMENT_W, t, false, -1))
	out.append(Wall.new(BASEMENT_X, BASEMENT_Z, t, BASEMENT_D, false, -1))
	out.append(Wall.new(BASEMENT_X + BASEMENT_W - t, BASEMENT_Z,
		t, BASEMENT_D, false, -1))
	return out


# Portas e janelas: mesma geometria de uma Wall, mas alternáveis com "E"
# (Sim.InteractCommand). Todas nascem FECHADAS — inclusive a porta agora
# (era aberta por padrão antes dela existir de verdade como folha própria).
# Cada janela fica só na METADE de cima do vão recortado na parede — a
# metade de baixo é o muro baixo (parapeito) já colocado em _build_room,
# sempre sólido.
static func _build_openings() -> Array:
	return [
		Opening.new(-0.6, 5.0 - 0.3, 1.2, 0.3, "door", false, 0),
		# térreo
		Opening.new(-0.75, -5.0, 1.5, 0.3, "window", false, 0),
		Opening.new(-6.0, -1.5, 0.3, 1.5, "window", false, 0),
		Opening.new(6.0 - 0.3, -0.75, 0.3, 1.5, "window", false, 0),
		# 2º andar — a mesma janela norte/oeste/leste do térreo, uma a mais
		# na sul (lá embaixo é a porta). Abrir qualquer uma dá pra pular e
		# CAIR (única forma de sair do 2º andar sem ser pela escada).
		Opening.new(-0.75, -5.0, 1.5, 0.3, "window", false, 1),
		Opening.new(-6.0, -1.5, 0.3, 1.5, "window", false, 1),
		Opening.new(6.0 - 0.3, -0.75, 0.3, 1.5, "window", false, 1),
		Opening.new(-0.75, 5.0 - 0.3, 1.5, 0.3, "window", false, 1),
	]


# Piso do 2º andar inteiro. Um VÃO onde fica a escada, senão o piso tampava
# a própria escada. Quatro retângulos em volta do buraco.
static func _build_slabs() -> Array:
	var hx: float = STAIR_X
	var hz: float = STAIR_Z
	var hw: float = STAIR_W
	var hd: float = STAIR_D

	return [
		# faixa oeste (do limite até o vão)
		Slab.new(-6.0, -5.0, hx - (-6.0), 10.0, 1),
		# faixa leste (do vão até o limite)
		Slab.new(hx + hw, -5.0, 6.0 - (hx + hw), 10.0, 1),
		# norte do vão
		Slab.new(hx, -5.0, hw, hz - (-5.0), 1),
		# sul do vão
		Slab.new(hx, hz + hd, hw, 5.0 - (hz + hd), 1),
	]


# Nasce ATRÁS da casa (z negativo, do outro lado da parede norte, que não tem
# abertura). Você não o vê no começo — aparecer é um EVENTO, não a situação
# inicial. A rota é um circuito em volta da casa que passa pela porta sul de
# vez em quando: o prédio é abrigo, não fortaleza.
#
# O cômodo vai de x -6..6 e z -5..5, com a porta no sul em torno de x=0, z=5.
static func _spawn_aliens() -> Array:
	var a := Alien.new()
	a.health = ALIEN_MAX_HEALTH
	a.x = -1.5
	a.z = -9.0                  # atrás, longe da vista inicial
	a.prev_x = a.x
	a.prev_z = a.z
	# Toda a rota fica DENTRO da clareira (raio < FOREST_INNER), pra ele não
	# perseguir um waypoint que virou tronco.
	a.patrol = [
		Vector2(-1.5, -8.5),    # fundo da casa
		Vector2(-8.0, -7.0),    # contorna pelo oeste
		Vector2(-8.5, 2.0),
		Vector2(-8.0, 7.5),     # chega na frente
		Vector2(0.0, 8.5),
		Vector2(0.0, 6.2),      # encosta na porta...
		Vector2(0.0, 0.0),      # ...e entra até o meio do cômodo
		Vector2(0.0, 6.2),      # sai
		Vector2(8.0, 7.5),      # contorna pelo leste
		Vector2(8.0, -7.0),
	]
	a.target_x = a.patrol[0].x
	a.target_z = a.patrol[0].y
	return [a]


# Sem itens no chão POR ENQUANTO — pedido explícito enquanto a casa está
# sendo trocada por assets novos. A lista antiga (com os locais testados)
# fica comentada aqui embaixo pra não perder o trabalho de posicionamento
# quando os itens voltarem.
static func _scatter_items() -> Array:
	return []

	# make_item("agua_garrafa", -4.2, -3.4),
	# make_item("agua_garrafa", 4.6, 2.8),
	# make_item("agua_lata", 1.2, -4.0),
	# make_item("lata_feijao", -3.0, 3.6),
	# make_item("lata_feijao", 5.0, -2.2),
	# make_item("lata_sardinha", -1.4, 1.0),
	# make_item("barra_cereal", 3.2, 0.4),
	# make_item("barra_cereal", -5.0, 0.8),
	# make_item("refrigerante", 0.6, 3.2),
	# make_item("pilha", -2.0, -1.6),
	# make_item("pilha", 4.0, 4.2),
	# make_item("faca", -1.0, -3.0),
	# make_item("pe_de_cabra", 2.6, -3.6),
	# make_item("bastao", -5.2, 2.4),
	# make_item("madeira", -4.6, -1.2),
	# make_item("madeira", 3.8, 3.0),
	# make_item("madeira", -0.5, -4.2),
	# make_item("pedra", 5.2, 0.6),
	# make_item("pedra", -2.2, 4.2),
	# make_item("pedra", 1.8, -2.0),
	# make_item("madeira", -14.0, -6.0),
	# make_item("madeira", 13.5, 9.0),
	# make_item("madeira", 4.0, -15.0),
	# make_item("pedra", -11.0, 11.0),
	# make_item("pedra", 16.0, -4.0),
	# make_item("machado", -9.0, -14.5),


# ----------------------------------------------------------------------------
#  REGRAS que avançam sozinhas a cada tick.
# ----------------------------------------------------------------------------
static func step(s: WorldState) -> void:
	var p := s.player
	if not p.alive:
		return

	SimCombat.step_build(s, p)
	SimNeeds.step_sit(s, p)
	SimNeeds.step_jump(p)
	SimCombat.step_guard(p)
	SimCombat.step_attack(s, p)

	if p.sleeping:
		SimNeeds.step_sleep(s, p)
	else:
		SimNeeds.step_movement(s, p)

	SimNeeds.step_fall(s, p)
	SimNeeds.step_flashlight(p)
	SimNeeds.step_needs(p)
	SimAlien.step_aliens(s, p)

	if p.health <= 0.0:
		p.health = 0.0
		p.alive = false
		p.sleeping = false
		p.sitting = false
		p.pending_build = ""
		p.build_kind = ""
		p.flashlight_on = false
		p.death_tick = s.tick
		if p.damage_source == "":
			p.damage_source = "exaustao"
		p.death_cause = p.damage_source
		s.push_event("death", p.x, p.z, 0.0)
