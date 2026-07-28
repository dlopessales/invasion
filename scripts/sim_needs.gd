class_name SimNeeds
extends RefCounted

# ============================================================================
#  Necessidades, sono, lanterna, sentar, pulo e movimento — tudo que avança
#  o estado do SOBREVIVENTE tick a tick, exceto golpe/guarda/construção
#  (isso é SimCombat) e o alien (isso é SimAlien).
#
#  Extraído de sim.gd. Continua puxando constantes e helpers de Sim (ex.:
#  Sim.SIT_RECOVERY, Sim.make_item) — é a mesma dependência que os comandos
#  dentro do próprio sim.gd já tinham, só que agora entre arquivos.
# ============================================================================


# ----------------------------------------------------------------------------
#  SENTAR — descanso rápido, sem acelerar o tempo. Levanta sozinho se um
#  alien se aproximar: ser pego sentado é o risco da mecânica.
# ----------------------------------------------------------------------------
static func step_sit(s: Sim.WorldState, p: Sim.Survivor) -> void:
	if not p.sitting:
		return

	if p.sleeping or not p.alive:
		p.sitting = false
		return

	# alien por perto: levanta automaticamente (só conta se estiver no mesmo
	# andar OU perto o bastante na escada — ver Sim.VERTICAL_REACH)
	for a in s.aliens:
		if not a.alive:
			continue
		if absf(a.height - p.height) > Sim.VERTICAL_REACH:
			continue
		var ddx: float = a.x - p.x
		var ddz: float = a.z - p.z
		if ddx * ddx + ddz * ddz <= Sim.SIT_ALERT_RANGE * Sim.SIT_ALERT_RANGE:
			p.sitting = false
			p.last_message = "levantou num salto"
			return

	p.fatigue = maxf(0.0, p.fatigue - Sim.SIT_RECOVERY)

	# cura lenta, mas só se o corpo tiver com o que trabalhar
	if p.hunger < 70.0 and p.thirst < 70.0:
		p.health = minf(100.0, p.health + Sim.SIT_HEAL)


# ----------------------------------------------------------------------------
#  PULO — custa cansaço, tem tempo de ar, e no ar você não pode golpear
#  nem guardar. Comprometimento, igual ao resto do combate.
# ----------------------------------------------------------------------------
static func step_jump(p: Sim.Survivor) -> void:
	var wants: bool = p.input_jump
	p.input_jump = false

	# já no ar: só conta o tempo e calcula o arco
	if p.air_timer > 0:
		p.air_timer -= 1
		var k: float = 1.0 - (float(p.air_timer) / float(Sim.JUMP_TICKS))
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

	if p.fatigue >= Sim.JUMP_FATIGUE_LIMIT:
		p.last_message = "sem força para pular"
		return

	p.air_timer = Sim.JUMP_TICKS
	p.fatigue = minf(100.0, p.fatigue + Sim.JUMP_FATIGUE)
	p.guarding = false               # no ar não dá pra guardar


# Recalcula a altura de verdade a partir da posição — jogador e alien usam a
# mesma função (SimAlien também chama isto). Fora da escada, height sempre
# bate com level * FLOOR_HEIGHT; dentro dela, sobe suavemente conforme anda,
# sem teleporte. `level` (o andar mais próximo) segue junto, só pra manter
# parede/item/luz filtrando certo — nunca mais é o gatilho de uma mudança
# brusca de altura.
static func update_vertical(s: Sim.WorldState, entity) -> void:
	var t: float = s.stair_progress(entity.x, entity.z)
	if t >= 0.0:
		entity.height = t * Sim.FLOOR_HEIGHT
		entity.level = 0 if t < 0.5 else 1
		return

	# escada do subsolo: MESMA ideia, só que descendo (altura negativa)
	var bt: float = s.basement_stair_progress(entity.x, entity.z)
	if bt >= 0.0:
		entity.height = -bt * Sim.FLOOR_HEIGHT
		entity.level = 0 if bt < 0.5 else -1
		return

	entity.height = entity.level * Sim.FLOOR_HEIGHT


# ----------------------------------------------------------------------------
#  QUEDA — só o jogador cai (o alien nem pula, nunca deixa a laje). Só
# acontece pulando por uma JANELA ABERTA do 2º andar: blocked_for_player deixa
# passar da beirada da laje SE estiver no ar (ver o comentário lá). Uma vez
# fora dela, começa a cair — a altura passa a ser controlada AQUI, não mais
# por update_vertical (que roda antes e "resetaria" pra level*FLOOR_HEIGHT
# todo tick; enquanto p.falling for true, este código sempre tem a
# palavra final por rodar depois).
# ----------------------------------------------------------------------------
static func step_fall(s: Sim.WorldState, p: Sim.Survivor) -> void:
	if p.falling:
		p.fall_speed += Sim.FALL_GRAVITY
		p.height = maxf(0.0, p.height - p.fall_speed)
		if p.height <= 0.0:
			_land(s, p)
		return

	# ainda de pé: caiu da laje agora mesmo? (fora do vão da escada também,
	# senão confundiria com estar descendo os degraus normalmente)
	if p.level > 0 and s.stair_progress(p.x, p.z) < 0.0 \
			and not s.on_slab(p.x, p.z, p.level):
		p.falling = true
		p.fall_speed = 0.0
		p.fall_from = p.height


static func _land(s: Sim.WorldState, p: Sim.Survivor) -> void:
	p.falling = false
	p.fall_speed = 0.0
	p.level = 0

	var fall_dist: float = p.fall_from
	if fall_dist > Sim.FALL_SAFE_HEIGHT:
		var dmg: float = (fall_dist - Sim.FALL_SAFE_HEIGHT) * Sim.FALL_DAMAGE_PER_METER
		p.health = maxf(0.0, p.health - dmg)
		p.damage_source = "queda"
		p.last_message = "machucou feio na queda"
		# mesma linguagem visual do combate — a vinheta de dano do HUD já lê
		# eventos "hit" pra pulsar, sem precisar de um caso novo lá.
		s.push_event("hit", p.x, p.z, dmg)
		# derruba de vez — só levanta quando tentar andar (MoveCommand)
		p.knocked_down = true
		p.vx = 0.0
		p.vz = 0.0
	else:
		p.last_message = "caiu de pé"


static func step_flashlight(p: Sim.Survivor) -> void:
	# dormindo, apaga a lanterna (e economiza pilha)
	if p.sleeping and p.flashlight_on:
		p.flashlight_on = false
		return

	if not p.flashlight_on:
		return

	p.battery = maxf(0.0, p.battery - Sim.BATTERY_DRAIN)
	if p.battery <= 0.0:
		p.flashlight_on = false
		p.last_message = "a lanterna apagou"


static func step_sleep(s: Sim.WorldState, p: Sim.Survivor) -> void:
	# dormir com um alien por perto é impossível: você acorda assustado
	# (só conta se ele estiver a uma altura alcançável — ver Sim.VERTICAL_REACH)
	for a in s.aliens:
		if absf(a.height - p.height) > Sim.VERTICAL_REACH:
			continue
		var ddx: float = a.x - p.x
		var ddz: float = a.z - p.z
		if ddx * ddx + ddz * ddz <= Sim.ALIEN_WAKE_RANGE * Sim.ALIEN_WAKE_RANGE:
			p.sleeping = false
			p.last_message = "acordou assustado — tem algo perto"
			return

	p.fatigue = maxf(0.0, p.fatigue - p.sleep_recovery)

	if p.hunger < 70.0 and p.thirst < 70.0:
		p.health = minf(100.0, p.health + 0.02)

	if p.fatigue <= 0.0:
		p.sleeping = false
		p.last_message = "descansado"
	elif p.hunger >= Sim.SLEEP_WAKE_NEED:
		p.sleeping = false
		p.last_message = "acordou de fome"
	elif p.thirst >= Sim.SLEEP_WAKE_NEED:
		p.sleeping = false
		p.last_message = "acordou de sede"


static func step_movement(s: Sim.WorldState, p: Sim.Survivor) -> void:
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
		p.sprinting = p.input_sprint and wants_to_move and p.fatigue < Sim.SPRINT_FATIGUE_LIMIT

	var top_speed := p.max_speed
	if p.sprinting:
		top_speed *= p.sprint_mult

	# golpe em andamento: você está comprometido, quase parado
	if p.attack_state != "":
		top_speed *= Sim.ATTACK_MOVE_MULT

	# guardando você se arrasta
	if p.guarding:
		top_speed *= Sim.GUARD_MOVE_MULT

	# leve impulso no ar
	if p.airborne():
		top_speed *= Sim.JUMP_SPEED_MULT

	# correr no escuro sem lanterna é imprudente: você tropeça
	if s.is_night() and not p.flashlight_on and p.night_vision < 1.0 \
			and not s.lit_by_structure(p.x, p.z, p.level):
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

	if not s.blocked_for_player(p.x + p.vx, p.z, air, p.level):
		p.x += p.vx
	else:
		p.vx = 0.0

	if not s.blocked_for_player(p.x, p.z + p.vz, air, p.level):
		p.z += p.vz
	else:
		p.vz = 0.0

	update_vertical(s, p)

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


static func step_needs(p: Sim.Survivor) -> void:
	var scale := 1.0
	var effort := 1.0

	# quanto barulho está fazendo — o alien escuta isto
	if p.sleeping:
		p.noise = Sim.NOISE_SLEEP
	elif p.sitting:
		p.noise = Sim.NOISE_SIT
	elif p.sprinting:
		p.noise = Sim.NOISE_SPRINT
	elif absf(p.vx) + absf(p.vz) > 0.002:
		p.noise = Sim.NOISE_WALK
	else:
		p.noise = Sim.NOISE_IDLE

	if p.sleeping:
		scale = Sim.SLEEP_NEED_SCALE
	elif p.sitting:
		scale = Sim.SIT_NEED_SCALE
	else:
		if p.sprinting:
			effort = Sim.SPRINT_FATIGUE_COST
		elif absf(p.vx) + absf(p.vz) > 0.002:
			effort = Sim.WALK_FATIGUE_COST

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
