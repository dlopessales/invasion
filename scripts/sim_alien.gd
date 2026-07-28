class_name SimAlien
extends RefCounted

# ============================================================================
#  ALIEN — percepção e comportamento. Tudo aqui é AUTORIDADE DO SERVIDOR.
#
#  Extraído de sim.gd. A resolução de dano no jogador (guarda, bloqueio)
#  mora em SimCombat.resolve_alien_hit — é a mesma operação que o golpe do
#  jogador resolve do outro lado, então fica junto com o resto do combate.
# ============================================================================


static func step_aliens(s: Sim.WorldState, p: Sim.Survivor) -> void:
	for a in s.aliens:
		a.prev_x = a.x
		a.prev_z = a.z
		a.prev_height = a.height

		if not a.alive:
			continue

		# altura de verdade a partir da posição — o mesmo cálculo do jogador.
		# É isto que permite ele entrar na escada e subir, em vez de ficar
		# preso no andar onde nasceu.
		SimNeeds.update_vertical(s, a)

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
			a.memory = Sim.ALIEN_MEMORY_TICKS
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
static func _alien_perceives(s: Sim.WorldState, a, p: Sim.Survivor) -> bool:
	# Andares diferentes: não se veem nem se ouvem. Não é mais um "level"
	# discreto — é altura de verdade (Sim.VERTICAL_REACH). Longe da escada os
	# andares estão a FLOOR_HEIGHT (2.8) de distância, então isto nunca passa;
	# só no meio da escada (ou no mesmo andar, altura igual) é que passa.
	if absf(a.height - p.height) > Sim.VERTICAL_REACH:
		return false

	var ddx: float = p.x - a.x
	var ddz: float = p.z - a.z
	var dist: float = sqrt(ddx * ddx + ddz * ddz)

	# 1. LUZ — lanterna acesa OU parado numa área iluminada por fogueira.
	#    Visível de longe e de qualquer ângulo. Paredes ainda bloqueiam.
	#    A fogueira ilumina, mas te entrega: luz é sempre uma troca.
	if dist <= Sim.ALIEN_LIGHT_VISION:
		if p.flashlight_on or s.lit_by_structure(p.x, p.z, p.level):
			if not s.line_blocked(a.x, a.z, p.x, p.z, a.level):
				return true

	# 2. VISÃO — cone à frente, alcance maior à noite (ele é adaptado ao escuro)
	var vision: float = Sim.ALIEN_VISION_NIGHT if s.is_night() else Sim.ALIEN_VISION_DAY
	if dist <= vision:
		var to_player: float = atan2(-ddx, -ddz)   # mesma convenção do facing
		if absf(angle_difference(a.facing, to_player)) <= Sim.ALIEN_VISION_HALF_CONE:
			if not s.line_blocked(a.x, a.z, p.x, p.z, a.level):
				return true

	# 3. SOM — ignora direção. Parede abafa, mas não silencia.
	var heard: float = p.noise
	if s.line_blocked(a.x, a.z, p.x, p.z, a.level):
		heard *= 0.5
	if dist <= heard:
		return true

	return false


static func _alien_chase(s: Sim.WorldState, a, p: Sim.Survivor) -> void:
	# Alvo num andar diferente (fora do alcance vertical): sem pathfinding de
	# verdade, a casa só tem uma escada, então o hack é ir até a boca dela no
	# seu próprio andar primeiro. Uma vez lá dentro, update_vertical (chamado
	# em step_aliens) levanta ele sozinho, tick a tick, igual ao jogador.
	if absf(a.height - p.height) > Sim.VERTICAL_REACH:
		var mouth: Vector2 = Sim.STAIR_ENTRY_BOTTOM if a.level == 0 else Sim.STAIR_ENTRY_TOP
		_alien_move_toward(s, a, mouth.x, mouth.y, Sim.ALIEN_CHASE_SPEED)
		return

	var ddx: float = p.x - a.x
	var ddz: float = p.z - a.z
	var dist: float = sqrt(ddx * ddx + ddz * ddz)

	# --- ataque: inicia a PREPARAÇÃO, não o golpe ---
	if dist <= Sim.ALIEN_ATTACK_RANGE:
		if a.attack_cd <= 0 and a.attack_state == "":
			a.attack_state = "windup"
			a.attack_timer = Sim.ALIEN_ATTACK_WINDUP
			s.push_event("alien_windup", a.x, a.z, 0.0)
		return

	_alien_move_toward(s, a, a.target_x, a.target_z, Sim.ALIEN_CHASE_SPEED)


# Máquina de estados do golpe do alien. A preparação é o TELEGRAFO: sem ela,
# aparar dependeria de sorte. Com ela, a defesa é reação.
static func _step_alien_attack(s: Sim.WorldState, a, p: Sim.Survivor) -> void:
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
		var aligned: bool = absf(a.height - p.height) <= Sim.VERTICAL_REACH

		if dist <= Sim.ALIEN_ATTACK_RANGE + 0.25 and aligned and p.alive:
			SimCombat.resolve_alien_hit(s, a, p)
		else:
			s.push_event("alien_miss", a.x, a.z, 0.0)

		a.attack_state = "recover"
		a.attack_timer = Sim.ALIEN_ATTACK_RECOVER
	else:
		a.attack_state = ""
		a.attack_cd = Sim.ALIEN_ATTACK_COOLDOWN


static func _alien_patrol(s: Sim.WorldState, a) -> void:
	if a.patrol.is_empty():
		return

	var wp: Vector2 = a.patrol[a.patrol_index]
	var ddx: float = wp.x - a.x
	var ddz: float = wp.y - a.z

	if ddx * ddx + ddz * ddz < 0.25:
		a.patrol_index = (a.patrol_index + 1) % a.patrol.size()
		wp = a.patrol[a.patrol_index]

	_alien_move_toward(s, a, wp.x, wp.y, Sim.ALIEN_PATROL_SPEED)


static func _alien_move_toward(s: Sim.WorldState, a, tx: float, tz: float,
		speed: float) -> void:
	var ddx: float = tx - a.x
	var ddz: float = tz - a.z
	var dist: float = sqrt(ddx * ddx + ddz * ddz)
	if dist < 0.001:
		return

	var step_x: float = ddx / dist * speed
	var step_z: float = ddz / dist * speed

	# um eixo por vez, igual ao jogador: permite deslizar em vez de travar
	if not s.blocked_r(a.x + step_x, a.z, Sim.ALIEN_RADIUS, a.level):
		a.x += step_x
	if not s.blocked_r(a.x, a.z + step_z, Sim.ALIEN_RADIUS, a.level):
		a.z += step_z

	a.facing = atan2(-step_x, -step_z)
