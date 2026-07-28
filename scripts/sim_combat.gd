class_name SimCombat
extends RefCounted

# ============================================================================
#  Combate corpo a corpo — golpe, guarda, resolução de acerto — e a
#  montagem de construções (comprometimento igual ao golpe/guarda: mexer,
#  golpear ou levar dano cancela e devolve material).
#
#  Extraído de sim.gd. Também é o dono de abort_build(), chamado tanto daqui
#  quanto de SimNeeds (troca de andar) e de comandos dentro do próprio Sim
#  (cancelar construção).
# ============================================================================


# Devolve os materiais e limpa o trabalho. Usado por cancelamento, golpe
# recebido, sono, movimento — tudo que interrompe.
static func abort_build(p: Sim.Survivor, reason: String) -> void:
	if not p.building():
		return

	var recipe: Dictionary = Sim.RECIPES.get(p.build_kind, {})
	var ingredients: Dictionary = recipe.get("ingredients", {})
	for ing in ingredients:
		for _n in int(ingredients[ing]):
			p.inventory.append(Sim.make_item(ing, p.x, p.z, p.level))

	p.build_kind = ""
	p.build_ticks = 0
	p.build_total = 0
	p.last_message = reason


# ----------------------------------------------------------------------------
#  MONTAGEM — leva tempo e exige ficar parado. Mover, golpear ou levar um
#  golpe cancela e devolve os materiais. É o mesmo compromisso do golpe e da
#  guarda: um alien aparecendo no meio da montagem é uma decisão de verdade.
# ----------------------------------------------------------------------------
static func step_build(s: Sim.WorldState, p: Sim.Survivor) -> void:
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
	if ddx * ddx + ddz * ddz > Sim.BUILD_REACH * Sim.BUILD_REACH:
		abort_build(p, "longe demais do ponto")
		return

	p.fatigue = minf(100.0, p.fatigue + Sim.BUILD_FATIGUE_PER_TICK)
	p.build_ticks -= 1

	if p.build_ticks > 0:
		return

	# --- concluído ---
	var recipe: Dictionary = Sim.RECIPES[p.build_kind]
	var struct_kind: String = recipe["builds"]

	# revalida: o mundo pode ter mudado durante a montagem
	if Sim.can_place(s, p, struct_kind, p.build_x, p.build_z):
		s.structures.append(Sim.make_structure(struct_kind, p.build_x, p.build_z,
			p.build_level))
		s.push_event("build", p.build_x, p.build_z, 0.0)
		p.build_kind = ""
		p.build_ticks = 0
		p.build_total = 0
		p.last_message = "construiu " + recipe["label"]
	else:
		abort_build(p, "o lugar não serve mais")


# ----------------------------------------------------------------------------
#  GUARDA — segurar custa cansaço continuamente. Não dá pra ficar parado
#  defendendo pra sempre: a exaustão chega, a guarda cai, e você fica pior
#  do que se tivesse corrido.
# ----------------------------------------------------------------------------
static func step_guard(p: Sim.Survivor) -> void:
	var wants: bool = p.input_guard
	p.input_guard = false

	# golpear, pular, sentar, guardar e estar caído são exclusivos
	if p.attack_state != "" or p.airborne() or p.sitting or p.building() \
			or p.knocked_down:
		p.guarding = false
		return

	if not wants or p.sleeping or not p.alive:
		if p.guarding:
			p.guarding = false
		return

	if p.fatigue >= Sim.GUARD_FATIGUE_LIMIT:
		if p.guarding:
			p.guarding = false
			p.last_message = "a guarda cedeu"
		return

	p.guarding = true
	p.fatigue = minf(100.0, p.fatigue + Sim.GUARD_FATIGUE_DRAIN)


# ----------------------------------------------------------------------------
#  GOLPE — máquina de estados com COMPROMISSO: começou, vai até o fim.
#  Não dá pra cancelar, e errar pune com tempo, não com dano.
# ----------------------------------------------------------------------------
static func step_attack(s: Sim.WorldState, p: Sim.Survivor) -> void:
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

	if p.sleeping or not p.alive or p.airborne() or p.sitting or p.knocked_down:
		return

	# no modo de posicionamento o clique escolhe o lugar, não golpeia
	if p.pending_build != "":
		return

	if p.fatigue >= Sim.ATTACK_FATIGUE_LIMIT:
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
static func _resolve_swing(s: Sim.WorldState, p: Sim.Survivor) -> void:
	var w = p.weapon()
	p.fatigue = minf(100.0, p.fatigue + w.fatigue_cost)

	var best := -1
	var best_dist: float = w.reach

	for i in s.aliens.size():
		var a = s.aliens[i]
		if not a.alive:
			continue

		# outro andar (ou longe demais na escada): o golpe não alcança
		if absf(a.height - p.height) > Sim.VERTICAL_REACH:
			continue

		var ddx: float = a.x - p.x
		var ddz: float = a.z - p.z
		var dist: float = sqrt(ddx * ddx + ddz * ddz) - Sim.ALIEN_RADIUS
		if dist > best_dist:
			continue

		# tem que estar no arco à frente — de costas não acerta
		var to_target: float = atan2(-ddx, -ddz)
		if absf(angle_difference(p.facing, to_target)) > Sim.ATTACK_ARC:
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
		var nx: float = a.x + ddx / d * Sim.STAGGER_PUSH
		var nz: float = a.z + ddz / d * Sim.STAGGER_PUSH
		if not s.blocked_r(nx, a.z, Sim.ALIEN_RADIUS, a.level):
			a.x = nx
		if not s.blocked_r(a.x, nz, Sim.ALIEN_RADIUS, a.level):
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


# Aplica o golpe do alien, considerando a guarda. Bloquear só funciona DE
# FRENTE: pelas costas ou dos lados o golpe passa inteiro.
static func resolve_alien_hit(s: Sim.WorldState, a, p: Sim.Survivor) -> void:
	var dmg: float = Sim.ALIEN_ATTACK_DAMAGE
	var blocked := false

	if p.guarding:
		var to_attacker: float = atan2(-(a.x - p.x), -(a.z - p.z))
		if absf(angle_difference(p.facing, to_attacker)) <= Sim.GUARD_ARC:
			var w = p.weapon()
			var absorb: float = clampf(w.block if w != null else 0.0, 0.0, 0.95)
			dmg *= (1.0 - absorb)
			blocked = true

			p.fatigue = minf(100.0, p.fatigue + Sim.GUARD_BLOCK_FATIGUE)

			# empurra o alien e o cambaleia: é a janela do contra-ataque
			a.stagger = maxi(a.stagger, Sim.GUARD_STAGGER)
			var ddx: float = a.x - p.x
			var ddz: float = a.z - p.z
			var d: float = sqrt(ddx * ddx + ddz * ddz)
			if d > 0.001:
				var nx: float = a.x + ddx / d * Sim.GUARD_PUSH
				var nz: float = a.z + ddz / d * Sim.GUARD_PUSH
				if not s.blocked_r(nx, a.z, Sim.ALIEN_RADIUS, a.level):
					a.x = nx
				if not s.blocked_r(a.x, nz, Sim.ALIEN_RADIUS, a.level):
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
