extends Node

# ============================================================================
#  O SERVIDOR — a autoridade. Dono do WorldState, roda em tick fixo.
#  Registrado como AUTOLOAD (singleton global) com o nome "GameServer".
#
#  Regra de ouro: NINGUÉM altera o estado sem passar por submit().
#  No solo o submit() é chamada direta. No coop, vira RPC de rede.
# ============================================================================

const TICK_INTERVAL := 0.1      # 10 ticks por segundo
const SLEEP_TIME_SCALE := 25    # dormindo, o tempo corre 25x mais rápido

# Estado padrão já com cenário, pra rodar a main.tscn direto em teste.
var state := Sim.make_world(Sim.SurvivorConfig.new())

# Posição no tick anterior — o cliente usa pra interpolar e não dar saltos.
var prev_x := 0.0
var prev_z := 0.0

var _pending: Array = []
var _accumulator := 0.0


func _ready() -> void:
	print("GameServer pronto.")


# Chamado pela tela de criação de personagem.
func start_world(config: Sim.SurvivorConfig) -> void:
	state = Sim.make_world(config)
	prev_x = state.player.x
	prev_z = state.player.z
	print("Mundo iniciado para: ", state.player.display_name,
		" | traços: ", config.traits)


# Porta única de entrada pra alterar o mundo.
func submit(cmd) -> void:
	_pending.append(cmd)


# Fração do tick atual (0..1). O cliente usa pra suavizar o movimento.
func tick_progress() -> float:
	return clampf(_accumulator / TICK_INTERVAL, 0.0, 1.0)


func _process(delta: float) -> void:
	_accumulator += delta
	while _accumulator >= TICK_INTERVAL:
		_accumulator -= TICK_INTERVAL

		var reps: int = SLEEP_TIME_SCALE if state.player.sleeping else 1
		for i in reps:
			# se acordou no meio do lote, para de acelerar o tempo
			if i > 0 and not state.player.sleeping:
				break
			_tick()


func _tick() -> void:
	# guarda a posição ANTES de aplicar comandos (senão a interpolação trava)
	prev_x = state.player.x
	prev_z = state.player.z

	while not _pending.is_empty():
		_pending.pop_front().apply(state)

	Sim.step(state)
	state.tick += 1
