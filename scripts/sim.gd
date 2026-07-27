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
#  NOTA: as classes internas NUNCA referenciam "Sim" por nome — evita
#  dependência cíclica no parser do Godot.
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


const TRAITS := {
	"glutao": {
		"label": "Glutão",
		"desc": "Come muito. Fome sobe 50% mais rápido.",
		"hunger_rate": 1.5,
	},
	"metabolismo_lento": {
		"label": "Metabolismo lento",
		"desc": "Aguenta mais tempo sem comer.",
		"hunger_rate": 0.7,
	},
	"resistente": {
		"label": "Resistente",
		"desc": "Cansa devagar, mas anda mais lento.",
		"fatigue_rate": 0.6,
		"speed": 0.85,
	},
	"veloz": {
		"label": "Veloz",
		"desc": "Anda rápido, mas cansa fácil.",
		"speed": 1.3,
		"fatigue_rate": 1.4,
	},
	"sedento": {
		"label": "Sedento",
		"desc": "Precisa de água com frequência.",
		"thirst_rate": 1.4,
	},
	"fumante": {
		"label": "Fumante",
		"desc": "Cansa muito mais rápido ao correr.",
		"fatigue_rate": 1.5,
	},
	"sono_leve": {
		"label": "Sono leve",
		"desc": "Descansa mal. Recupera menos ao dormir.",
		"sleep_recovery": 0.65,
	},
	"pedra": {
		"label": "Dorme como pedra",
		"desc": "Recupera muito bem ao dormir.",
		"sleep_recovery": 1.4,
	},
	"burro_de_carga": {
		"label": "Burro de carga",
		"desc": "Carrega bem mais peso.",
		"carry": 1.6,
	},
	"olhos_de_gato": {
		"label": "Olhos de gato",
		"desc": "Vê melhor no escuro. Precisa menos da lanterna.",
		"night_vision": 1.0,
	},
}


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


class SurvivorConfig:
	var display_name := "Sobrevivente"
	var traits: Array = []


class Item:
	var kind := ""
	var label := ""
	var x := 0.0
	var z := 0.0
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
	var display_name := "Sobrevivente"

	# --- posição e orientação ---
	var x := 0.0
	var z := 0.0
	var facing := 0.0

	# --- movimento (unidades por tick) ---
	var vx := 0.0
	var vz := 0.0
	var input_x := 0.0
	var input_z := 0.0
	var input_sprint := false
	var sprinting := false

	var max_speed := 0.16
	var sprint_mult := 1.9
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
	var facing := 0.0

	# posição no tick anterior — o cliente interpola com isto
	var prev_x := 0.0
	var prev_z := 0.0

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
	var light_range := 0.0
	var radius := 0.4
	var lit := true


class Wall:
	var x: float
	var z: float
	var w: float
	var d: float
	var low := false      # obstáculo baixo: pode ser transposto pulando

	func _init(p_x: float, p_z: float, p_w: float, p_d: float,
			p_low: bool = false) -> void:
		x = p_x
		z = p_z
		w = p_w
		d = p_d
		low = p_low


class WorldState:
	const TICKS_PER_DAY := 6000
	const PLAYER_RADIUS := 0.30
	const REACH := 1.10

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

	func blocked(px: float, pz: float) -> bool:
		return blocked_r(px, pz, PLAYER_RADIUS)

	# No ar, obstáculos BAIXOS não bloqueiam — é isso que transforma o pulo
	# em atalho em vez de mobilidade genérica.
	func blocked_for_player(px: float, pz: float, airborne: bool) -> bool:
		# árvore não se pula
		for t in trees:
			var tdx: float = px - t.x
			var tdz: float = pz - t.z
			var rr: float = PLAYER_RADIUS + t.radius
			if tdx * tdx + tdz * tdz < rr * rr:
				return true

		for wall in walls:
			if airborne and wall.low:
				continue
			var cx: float = clampf(px, wall.x, wall.x + wall.w)
			var cz: float = clampf(pz, wall.z, wall.z + wall.d)
			var ddx: float = px - cx
			var ddz: float = pz - cz
			if ddx * ddx + ddz * ddz < PLAYER_RADIUS * PLAYER_RADIUS:
				return true
		return false

	func blocked_r(px: float, pz: float, r: float) -> bool:
		for t in trees:
			var ddx: float = px - t.x
			var ddz: float = pz - t.z
			var rr: float = r + t.radius
			if ddx * ddx + ddz * ddz < rr * rr:
				return true

		for wall in walls:
			var cx: float = clampf(px, wall.x, wall.x + wall.w)
			var cz: float = clampf(pz, wall.z, wall.z + wall.d)
			var ddx: float = px - cx
			var ddz: float = pz - cz
			if ddx * ddx + ddz * ddz < r * r:
				return true
		return false

	# Segmento contra círculo — usado pelos troncos.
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
	func line_blocked(x1: float, z1: float, x2: float, z2: float) -> bool:
		for t in trees:
			if seg_hits_circle(x1, z1, x2, z2, t.x, t.z, t.radius):
				return true

		var dx := x2 - x1
		var dz := z2 - z1

		for wall in walls:
			var minx: float = wall.x
			var maxx: float = wall.x + wall.w
			var minz: float = wall.z
			var maxz: float = wall.z + wall.d

			var t0 := 0.0
			var t1 := 1.0
			var hit := true

			if absf(dx) < 0.00001:
				if x1 < minx or x1 > maxx:
					hit = false
			else:
				var ta: float = (minx - x1) / dx
				var tb: float = (maxx - x1) / dx
				t0 = maxf(t0, minf(ta, tb))
				t1 = minf(t1, maxf(ta, tb))
				if t0 > t1:
					hit = false

			if hit:
				if absf(dz) < 0.00001:
					if z1 < minz or z1 > maxz:
						hit = false
				else:
					var ta2: float = (minz - z1) / dz
					var tb2: float = (maxz - z1) / dz
					t0 = maxf(t0, minf(ta2, tb2))
					t1 = minf(t1, maxf(ta2, tb2))
					if t0 > t1:
						hit = false

			if hit:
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
			if lit_by_structure(p.x, p.z):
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

		if line_blocked(p.x, p.z, tx, tz):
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
	func lit_by_structure(px: float, pz: float) -> bool:
		for st in structures:
			if not st.lit or st.light_range <= 0.0:
				continue
			var ddx: float = st.x - px
			var ddz: float = st.z - pz
			if ddx * ddx + ddz * ddz <= st.light_range * st.light_range:
				return true
		return false

	func nearest_item(px: float, pz: float) -> int:
		var best := -1
		var best_dist := REACH * REACH
		for i in items.size():
			var it = items[i]
			if it.taken:
				continue
			var ddx: float = it.x - px
			var ddz: float = it.z - pz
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
			Sim.abort_build(p, "cancelou a montagem")


class ToggleSitCommand:
	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping:
			return

		if p.sitting:
			p.sitting = false
			p.last_message = "levantou"
			return

		if p.airborne() or p.attack_state != "":
			return

		p.vx = 0.0
		p.vz = 0.0
		p.sitting = true
		p.guarding = false
		p.last_message = "sentou para descansar"


class JumpCommand:
	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping:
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


class PickUpCommand:
	func apply(s) -> void:
		var p = s.player
		if not p.alive or p.sleeping:
			return

		var idx: int = s.nearest_item(p.x, p.z)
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
	if s.blocked_r(x, z, radius):
		return false

	# não plantar do outro lado de uma parede
	if s.line_blocked(p.x, p.z, x, z):
		return false

	# longe de outras construções
	for st in s.structures:
		var sdx: float = x - st.x
		var sdz: float = z - st.z
		var minimum: float = BUILD_MIN_SPACING + radius + st.radius
		if sdx * sdx + sdz * sdz < minimum * minimum:
			return false

	return true


static func make_structure(kind: String, x: float, z: float) -> Structure:
	var st := Structure.new()
	var def: Dictionary = STRUCTURES[kind]
	st.kind = kind
	st.label = def["label"]
	st.x = x
	st.z = z
	st.light_range = float(def.get("light_range", 0.0))
	st.radius = float(def.get("radius", 0.4))
	return st


# ----------------------------------------------------------------------------
#  CRIAÇÃO DO MUNDO
# ----------------------------------------------------------------------------
static func make_item(kind: String, x: float, z: float) -> Item:
	var it := Item.new()
	var def: Dictionary = ITEMS[kind]
	it.kind = kind
	it.label = def["label"]
	it.x = x
	it.z = z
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


static func make_world(config: SurvivorConfig) -> WorldState:
	var s := WorldState.new()
	var p := s.player

	p.display_name = config.display_name

	for key in config.traits:
		if not TRAITS.has(key):
			continue
		var t: Dictionary = TRAITS[key]
		p.hunger_rate     *= float(t.get("hunger_rate", 1.0))
		p.thirst_rate     *= float(t.get("thirst_rate", 1.0))
		p.fatigue_rate    *= float(t.get("fatigue_rate", 1.0))
		p.max_speed       *= float(t.get("speed", 1.0))
		p.sleep_recovery  *= float(t.get("sleep_recovery", 1.0))
		p.max_carry       *= float(t.get("carry", 1.0))
		p.night_vision    += float(t.get("night_vision", 0.0))

	# começa no fim da tarde: dá tempo de se orientar antes de escurecer
	s.tick = int(WorldState.TICKS_PER_DAY * (16.0 / 24.0))

	p.fists = make_item("punhos", 0.0, 0.0)

	s.trees = _grow_forest()
	s.walls = _build_room()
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


static func _build_room() -> Array:
	var t := 0.3
	return [
		Wall.new(-6.0, -5.0, 12.0, t),        # norte
		Wall.new(-6.0, -5.0, t, 10.0),        # oeste
		Wall.new(6.0 - t, -5.0, t, 10.0),     # leste
		Wall.new(-6.0, 5.0 - t, 4.5, t),      # sul (esquerda)
		Wall.new(1.5, 5.0 - t, 4.5, t),       # sul (direita) -> porta no meio
	]
	# NOTA: a mecânica de obstáculo baixo continua pronta — Wall aceita
	# low = true e blocked_for_player() já o ignora quem está no ar. Só não
	# há instâncias no momento. Bons candidatos: cerca de fazenda, mureta,
	# janela quebrada, tronco caído.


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


static func _scatter_items() -> Array:
	return [
		make_item("agua_garrafa", -4.2, -3.4),
		make_item("agua_garrafa", 4.6, 2.8),
		make_item("agua_lata", 1.2, -4.0),
		make_item("lata_feijao", -3.0, 3.6),
		make_item("lata_feijao", 5.0, -2.2),
		make_item("lata_sardinha", -1.4, 1.0),
		make_item("barra_cereal", 3.2, 0.4),
		make_item("barra_cereal", -5.0, 0.8),
		make_item("refrigerante", 0.6, 3.2),
		make_item("pilha", -2.0, -1.6),
		make_item("pilha", 4.0, 4.2),
		make_item("faca", -1.0, -3.0),
		make_item("pe_de_cabra", 2.6, -3.6),
		make_item("bastao", -5.2, 2.4),

		# materiais de construção — separados de propósito, pra a receita
		# ser descoberta explorando e não de graça
		make_item("madeira", -4.6, -1.2),
		make_item("madeira", 3.8, 3.0),
		make_item("madeira", -0.5, -4.2),
		make_item("pedra", 5.2, 0.6),
		make_item("pedra", -2.2, 4.2),
		make_item("pedra", 1.8, -2.0),

		# na mata: explorar longe de casa tem que pagar algo
		make_item("madeira", -14.0, -6.0),
		make_item("madeira", 13.5, 9.0),
		make_item("madeira", 4.0, -15.0),
		make_item("pedra", -11.0, 11.0),
		make_item("pedra", 16.0, -4.0),
		make_item("machado", -9.0, -14.5),
	]


# ----------------------------------------------------------------------------
#  REGRAS que avançam sozinhas a cada tick.
# ----------------------------------------------------------------------------
static func step(s: WorldState) -> void:
	var p := s.player
	if not p.alive:
		return

	_step_build(s, p)
	_step_sit(s, p)
	_step_jump(p)
	_step_guard(p)
	_step_attack(s, p)

	if p.sleeping:
		_step_sleep(s, p)
	else:
		_step_movement(s, p)

	_step_flashlight(p)
	_step_needs(p)
	_step_aliens(s, p)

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


# ----------------------------------------------------------------------------
#  GUARDA — segurar custa cansaço continuamente. Não dá pra ficar parado
#  defendendo pra sempre: a exaustão chega, a guarda cai, e você fica pior
#  do que se tivesse corrido.
# ----------------------------------------------------------------------------
# Devolve os materiais e limpa o trabalho. Usado por cancelamento, golpe
# recebido, sono, movimento — tudo que interrompe.
static func abort_build(p: Survivor, reason: String) -> void:
	if not p.building():
		return

	var recipe: Dictionary = RECIPES.get(p.build_kind, {})
	var ingredients: Dictionary = recipe.get("ingredients", {})
	for ing in ingredients:
		for _n in int(ingredients[ing]):
			p.inventory.append(make_item(ing, p.x, p.z))

	p.build_kind = ""
	p.build_ticks = 0
	p.build_total = 0
	p.last_message = reason


# ----------------------------------------------------------------------------
#  MONTAGEM — leva tempo e exige ficar parado. Mover, golpear ou levar um
#  golpe cancela e devolve os materiais. É o mesmo compromisso do golpe e da
#  guarda: um alien aparecendo no meio da montagem é uma decisão de verdade.
# ----------------------------------------------------------------------------
static func _step_build(s: WorldState, p: Survivor) -> void:
	if not p.building():
		return

	if p.sleeping or not p.alive:
		abort_build(p, "montagem interrompida")
		return

	# mover cancela (o comando de andar já registrou a intenção neste tick)
	if p.input_x != 0.0 or p.input_z != 0.0:
		abort_build(p, "saiu do lugar")
		return

	if p.attack_state != "":
		abort_build(p, "montagem interrompida")
		return

	# afastou-se do ponto? (empurrão, por exemplo)
	var ddx: float = p.build_x - p.x
	var ddz: float = p.build_z - p.z
	if ddx * ddx + ddz * ddz > BUILD_REACH * BUILD_REACH:
		abort_build(p, "longe demais do ponto")
		return

	p.fatigue = minf(100.0, p.fatigue + BUILD_FATIGUE_PER_TICK)
	p.build_ticks -= 1

	if p.build_ticks > 0:
		return

	# --- concluído ---
	var recipe: Dictionary = RECIPES[p.build_kind]
	var struct_kind: String = recipe["builds"]

	# revalida: o mundo pode ter mudado durante a montagem
	if can_place(s, p, struct_kind, p.build_x, p.build_z):
		s.structures.append(make_structure(struct_kind, p.build_x, p.build_z))
		s.push_event("build", p.build_x, p.build_z, 0.0)
		p.build_kind = ""
		p.build_ticks = 0
		p.build_total = 0
		p.last_message = "construiu " + recipe["label"]
	else:
		abort_build(p, "o lugar não serve mais")


# ----------------------------------------------------------------------------
#  SENTAR — descanso rápido, sem acelerar o tempo. Levanta sozinho se um
#  alien se aproximar: ser pego sentado é o risco da mecânica.
# ----------------------------------------------------------------------------
static func _step_sit(s: WorldState, p: Survivor) -> void:
	if not p.sitting:
		return

	if p.sleeping or not p.alive:
		p.sitting = false
		return

	# alien por perto: levanta automaticamente
	for a in s.aliens:
		if not a.alive:
			continue
		var ddx: float = a.x - p.x
		var ddz: float = a.z - p.z
		if ddx * ddx + ddz * ddz <= SIT_ALERT_RANGE * SIT_ALERT_RANGE:
			p.sitting = false
			p.last_message = "levantou num salto"
			return

	p.fatigue = maxf(0.0, p.fatigue - SIT_RECOVERY)

	# cura lenta, mas só se o corpo tiver com o que trabalhar
	if p.hunger < 70.0 and p.thirst < 70.0:
		p.health = minf(100.0, p.health + SIT_HEAL)


# ----------------------------------------------------------------------------
#  PULO — custa cansaço, tem tempo de ar, e no ar você não pode golpear
#  nem guardar. Comprometimento, igual ao resto do combate.
# ----------------------------------------------------------------------------
static func _step_jump(p: Survivor) -> void:
	var wants: bool = p.input_jump
	p.input_jump = false

	# já no ar: só conta o tempo e calcula o arco
	if p.air_timer > 0:
		p.air_timer -= 1
		var k: float = 1.0 - (float(p.air_timer) / float(JUMP_TICKS))
		p.jump_height = sin(k * PI)      # sobe e desce
		if p.air_timer <= 0:
			p.jump_height = 0.0
		return

	p.jump_height = 0.0

	if not wants or p.sleeping or not p.alive:
		return

	# golpeando não pula
	if p.attack_state != "":
		return

	if p.fatigue >= JUMP_FATIGUE_LIMIT:
		p.last_message = "sem força para pular"
		return

	p.air_timer = JUMP_TICKS
	p.fatigue = minf(100.0, p.fatigue + JUMP_FATIGUE)
	p.guarding = false               # no ar não dá pra guardar


static func _step_guard(p: Survivor) -> void:
	var wants: bool = p.input_guard
	p.input_guard = false

	# golpear, pular, sentar e guardar são exclusivos
	if p.attack_state != "" or p.airborne() or p.sitting or p.building():
		p.guarding = false
		return

	if not wants or p.sleeping or not p.alive:
		if p.guarding:
			p.guarding = false
		return

	if p.fatigue >= GUARD_FATIGUE_LIMIT:
		if p.guarding:
			p.guarding = false
			p.last_message = "a guarda cedeu"
		return

	p.guarding = true
	p.fatigue = minf(100.0, p.fatigue + GUARD_FATIGUE_DRAIN)


# ----------------------------------------------------------------------------
#  GOLPE — máquina de estados com COMPROMISSO: começou, vai até o fim.
#  Não dá pra cancelar, e errar pune com tempo, não com dano.
# ----------------------------------------------------------------------------
static func _step_attack(s: WorldState, p: Survivor) -> void:
	# --- em andamento: só conta o tempo ---
	if p.attack_state != "":
		p.attack_timer -= 1
		if p.attack_timer > 0:
			p.input_attack = false
			return

		if p.attack_state == "windup":
			_resolve_swing(s, p)          # o golpe acontece AQUI
			p.attack_state = "recover"
			p.attack_timer = p.weapon().recover
		else:
			p.attack_state = ""

		p.input_attack = false
		return

	# --- iniciar um golpe novo ---
	if not p.input_attack:
		return
	p.input_attack = false

	if p.sleeping or not p.alive or p.airborne() or p.sitting:
		return

	# no modo de posicionamento o clique escolhe o lugar, não golpeia
	if p.pending_build != "":
		return

	if p.fatigue >= ATTACK_FATIGUE_LIMIT:
		p.last_message = "sem força para golpear"
		return

	var w = p.weapon()
	if w == null:
		return

	p.attack_state = "windup"
	p.attack_timer = w.windup
	p.guarding = false                    # golpear abandona a guarda
	p.vx = 0.0                            # o golpe planta os pés
	p.vz = 0.0


# Resolve o acerto: escolhe alvo no arco à frente, aplica dano, cambaleio,
# empurrão e desgaste da arma. Cansaço é cobrado ACERTE OU ERRE.
static func _resolve_swing(s: WorldState, p: Survivor) -> void:
	var w = p.weapon()
	p.fatigue = minf(100.0, p.fatigue + w.fatigue_cost)

	var best := -1
	var best_dist: float = w.reach

	for i in s.aliens.size():
		var a = s.aliens[i]
		if not a.alive:
			continue

		var ddx: float = a.x - p.x
		var ddz: float = a.z - p.z
		var dist: float = sqrt(ddx * ddx + ddz * ddz) - ALIEN_RADIUS
		if dist > best_dist:
			continue

		# tem que estar no arco à frente — de costas não acerta
		var to_target: float = atan2(-ddx, -ddz)
		if absf(angle_difference(p.facing, to_target)) > ATTACK_ARC:
			continue

		best_dist = dist
		best = i

	if best < 0:
		p.last_message = "golpe no vazio"
		s.push_event("swing_miss", p.x, p.z, 0.0)
		return

	var a = s.aliens[best]
	a.health -= w.damage
	a.stagger = w.stagger

	# empurrão: recua o alien na direção oposta ao jogador
	var ddx: float = a.x - p.x
	var ddz: float = a.z - p.z
	var d: float = sqrt(ddx * ddx + ddz * ddz)
	if d > 0.001:
		var nx: float = a.x + ddx / d * STAGGER_PUSH
		var nz: float = a.z + ddz / d * STAGGER_PUSH
		if not s.blocked_r(nx, a.z, ALIEN_RADIUS):
			a.x = nx
		if not s.blocked_r(a.x, nz, ALIEN_RADIUS):
			a.z = nz

	# desgaste — arma infinita (punhos) tem durability -1
	if w.durability > 0:
		w.durability -= 1
		if w.durability <= 0:
			p.last_message = w.label + " quebrou!"
			if p.equipped == w:
				var idx: int = p.inventory.find(w)
				if idx >= 0:
					p.inventory.remove_at(idx)
				p.equipped = null
			s.push_event("weapon_break", p.x, p.z, 0.0)

	if a.health <= 0.0:
		a.health = 0.0
		a.alive = false
		a.state = "patrol"
		p.last_message = "derrubou a criatura"
		s.push_event("alien_death", a.x, a.z, 0.0)
	else:
		if p.last_message.find("quebrou") < 0:
			p.last_message = "acertou o golpe"
		s.push_event("alien_hit", a.x, a.z, w.damage)


# ----------------------------------------------------------------------------
#  ALIEN — percepção e comportamento. Tudo aqui é AUTORIDADE DO SERVIDOR.
# ----------------------------------------------------------------------------
static func _step_aliens(s: WorldState, p: Survivor) -> void:
	for a in s.aliens:
		a.prev_x = a.x
		a.prev_z = a.z

		if not a.alive:
			continue

		if a.attack_cd > 0:
			a.attack_cd -= 1

		# cambaleando: não anda, não ataca, e o golpe em andamento é cancelado.
		if a.stagger > 0:
			a.stagger -= 1
			a.attack_state = ""
			a.attack_timer = 0
			continue

		# golpe em andamento tem prioridade: enquanto prepara, ele NÃO se move
		if a.attack_state != "":
			_step_alien_attack(s, a, p)
			continue

		if not p.alive:
			a.state = "patrol"
			_alien_patrol(s, a)
			continue

		# --- percepção ---
		if _alien_perceives(s, a, p):
			a.state = "chase"
			a.memory = ALIEN_MEMORY_TICKS
			a.target_x = p.x
			a.target_z = p.z
		elif a.state == "chase":
			a.memory -= 1
			if a.memory <= 0:
				a.state = "patrol"    # desiste e volta a vagar

		# --- ação ---
		if a.state == "chase":
			_alien_chase(s, a, p)
		else:
			_alien_patrol(s, a)


# Três canais de percepção. Cada um cria uma decisão diferente pro jogador.
static func _alien_perceives(s: WorldState, a, p: Survivor) -> bool:
	var ddx: float = p.x - a.x
	var ddz: float = p.z - a.z
	var dist: float = sqrt(ddx * ddx + ddz * ddz)

	# 1. LUZ — lanterna acesa OU parado numa área iluminada por fogueira.
	#    Visível de longe e de qualquer ângulo. Paredes ainda bloqueiam.
	#    A fogueira ilumina, mas te entrega: luz é sempre uma troca.
	if dist <= ALIEN_LIGHT_VISION:
		if p.flashlight_on or s.lit_by_structure(p.x, p.z):
			if not s.line_blocked(a.x, a.z, p.x, p.z):
				return true

	# 2. VISÃO — cone à frente, alcance maior à noite (ele é adaptado ao escuro)
	var vision: float = ALIEN_VISION_NIGHT if s.is_night() else ALIEN_VISION_DAY
	if dist <= vision:
		var to_player: float = atan2(-ddx, -ddz)   # mesma convenção do facing
		if absf(angle_difference(a.facing, to_player)) <= ALIEN_VISION_HALF_CONE:
			if not s.line_blocked(a.x, a.z, p.x, p.z):
				return true

	# 3. SOM — ignora direção. Parede abafa, mas não silencia.
	var heard: float = p.noise
	if s.line_blocked(a.x, a.z, p.x, p.z):
		heard *= 0.5
	if dist <= heard:
		return true

	return false


static func _alien_chase(s: WorldState, a, p: Survivor) -> void:
	var ddx: float = p.x - a.x
	var ddz: float = p.z - a.z
	var dist: float = sqrt(ddx * ddx + ddz * ddz)

	# --- ataque: inicia a PREPARAÇÃO, não o golpe ---
	if dist <= ALIEN_ATTACK_RANGE:
		if a.attack_cd <= 0 and a.attack_state == "":
			a.attack_state = "windup"
			a.attack_timer = ALIEN_ATTACK_WINDUP
			s.push_event("alien_windup", a.x, a.z, 0.0)
		return

	_alien_move_toward(s, a, a.target_x, a.target_z, ALIEN_CHASE_SPEED)


# Máquina de estados do golpe do alien. A preparação é o TELEGRAFO: sem ela,
# aparar dependeria de sorte. Com ela, a defesa é reação.
static func _step_alien_attack(s: WorldState, a, p: Survivor) -> void:
	a.attack_timer -= 1

	# durante a preparação ele encara o alvo, mas não anda
	if a.attack_state == "windup":
		a.facing = atan2(-(p.x - a.x), -(p.z - a.z))

	if a.attack_timer > 0:
		return

	if a.attack_state == "windup":
		# o golpe sai AQUI. Se o jogador saiu do alcance, ERRA —
		# então recuar durante a preparação é defesa válida.
		var ddx: float = p.x - a.x
		var ddz: float = p.z - a.z
		var dist: float = sqrt(ddx * ddx + ddz * ddz)

		if dist <= ALIEN_ATTACK_RANGE + 0.25 and p.alive:
			_resolve_alien_hit(s, a, p)
		else:
			s.push_event("alien_miss", a.x, a.z, 0.0)

		a.attack_state = "recover"
		a.attack_timer = ALIEN_ATTACK_RECOVER
	else:
		a.attack_state = ""
		a.attack_cd = ALIEN_ATTACK_COOLDOWN


# Aplica o golpe do alien, considerando a guarda. Bloquear só funciona DE
# FRENTE: pelas costas ou dos lados o golpe passa inteiro.
static func _resolve_alien_hit(s: WorldState, a, p: Survivor) -> void:
	var dmg: float = ALIEN_ATTACK_DAMAGE
	var blocked := false

	if p.guarding:
		var to_attacker: float = atan2(-(a.x - p.x), -(a.z - p.z))
		if absf(angle_difference(p.facing, to_attacker)) <= GUARD_ARC:
			var w = p.weapon()
			var absorb: float = clampf(w.block if w != null else 0.0, 0.0, 0.95)
			dmg *= (1.0 - absorb)
			blocked = true

			p.fatigue = minf(100.0, p.fatigue + GUARD_BLOCK_FATIGUE)

			# empurra o alien e o cambaleia: é a janela do contra-ataque
			a.stagger = maxi(a.stagger, GUARD_STAGGER)
			var ddx: float = a.x - p.x
			var ddz: float = a.z - p.z
			var d: float = sqrt(ddx * ddx + ddz * ddz)
			if d > 0.001:
				var nx: float = a.x + ddx / d * GUARD_PUSH
				var nz: float = a.z + ddz / d * GUARD_PUSH
				if not s.blocked_r(nx, a.z, ALIEN_RADIUS):
					a.x = nx
				if not s.blocked_r(a.x, nz, ALIEN_RADIUS):
					a.z = nz

			# bloquear desgasta a arma
			if w != null and w.durability > 0:
				w.durability -= 1
				if w.durability <= 0:
					p.last_message = w.label + " quebrou ao aparar!"
					if p.equipped == w:
						var idx: int = p.inventory.find(w)
						if idx >= 0:
							p.inventory.remove_at(idx)
						p.equipped = null
					p.guarding = false
					s.push_event("weapon_break", p.x, p.z, 0.0)

	p.health -= dmg
	p.damage_source = "alien"

	if p.building():
		abort_build(p, "a montagem foi interrompida")

	if p.sleeping:
		p.sleeping = false

	if blocked:
		if p.last_message.find("quebrou") < 0:
			p.last_message = "aparou o golpe"
		s.push_event("block", p.x, p.z, dmg)
	else:
		p.last_message = "levou um golpe!"
		s.push_event("hit", p.x, p.z, dmg)


static func _alien_patrol(s: WorldState, a) -> void:
	if a.patrol.is_empty():
		return

	var wp: Vector2 = a.patrol[a.patrol_index]
	var ddx: float = wp.x - a.x
	var ddz: float = wp.y - a.z

	if ddx * ddx + ddz * ddz < 0.25:
		a.patrol_index = (a.patrol_index + 1) % a.patrol.size()
		wp = a.patrol[a.patrol_index]

	_alien_move_toward(s, a, wp.x, wp.y, ALIEN_PATROL_SPEED)


static func _alien_move_toward(s: WorldState, a, tx: float, tz: float,
		speed: float) -> void:
	var ddx: float = tx - a.x
	var ddz: float = tz - a.z
	var dist: float = sqrt(ddx * ddx + ddz * ddz)
	if dist < 0.001:
		return

	var step_x: float = ddx / dist * speed
	var step_z: float = ddz / dist * speed

	# um eixo por vez, igual ao jogador: permite deslizar em vez de travar
	if not s.blocked_r(a.x + step_x, a.z, ALIEN_RADIUS):
		a.x += step_x
	if not s.blocked_r(a.x, a.z + step_z, ALIEN_RADIUS):
		a.z += step_z

	a.facing = atan2(-step_x, -step_z)


static func _step_flashlight(p: Survivor) -> void:
	# dormindo, apaga a lanterna (e economiza pilha)
	if p.sleeping and p.flashlight_on:
		p.flashlight_on = false
		return

	if not p.flashlight_on:
		return

	p.battery = maxf(0.0, p.battery - BATTERY_DRAIN)
	if p.battery <= 0.0:
		p.flashlight_on = false
		p.last_message = "a lanterna apagou"


static func _step_sleep(s: WorldState, p: Survivor) -> void:
	# dormir com um alien por perto é impossível: você acorda assustado
	for a in s.aliens:
		var ddx: float = a.x - p.x
		var ddz: float = a.z - p.z
		if ddx * ddx + ddz * ddz <= ALIEN_WAKE_RANGE * ALIEN_WAKE_RANGE:
			p.sleeping = false
			p.last_message = "acordou assustado — tem algo perto"
			return

	p.fatigue = maxf(0.0, p.fatigue - p.sleep_recovery)

	if p.hunger < 70.0 and p.thirst < 70.0:
		p.health = minf(100.0, p.health + 0.02)

	if p.fatigue <= 0.0:
		p.sleeping = false
		p.last_message = "descansado"
	elif p.hunger >= SLEEP_WAKE_NEED:
		p.sleeping = false
		p.last_message = "acordou de fome"
	elif p.thirst >= SLEEP_WAKE_NEED:
		p.sleeping = false
		p.last_message = "acordou de sede"


static func _step_movement(s: WorldState, p: Survivor) -> void:
	var wants_to_move := p.input_x != 0.0 or p.input_z != 0.0

	# Sentado não se move — mas CONTINUA MIRANDO. Vigiar o alien enquanto
	# descansa é o uso inteligente da mecânica, e mantém o cone de visão
	# relevante em vez de te deixar cego durante a recuperação.
	if p.sitting:
		p.vx = 0.0
		p.vz = 0.0
		p.sprinting = false
		p.facing = p.aim
		return

	# guardando não corre
	if p.guarding:
		p.sprinting = false
	else:
		p.sprinting = p.input_sprint and wants_to_move and p.fatigue < SPRINT_FATIGUE_LIMIT

	var top_speed := p.max_speed
	if p.sprinting:
		top_speed *= p.sprint_mult

	# golpe em andamento: você está comprometido, quase parado
	if p.attack_state != "":
		top_speed *= ATTACK_MOVE_MULT

	# guardando você se arrasta
	if p.guarding:
		top_speed *= GUARD_MOVE_MULT

	# leve impulso no ar
	if p.airborne():
		top_speed *= JUMP_SPEED_MULT

	# correr no escuro sem lanterna é imprudente: você tropeça
	if s.is_night() and not p.flashlight_on and p.night_vision < 1.0 \
			and not s.lit_by_structure(p.x, p.z):
		top_speed *= lerpf(0.65, 1.0, p.night_vision)

	var load_ratio := p.carried_weight() / p.max_carry
	if load_ratio > 0.6:
		top_speed *= lerpf(1.0, 0.75, (load_ratio - 0.6) / 0.4)

	var desired_x := p.input_x * top_speed
	var desired_z := p.input_z * top_speed

	var rate := p.accel if wants_to_move else p.decel
	p.vx = move_toward(p.vx, desired_x, rate)
	p.vz = move_toward(p.vz, desired_z, rate)

	var air: bool = p.airborne()

	if not s.blocked_for_player(p.x + p.vx, p.z, air):
		p.x += p.vx
	else:
		p.vx = 0.0

	if not s.blocked_for_player(p.x, p.z + p.vz, air):
		p.z += p.vz
	else:
		p.vz = 0.0

	if absf(p.vx) + absf(p.vz) > 0.002:
		p.stat_distance += sqrt(p.vx * p.vx + p.vz * p.vz)

	# ---- ORIENTAÇÃO: o movimento é desacoplado do olhar ----
	if p.attack_state != "":
		# COMPROMISSO: golpe começado tem direção decidida. Não corrige mirando.
		pass
	elif p.sprinting:
		# Correndo você olha pra onde corre — não dá pra fugir de alguém
		# e encarar ele ao mesmo tempo. É isto que substitui a antiga regra
		# de "destravar pra fugir".
		if absf(p.vx) + absf(p.vz) > 0.002:
			p.facing = atan2(-p.vx, -p.vz)
	else:
		# padrão: encara o cursor
		p.facing = p.aim

	p.input_x = 0.0
	p.input_z = 0.0
	p.input_sprint = false


static func _step_needs(p: Survivor) -> void:
	var scale := 1.0
	var effort := 1.0

	# quanto barulho está fazendo — o alien escuta isto
	if p.sleeping:
		p.noise = NOISE_SLEEP
	elif p.sitting:
		p.noise = NOISE_SIT
	elif p.sprinting:
		p.noise = NOISE_SPRINT
	elif absf(p.vx) + absf(p.vz) > 0.002:
		p.noise = NOISE_WALK
	else:
		p.noise = NOISE_IDLE

	if p.sleeping:
		scale = SLEEP_NEED_SCALE
	elif p.sitting:
		scale = SIT_NEED_SCALE
	else:
		if p.sprinting:
			effort = SPRINT_FATIGUE_COST
		elif absf(p.vx) + absf(p.vz) > 0.002:
			effort = WALK_FATIGUE_COST

	p.hunger = minf(100.0, p.hunger + p.hunger_rate * scale)
	p.thirst = minf(100.0, p.thirst + p.thirst_rate * scale)

	if not p.sleeping and not p.sitting:
		p.fatigue = minf(100.0, p.fatigue + p.fatigue_rate * effort)
		if p.sprinting:
			p.thirst = minf(100.0, p.thirst + p.thirst_rate * 0.5)

	if p.hunger >= 100.0 or p.thirst >= 100.0:
		p.health -= 0.1
		if p.hunger >= 100.0:
			p.damage_source = "fome"
		else:
			p.damage_source = "sede"
