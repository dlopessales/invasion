extends Node3D

# ============================================================================
#  O CLIENTE — apresentação. Lê input, manda comando, desenha o estado.
#  NUNCA altera o state direto. Só pede e olha.
#
#  Responsabilidades que vivem AQUI (e não no Sim):
#    1. traduzir input de tela para direção de mundo (câmera isométrica)
#    2. suavizar posição e giro entre os ticks do servidor
#    3. desenhar paredes e itens que existem no estado do mundo
#    4. zoom da câmera
#    5. como o mundo PARECE em cada hora: céu, luz ambiente, névoa, lanterna
#       (o Sim só informa daylight(); a estética é toda daqui)
# ============================================================================

# --- câmera isométrica ---
# Definida AQUI, não na cena. Motivo: posição e rotação precisam ser
# consistentes entre si, senão a câmera olha pra um ponto deslocado e o
# personagem sai do centro. O _ready() aplica estes valores na Camera3D.
const CAMERA_YAW := deg_to_rad(45.0)
const CAMERA_PITCH := deg_to_rad(45.0)
const CAMERA_DIST := 17.0

# Quão rápido a câmera acompanha o personagem.
# Alto = centrada e travada. Baixo = arrasta um pouco atrás, mais cinematográfico.
const CAMERA_FOLLOW := 14.0
const TURN_SHARPNESS := 12.0
const WALL_HEIGHT := 2.5

# --- desaparecimento de paredes (problema clássico do isométrico) ---
# REGRA ÚNICA: desvanece a parede que esconde DA CÂMERA algo que o jogador
# PRECISA ver. Duas coisas se qualificam:
#   1. o próprio personagem -> quase invisível, ver o corpo é essencial
#   2. um ponto que ele consegue ver de fato -> bem transparente
#
# O item 2 é o detalhe que importa: se o ponto está atrás da parede também
# para o JOGADOR (line_blocked), não há nada a revelar e a parede fica opaca.
# É por isso que olhar para uma parede não a apaga, mas olhar para a faixa de
# chão logo atrás dela (estando do mesmo lado) apaga.
#
# Com pitch de 45 graus, uma parede de altura h esconde o chão até ~h unidades
# atrás dela na horizontal — daí o alcance do teste de oclusão.
const WALL_FADE_OCCLUDE := 0.12
const WALL_FADE_VIEW := 0.35
const WALL_VIEW_DIST := 7.0
const WALL_FADE_SPEED := 9.0
const WALL_SAMPLE_STEPS := 6      # pontos amostrados ao longo de cada raio

const TREE_FADE := 0.22       # copa que esconde o personagem

# Olhar é FOCADO, não periférico. Um leque largo faz os raios laterais dobrarem
# a esquina e apagarem paredes que você nem está encarando.
const WALL_GAZE_HALF := deg_to_rad(10.0)

# --- zoom ---
const ZOOM_MIN := 6.0
const ZOOM_MAX := 28.0
const ZOOM_STEP := 1.12
const ZOOM_SMOOTH := 12.0

# --- paleta do ciclo do dia ---
const SKY_NIGHT := Color(0.020, 0.026, 0.045)
const SKY_DAY := Color(0.42, 0.52, 0.62)
const SKY_DUSK := Color(0.30, 0.16, 0.14)      # tinge amanhecer e poente

const AMBIENT_NIGHT := Color(0.10, 0.13, 0.24)
const AMBIENT_DAY := Color(0.62, 0.66, 0.72)

const SUN_COLOR := Color(1.00, 0.94, 0.82)
const MOON_COLOR := Color(0.55, 0.68, 1.00)

const AMBIENT_ENERGY_NIGHT := 0.06     # baixe pra deixar a noite mais cega
const AMBIENT_ENERGY_DAY := 1.0
const SUN_ENERGY := 1.1
const MOON_ENERGY := 0.10

# --- lanterna ---
const FLASH_ENERGY := 7.0
const FLASH_ANGLE := 26.0
const FLASH_RANGE := 15.0

# A visão do jogador (alcance, cone) agora mora no Sim, porque virou
# jogabilidade quando passou a decidir coisas. O cliente só consulta:
#   GameServer.state.sight(player)     -> Vector2(alcance, meio-ângulo)
#   GameServer.state.can_see(player, x, z) -> bool
const SIGHT_MEMORY := 0.9        # segundos que a silhueta ainda aparece
const SIGHT_FADE := 9.0

# --- mira ---
# O ângulo só é enviado quando muda mais que isto. Sem essa quantização,
# mira de mouse viraria uma mensagem por frame — o custo de rede que o
# lock de alvo evitava.
const AIM_SEND_THRESHOLD := 0.026     # ~1.5 graus
const AIM_PLANE_Y := 1.0              # mira na altura do peito, não do chão
const AIM_MARKER_COLOR := Color(0.95, 0.90, 0.55)

# --- sangue ---
const BLOOD_POOL := 56           # manchas reutilizadas em círculo
const BLOOD_FADE_TIME := 150.0   # segundos até a mancha desaparecer
const BLOOD_COLOR := Color(0.30, 0.02, 0.03)
const DRIP_HEALTH := 60.0        # abaixo disso você começa a pingar
const DRIP_INTERVAL := 0.45      # segundos entre gotas, andando
const ALIEN_BLOOD := Color(0.10, 0.32, 0.16)   # sangue do bicho: outra cor

# --- golpe ---
const SWING_TIME := 0.16         # duração da animação do golpe do jogador
const ALIEN_SWING_TIME := 0.20   # duração da investida do alien

# --- alien ---
const ALIEN_HEIGHT := 2.1        # mais alto que o sobrevivente, de propósito
const ALIEN_BODY := Color(0.16, 0.13, 0.20)
const ALIEN_GLOW := Color(0.85, 0.20, 0.25)

const ITEM_COLORS := {
	"agua_garrafa": Color(0.30, 0.62, 0.88),
	"agua_lata": Color(0.45, 0.72, 0.90),
	"lata_feijao": Color(0.72, 0.45, 0.25),
	"lata_sardinha": Color(0.60, 0.58, 0.40),
	"barra_cereal": Color(0.85, 0.70, 0.35),
	"refrigerante": Color(0.80, 0.30, 0.35),
	"pilha": Color(0.35, 0.85, 0.55),
	"pedra": Color(0.52, 0.52, 0.55),
	"madeira": Color(0.55, 0.38, 0.22),
	"faca": Color(0.70, 0.72, 0.78),
	"bastao": Color(0.55, 0.40, 0.24),
	"pe_de_cabra": Color(0.80, 0.35, 0.20),
	"machado": Color(0.62, 0.66, 0.72),
}

@onready var _player_mesh: Node3D = $Player
@onready var _camera: Camera3D = $Camera3D
@onready var _sun: DirectionalLight3D = $DirectionalLight3D

var _item_nodes: Array = []
var _alien_nodes: Array = []
var _alien_body_mats: Array = []
var _alien_glow_mats: Array = []
var _alien_fade: Array = []      # 0 = invisível, 1 = visível
var _alien_memory: Array = []    # segundos restantes de "última vez visto"
var _zoom_target := 14.0
var _camera_offset := Vector3(10.0, 10.0, 10.0)

# sangue
var _blood_nodes: Array = []
var _blood_mats: Array = []
var _blood_life: Array = []
var _blood_next := 0
var _spurt: GPUParticles3D
var _drip_timer := 0.0
var _last_event_id := 0
var _aim_marker: MeshInstance3D
var _aim_angle := 0.0
var _aim_sent := 999.0
var _blood_base: Array = []      # cor original de cada mancha
var _swing_bar: MeshInstance3D
var _swing_mat: StandardMaterial3D
var _swing_timer := 0.0
var _guard_bar: MeshInstance3D
var _guard_mat: StandardMaterial3D
var _block_flash := 0.0
var _structure_nodes: Array = []   # índice acompanha state.structures
var _fire_lights: Array = []
var _wall_nodes: Array = []
var _wall_mats: Array = []
var _wall_alpha: Array = []
var _canopy_mats: Array = []    # um por árvore: precisam desvanecer separadas
var _canopy_nodes: Array = []
var _tree_alpha: Array = []
var _ghost: Node3D
var _ghost_mat: StandardMaterial3D
var _ghost_pos := Vector3.ZERO
var _ghost_valid := false
var _alien_lunge: Array = []     # 0..1, animação da investida
var _alien_torsos: Array = []
var _alien_eyes: Array = []
var _env: Environment
var _vision_mat: ShaderMaterial
var _flashlight: SpotLight3D
var _flicker := 1.0


func _ready() -> void:
	_zoom_target = _camera.size

	# Aplica a rotação isométrica e calcula o offset COERENTE com ela.
	# A câmera do Godot olha ao longo de -Z, então ela fica em +basis.z
	# em relação ao alvo. Errar este sinal joga a câmera pra baixo do chão.
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.rotation = Vector3(-CAMERA_PITCH, CAMERA_YAW, 0.0)

	_camera_offset = Vector3(
		sin(CAMERA_YAW) * cos(CAMERA_PITCH),
		sin(CAMERA_PITCH),
		cos(CAMERA_YAW) * cos(CAMERA_PITCH)
	) * CAMERA_DIST

	# já começa enquadrada, sem deslizar no primeiro frame
	_camera.position = _camera_offset

	_build_environment()
	_build_vision_overlay()
	_build_flashlight()
	_build_ghost()
	_build_forest()
	_build_walls()
	_build_items()
	_build_aliens()
	_build_blood()
	_build_aim_marker()
	_build_swing_bar()
	_build_guard_bar()


# Cria o ambiente por código: menos nós pra montar na mão e um só lugar
# controlando a atmosfera. Se você tiver um WorldEnvironment na cena, apague.
func _build_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	# Preto: além da borda do chão existe o vazio, não céu. Isso também dá um
	# limite visual claro pro mundo, sem precisar de cerca ou parede invisível.
	_env.background_color = Color.BLACK
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = AMBIENT_NIGHT
	_env.ambient_light_energy = AMBIENT_ENERGY_NIGHT

	_env.fog_enabled = true
	_env.fog_density = 0.035
	_env.fog_light_color = SKY_NIGHT

	# um toque de bloom faz a lanterna e os itens brilharem no escuro
	_env.glow_enabled = true
	_env.glow_intensity = 0.5
	_env.glow_bloom = 0.10

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = _env
	add_child(we)

	_sun.shadow_enabled = true


# Camada de pós-processamento que embaça sutilmente o que está fora do cone.
# Fica em layer 0; o HUD sobe pra layer 1 e não é afetado.
func _build_vision_overlay() -> void:
	var shader := load("res://scripts/vision_overlay.gdshader")
	if shader == null:
		push_warning("vision_overlay.gdshader não encontrado — cone de visão sem efeito")
		return

	_vision_mat = ShaderMaterial.new()
	_vision_mat.shader = shader

	var rect := ColorRect.new()
	rect.name = "VisionOverlay"
	rect.material = _vision_mat
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var layer := CanvasLayer.new()
	layer.name = "VisionLayer"
	layer.layer = 0
	layer.add_child(rect)
	add_child(layer)


# A lanterna é filha do Player, então acompanha posição E rotação de graça.
func _build_flashlight() -> void:
	_flashlight = SpotLight3D.new()
	_flashlight.name = "Flashlight"
	_flashlight.position = Vector3(0.0, 1.45, -0.10)
	_flashlight.rotation_degrees = Vector3(-8.0, 0.0, 0.0)  # levemente pra baixo
	_flashlight.light_color = Color(1.0, 0.96, 0.85)
	_flashlight.light_energy = FLASH_ENERGY
	_flashlight.spot_range = FLASH_RANGE
	_flashlight.spot_angle = FLASH_ANGLE
	_flashlight.spot_angle_attenuation = 1.2
	_flashlight.shadow_enabled = true
	_flashlight.visible = false
	_player_mesh.add_child(_flashlight)


# Prévia de construção: cilindro translúcido que segue o cursor.
# Verde = posição válida, vermelho = inválida. Quem decide a validade é o Sim
# (can_place), então a cor nunca mente sobre o que vai acontecer.
func _build_ghost() -> void:
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.albedo_color = Color(0.35, 0.95, 0.45, 0.40)
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.emission_enabled = true
	_ghost_mat.emission = Color(0.35, 0.95, 0.45)
	_ghost_mat.emission_energy_multiplier = 0.8

	_ghost = Node3D.new()
	_ghost.name = "BuildGhost"
	_ghost.visible = false
	add_child(_ghost)

	# disco na base, marcando a área que vai ocupar
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 0.06
	disc.mesh = cyl
	disc.material_override = _ghost_mat
	disc.position = Vector3(0, 0.04, 0)
	_ghost.add_child(disc)

	# volume, pra dar noção de altura
	var body := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.08
	cone.bottom_radius = 0.34
	cone.height = 0.62
	body.mesh = cone
	body.material_override = _ghost_mat
	body.position = Vector3(0, 0.35, 0)
	_ghost.add_child(body)


# Onde o cursor toca o CHÃO (plano y=0), limitado ao alcance do jogador.
func _ground_cursor(p) -> Vector3:
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var origin: Vector3 = _camera.project_ray_origin(mouse)
	var dir: Vector3 = _camera.project_ray_normal(mouse)

	var hit := Vector3(p.x, 0.0, p.z)
	if absf(dir.y) > 0.0001:
		var t: float = -origin.y / dir.y
		hit = origin + dir * t
		hit.y = 0.0

	# limita ao alcance: assim a prévia nunca some pra longe
	var from_player := Vector2(hit.x - p.x, hit.z - p.z)
	var reach: float = Sim.BUILD_REACH - 0.05
	if from_player.length() > reach:
		from_player = from_player.normalized() * reach
		hit = Vector3(p.x + from_player.x, 0.0, p.z + from_player.y)

	return hit


func _update_ghost(s, p) -> void:
	if p.pending_build == "" or not p.alive:
		_ghost.visible = false
		return

	_ghost_pos = _ground_cursor(p)

	var recipe: Dictionary = Sim.RECIPES.get(p.pending_build, {})
	var struct_kind: String = recipe.get("builds", "")
	_ghost_valid = Sim.can_place(s, p, struct_kind, _ghost_pos.x, _ghost_pos.z)

	_ghost.visible = true
	_ghost.position = _ghost_pos

	var c := Color(0.35, 0.95, 0.45) if _ghost_valid else Color(0.95, 0.30, 0.25)
	_ghost_mat.albedo_color = Color(c.r, c.g, c.b, 0.40)
	_ghost_mat.emission = c


# A mata em volta da clareira.
#
# As copas seguem a MESMA regra das paredes: desvanecem quando escondem o
# personagem. Antes elas usavam um shader com recorte local, mas em cones com
# face interna visível aquilo produzia manchas escuras que se mexiam ao andar.
# Uma regra só no jogo inteiro é melhor que duas com artefatos.
#
# O tronco é opaco e compartilha material (é fino, quase nunca atrapalha).
# Cada COPA tem material próprio, porque desvanece individualmente.
func _build_forest() -> void:
	var trees = GameServer.state.trees
	if trees.is_empty():
		return

	var container := Node3D.new()
	container.name = "Forest"
	add_child(container)

	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.20, 0.15, 0.11)
	trunk_mat.roughness = 0.9

	var canopy_colors := [
		Color(0.10, 0.20, 0.12),
		Color(0.13, 0.25, 0.14),
		Color(0.09, 0.17, 0.11),
	]

	for t in trees:
		var root := Node3D.new()
		root.position = Vector3(t.x, 0.0, t.z)
		container.add_child(root)

		var trunk := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = t.radius * 0.8
		tm.bottom_radius = t.radius * 1.15
		tm.height = t.height
		trunk.mesh = tm
		trunk.material_override = trunk_mat
		trunk.position = Vector3(0, t.height * 0.5, 0)
		root.add_child(trunk)

		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = canopy_colors[t.variant]
		cmat.roughness = 0.95
		# nasce OPACA; _set_transparency() liga o alpha só durante o fade
		cmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY

		# uma copa por árvore, agrupando as duas camadas de cone: assim um
		# único material controla o desvanecimento da árvore toda
		var canopy := Node3D.new()
		root.add_child(canopy)

		var lower := MeshInstance3D.new()
		var lc := CylinderMesh.new()
		lc.top_radius = t.canopy * 0.45
		lc.bottom_radius = t.canopy
		lc.height = t.height * 0.55
		lower.mesh = lc
		lower.material_override = cmat
		lower.position = Vector3(0, t.height * 0.72, 0)
		canopy.add_child(lower)

		var upper := MeshInstance3D.new()
		var uc := CylinderMesh.new()
		uc.top_radius = 0.0
		uc.bottom_radius = t.canopy * 0.62
		uc.height = t.height * 0.42
		upper.mesh = uc
		upper.material_override = cmat
		upper.position = Vector3(0, t.height * 1.05, 0)
		canopy.add_child(upper)

		_canopy_mats.append(cmat)
		_canopy_nodes.append(canopy)
		_tree_alpha.append(1.0)


func _build_walls() -> void:
	var container := Node3D.new()
	container.name = "Walls"
	add_child(container)

	# Um material POR PAREDE: elas precisam desvanecer individualmente.
	for wall in GameServer.state.walls:
		# obstáculo baixo desenhado baixo: o jogador precisa VER que dá pra pular
		var h: float = 0.75 if wall.low else WALL_HEIGHT

		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.30, 0.34, 0.30) if wall.low \
			else Color(0.38, 0.38, 0.40)
		# nasce OPACA; _set_transparency() liga o alpha só durante o fade
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY

		var mesh := BoxMesh.new()
		mesh.size = Vector3(wall.w, h, wall.d)

		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = mat
		node.position = Vector3(
			wall.x + wall.w * 0.5,
			h * 0.5,
			wall.z + wall.d * 0.5
		)
		container.add_child(node)

		_wall_nodes.append(node)
		_wall_mats.append(mat)
		_wall_alpha.append(1.0)


func _build_items() -> void:
	var container := Node3D.new()
	container.name = "Items"
	add_child(container)

	for it in GameServer.state.items:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.22, 0.28, 0.22)

		var mat := StandardMaterial3D.new()
		mat.albedo_color = ITEM_COLORS.get(it.kind, Color(0.8, 0.8, 0.8))
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = 0.6

		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = mat
		node.position = Vector3(it.x, 0.14, it.z)
		container.add_child(node)
		_item_nodes.append(node)


# Silhueta alta e magra, escura, com olhos brilhando. O brilho é essencial:
# sem ele o alien é invisível à noite e a morte parece injusta.
func _build_aliens() -> void:
	var container := Node3D.new()
	container.name = "Aliens"
	add_child(container)

	for _a in GameServer.state.aliens:
		var root := Node3D.new()

		var body_mat := StandardMaterial3D.new()
		body_mat.albedo_color = ALIEN_BODY
		# nasce OPACO; _set_transparency() liga o alpha só durante o fade

		var glow_mat := StandardMaterial3D.new()
		glow_mat.albedo_color = ALIEN_GLOW
		glow_mat.emission_enabled = true
		glow_mat.emission = ALIEN_GLOW
		glow_mat.emission_energy_multiplier = 3.0

		var eyes: Array = []

		# tronco alongado
		var torso := MeshInstance3D.new()
		var torso_mesh := CapsuleMesh.new()
		torso_mesh.radius = 0.22
		torso_mesh.height = 1.30
		torso.mesh = torso_mesh
		torso.material_override = body_mat
		torso.position = Vector3(0, 1.25, 0)
		root.add_child(torso)

		# cabeça
		var head := MeshInstance3D.new()
		var head_mesh := SphereMesh.new()
		head_mesh.radius = 0.17
		head_mesh.height = 0.34
		head.mesh = head_mesh
		head.material_override = body_mat
		head.position = Vector3(0, ALIEN_HEIGHT - 0.15, 0)
		root.add_child(head)

		# pernas finas
		for side in [-1.0, 1.0]:
			var leg := MeshInstance3D.new()
			var leg_mesh := BoxMesh.new()
			leg_mesh.size = Vector3(0.10, 0.62, 0.12)
			leg.mesh = leg_mesh
			leg.material_override = body_mat
			leg.position = Vector3(0.10 * side, 0.31, 0)
			root.add_child(leg)

		# olhos — no -Z, então indicam pra onde ele está olhando
		for side in [-1.0, 1.0]:
			var eye := MeshInstance3D.new()
			var eye_mesh := SphereMesh.new()
			eye_mesh.radius = 0.045
			eye_mesh.height = 0.09
			eye.mesh = eye_mesh
			eye.material_override = glow_mat
			eye.position = Vector3(0.065 * side, ALIEN_HEIGHT - 0.14, -0.15)
			root.add_child(eye)
			eyes.append(eye)

		container.add_child(root)
		_alien_nodes.append(root)
		_alien_body_mats.append(body_mat)
		_alien_glow_mats.append(glow_mat)
		_alien_fade.append(0.0)
		_alien_memory.append(0.0)
		_alien_lunge.append(0.0)
		_alien_torsos.append(torso)
		_alien_eyes.append(eyes)
		root.visible = false


# Placa transversal à frente do corpo: a guarda erguida. Fica visível só
# enquanto guardando, e pisca ao aparar um golpe.
func _build_guard_bar() -> void:
	_guard_mat = StandardMaterial3D.new()
	_guard_mat.albedo_color = Color(0.55, 0.70, 0.95, 0.40)
	_guard_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_guard_mat.emission_enabled = true
	_guard_mat.emission = Color(0.55, 0.75, 1.0)
	_guard_mat.emission_energy_multiplier = 0.6

	var plate := BoxMesh.new()
	plate.size = Vector3(0.72, 0.52, 0.07)

	_guard_bar = MeshInstance3D.new()
	_guard_bar.name = "GuardBar"
	_guard_bar.mesh = plate
	_guard_bar.material_override = _guard_mat
	_guard_bar.position = Vector3(0.0, 1.15, -0.36)
	_guard_bar.visible = false
	_player_mesh.add_child(_guard_bar)


# Barra que representa o golpe. Filha do Player, então acompanha o giro.
# Recuada e translúcida durante a preparação (telegrafo), varre no acerto.
func _build_swing_bar() -> void:
	_swing_mat = StandardMaterial3D.new()
	_swing_mat.albedo_color = Color(0.85, 0.85, 0.90, 0.35)
	_swing_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_swing_mat.emission_enabled = true
	_swing_mat.emission = Color(0.9, 0.9, 1.0)
	_swing_mat.emission_energy_multiplier = 0.8

	var bar := BoxMesh.new()
	bar.size = Vector3(0.10, 0.06, 0.95)

	_swing_bar = MeshInstance3D.new()
	_swing_bar.name = "SwingBar"
	_swing_bar.mesh = bar
	_swing_bar.material_override = _swing_mat
	_swing_bar.position = Vector3(0.0, 1.15, -0.45)
	_swing_bar.visible = false
	_player_mesh.add_child(_swing_bar)


# Marcador discreto no ponto de mira. Sem ele a mira livre fica imprecisa.
func _build_aim_marker() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(AIM_MARKER_COLOR.r, AIM_MARKER_COLOR.g,
		AIM_MARKER_COLOR.b, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = AIM_MARKER_COLOR
	mat.emission_energy_multiplier = 1.2

	var torus := TorusMesh.new()
	torus.inner_radius = 0.14
	torus.outer_radius = 0.19

	_aim_marker = MeshInstance3D.new()
	_aim_marker.name = "AimMarker"
	_aim_marker.mesh = torus
	_aim_marker.material_override = mat
	add_child(_aim_marker)


# Pool de manchas + um emissor de partículas. As manchas usam material
# NORMAL (não unshaded) de propósito: só aparecem quando iluminadas. Passar a
# lanterna e encontrar o próprio sangue é melhor que sangue brilhando no escuro.
func _build_blood() -> void:
	var container := Node3D.new()
	container.name = "Blood"
	add_child(container)

	for _i in BLOOD_POOL:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(BLOOD_COLOR.r, BLOOD_COLOR.g, BLOOD_COLOR.b, 0.0)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.25          # sangue é úmido, reflete um pouco
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED

		var quad := QuadMesh.new()
		quad.size = Vector2(0.5, 0.5)

		var node := MeshInstance3D.new()
		node.mesh = quad
		node.material_override = mat
		node.rotation_degrees.x = -90.0    # deitado no chão
		node.visible = false
		container.add_child(node)

		_blood_nodes.append(node)
		_blood_mats.append(mat)
		_blood_life.append(0.0)
		_blood_base.append(BLOOD_COLOR)

	# jorro no impacto
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 58.0
	pm.initial_velocity_min = 1.6
	pm.initial_velocity_max = 3.8
	pm.gravity = Vector3(0.0, -9.8, 0.0)
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	pm.color = BLOOD_COLOR

	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = BLOOD_COLOR
	drop_mat.roughness = 0.2

	var drop := SphereMesh.new()
	drop.radius = 0.035
	drop.height = 0.07
	drop.material = drop_mat

	_spurt = GPUParticles3D.new()
	_spurt.name = "BloodSpurt"
	_spurt.process_material = pm
	_spurt.draw_pass_1 = drop
	_spurt.amount = 22
	_spurt.lifetime = 1.0
	_spurt.one_shot = true
	_spurt.explosiveness = 1.0
	_spurt.emitting = false
	container.add_child(_spurt)


# Coloca uma mancha no chão, reaproveitando a pool.
func _spawn_stain(x: float, z: float, size: float,
		color: Color = BLOOD_COLOR) -> void:
	if _blood_nodes.is_empty():
		return

	var i: int = _blood_next
	_blood_next = (_blood_next + 1) % _blood_nodes.size()

	var node: MeshInstance3D = _blood_nodes[i]
	var mesh: QuadMesh = node.mesh
	mesh.size = Vector2(size, size) * randf_range(0.8, 1.25)

	node.position = Vector3(x, 0.02, z)      # levemente acima do chão
	node.rotation_degrees = Vector3(-90.0, 0.0, randf_range(0.0, 360.0))
	node.visible = true

	_blood_base[i] = color
	_blood_life[i] = BLOOD_FADE_TIME


# Consome a fila de eventos do servidor. Cada consumidor guarda o próprio
# índice, então o HUD pode ler os mesmos eventos sem conflito.
func _consume_events(s) -> void:
	for e in s.events:
		if e.id <= _last_event_id:
			continue
		_last_event_id = e.id

		match e.type:
			"hit":
				_spurt.position = Vector3(e.x, 1.0, e.z)
				_spurt.restart()
				_spawn_stain(e.x, e.z, 0.55)
				_trigger_lunge(s, e.x, e.z)
			"death":
				# poça maior, e algumas manchas em volta
				_spawn_stain(e.x, e.z, 1.4)
				for _k in 5:
					_spawn_stain(
						e.x + randf_range(-0.9, 0.9),
						e.z + randf_range(-0.9, 0.9),
						0.5
					)
			"alien_hit":
				_swing_timer = SWING_TIME
				_spurt.position = Vector3(e.x, 1.2, e.z)
				_spurt.restart()
				_spawn_stain(e.x, e.z, 0.5, ALIEN_BLOOD)
			"alien_death":
				_swing_timer = SWING_TIME
				_spawn_stain(e.x, e.z, 1.5, ALIEN_BLOOD)
				for _k in 4:
					_spawn_stain(
						e.x + randf_range(-0.8, 0.8),
						e.z + randf_range(-0.8, 0.8),
						0.6, ALIEN_BLOOD
					)
			"swing_miss", "weapon_break":
				_swing_timer = SWING_TIME
			"block":
				_block_flash = 0.22
				_trigger_lunge(s, e.x, e.z)
			"alien_miss":
				_trigger_lunge(s, e.x, e.z)


func _update_blood(p, delta: float) -> void:
	# --- desbotar as manchas ---
	for i in _blood_nodes.size():
		var life: float = _blood_life[i]
		if life <= 0.0:
			continue
		life -= delta
		_blood_life[i] = life

		var node: MeshInstance3D = _blood_nodes[i]
		if life <= 0.0:
			node.visible = false
			continue

		var mat: StandardMaterial3D = _blood_mats[i]
		var c: Color = _blood_base[i]
		# fica opaco no começo e desbota no fim da vida
		c.a = clampf(life / (BLOOD_FADE_TIME * 0.35), 0.0, 0.9)
		mat.albedo_color = c

	# --- trilha de gotas quando ferido ---
	# CANDIDATO A VIRAR MECÂNICA: se um dia o alien rastrear sangue, isto
	# sai daqui e vai pro Sim, porque passa a afetar o mundo.
	if not p.alive or p.health >= DRIP_HEALTH:
		return

	var moving: bool = absf(p.vx) + absf(p.vz) > 0.002
	if not moving:
		return

	_drip_timer -= delta
	if _drip_timer <= 0.0:
		# quanto mais ferido, mais frequente
		var severity: float = 1.0 - (p.health / DRIP_HEALTH)
		_drip_timer = DRIP_INTERVAL * lerpf(1.4, 0.45, severity)
		_spawn_stain(
			p.x + randf_range(-0.12, 0.12),
			p.z + randf_range(-0.12, 0.12),
			lerpf(0.12, 0.26, severity)
		)


func _input(event: InputEvent) -> void:
	if not GameServer.state.player.alive:
		return

	var p_state = GameServer.state.player

	# --- modo de posicionamento: o clique escolhe o lugar ---
	if p_state.pending_build != "":
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				if _ghost_valid:
					GameServer.submit(Sim.StartBuildCommand.new(
						p_state.pending_build, _ghost_pos.x, _ghost_pos.z))
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				GameServer.submit(Sim.SelectBuildCommand.new(""))
			return

		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			GameServer.submit(Sim.SelectBuildCommand.new(""))
			return

	# --- botão esquerdo golpeia (o direito ficou livre) ---
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			GameServer.submit(Sim.AttackCommand.new())

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_target = clampf(_zoom_target / ZOOM_STEP, ZOOM_MIN, ZOOM_MAX)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_target = clampf(_zoom_target * ZOOM_STEP, ZOOM_MIN, ZOOM_MAX)

	# teclas 1-5 consomem o slot do inventário (provisório)
	if event is InputEventKey and event.pressed and not event.echo:
		var slot := -1
		match event.keycode:
			KEY_1: slot = 0
			KEY_2: slot = 1
			KEY_3: slot = 2
			KEY_4: slot = 3
			KEY_5: slot = 4
		if slot >= 0:
			if Input.is_action_pressed("drop"):
				GameServer.submit(Sim.DropCommand.new(slot))
			else:
				GameServer.submit(Sim.ConsumeCommand.new(slot))


# Telegrafo durante a preparação, varredura no acerto. Ler o estado do Sim
# aqui é o que mantém a animação sincronizada com a regra.
# Converte o cursor num ângulo de mundo e envia — mas só quando muda o
# suficiente. Raio da câmera contra o plano da altura do peito.
func _update_aim(p) -> void:
	if not p.alive:
		_aim_marker.visible = false
		return
	_aim_marker.visible = true

	var mouse: Vector2 = get_viewport().get_mouse_position()
	var origin: Vector3 = _camera.project_ray_origin(mouse)
	var dir: Vector3 = _camera.project_ray_normal(mouse)

	if absf(dir.y) < 0.0001:
		return

	var t: float = (AIM_PLANE_Y - origin.y) / dir.y
	var hit: Vector3 = origin + dir * t

	_aim_marker.position = Vector3(hit.x, 0.04, hit.z)

	var ddx: float = hit.x - p.x
	var ddz: float = hit.z - p.z
	if ddx * ddx + ddz * ddz < 0.04:      # cursor sobre o próprio corpo
		return

	_aim_angle = atan2(-ddx, -ddz)

	# QUANTIZAÇÃO: só manda se mudou o suficiente
	if absf(angle_difference(_aim_sent, _aim_angle)) > AIM_SEND_THRESHOLD:
		_aim_sent = _aim_angle
		GameServer.submit(Sim.AimCommand.new(_aim_angle))


# Dispara a investida no alien mais próximo do ponto do evento. Os eventos
# de acerto carregam a posição do JOGADOR, então procuramos quem estava perto.
func _trigger_lunge(s, x: float, z: float) -> void:
	var best := -1
	var best_d := 4.0
	for i in s.aliens.size():
		var a = s.aliens[i]
		if not a.alive:
			continue
		var d: float = sqrt(pow(a.x - x, 2.0) + pow(a.z - z, 2.0))
		if d < best_d:
			best_d = d
			best = i
	if best >= 0:
		_alien_lunge[best] = ALIEN_SWING_TIME


# Telegrafo e investida. Durante a preparação o corpo se RECOLHE e os olhos
# brilham forte — é o aviso visual que torna aparar uma reação, não uma aposta.
func _update_alien_anim(s, delta: float) -> void:
	for i in _alien_nodes.size():
		var a = s.aliens[i]
		var torso: MeshInstance3D = _alien_torsos[i]
		var eyes: Array = _alien_eyes[i]
		var glow: StandardMaterial3D = _alien_glow_mats[i]

		if not a.alive:
			continue

		var lunge: float = _alien_lunge[i]

		if lunge > 0.0:
			# INVESTIDA: lança o corpo pra frente e volta
			lunge = maxf(0.0, lunge - delta)
			_alien_lunge[i] = lunge
			var k: float = 1.0 - (lunge / ALIEN_SWING_TIME)     # 0 -> 1
			var punch: float = sin(k * PI)                      # sobe e desce
			torso.position.z = -0.55 * punch
			torso.rotation.x = deg_to_rad(-22.0 * punch)
			glow.emission_energy_multiplier = 3.0 + 4.0 * punch

		elif a.is_winding_up():
			# PREPARAÇÃO: recolhe o corpo e acende os olhos
			var w: float = 1.0 - exp(-14.0 * delta)
			torso.position.z = lerpf(torso.position.z, 0.26, w)
			torso.rotation.x = lerpf(torso.rotation.x, deg_to_rad(16.0), w)
			glow.emission_energy_multiplier = lerpf(
				glow.emission_energy_multiplier, 11.0, w)
			for eye in eyes:
				eye.scale = eye.scale.lerp(Vector3(1.5, 1.5, 1.5), w)

		else:
			# repouso
			var w: float = 1.0 - exp(-9.0 * delta)
			torso.position.z = lerpf(torso.position.z, 0.0, w)
			torso.rotation.x = lerpf(torso.rotation.x, 0.0, w)
			glow.emission_energy_multiplier = lerpf(
				glow.emission_energy_multiplier, 3.0, w)
			for eye in eyes:
				eye.scale = eye.scale.lerp(Vector3.ONE, w)


func _update_guard(p, delta: float) -> void:
	_block_flash = maxf(0.0, _block_flash - delta)

	if not p.guarding:
		_guard_bar.visible = false
		return

	_guard_bar.visible = true

	# pisca branco ao aparar
	if _block_flash > 0.0:
		var k: float = _block_flash / 0.22
		_guard_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.35 + 0.55 * k)
		_guard_mat.emission_energy_multiplier = 0.6 + 3.0 * k
	else:
		_guard_mat.albedo_color = Color(0.55, 0.70, 0.95, 0.40)
		_guard_mat.emission_energy_multiplier = 0.6


func _update_swing(p, delta: float) -> void:
	if _swing_timer > 0.0:
		_swing_timer = maxf(0.0, _swing_timer - delta)
		var k: float = 1.0 - (_swing_timer / SWING_TIME)   # 0 -> 1
		_swing_bar.visible = true
		_swing_bar.rotation.y = lerpf(-1.25, 1.25, k)
		_swing_mat.albedo_color = Color(0.95, 0.95, 1.0, lerpf(0.75, 0.0, k))
		return

	if p.attack_state == "windup":
		# arma recuada, translúcida: o alien "vê" que vem golpe
		_swing_bar.visible = true
		_swing_bar.rotation.y = -1.25
		_swing_mat.albedo_color = Color(0.85, 0.85, 0.90, 0.22)
	else:
		_swing_bar.visible = false


func _process(delta: float) -> void:
	# estado lido no começo: o bloco de INPUT também precisa consultá-lo
	var s = GameServer.state
	var p = s.player

	# ---------------- INPUT ----------------
	var raw := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if raw != Vector2.ZERO:
		var dir := raw.rotated(-CAMERA_YAW)
		var sprint := Input.is_action_pressed("sprint")
		GameServer.submit(Sim.MoveCommand.new(dir.x, dir.y, sprint))

	if Input.is_action_just_pressed("sleep"):
		GameServer.submit(Sim.ToggleSleepCommand.new())

	if Input.is_action_just_pressed("pickup"):
		GameServer.submit(Sim.PickUpCommand.new())

	if Input.is_action_just_pressed("jump"):
		GameServer.submit(Sim.JumpCommand.new())

	if Input.is_action_just_pressed("sit"):
		GameServer.submit(Sim.ToggleSitCommand.new())

	if Input.is_action_just_pressed("flashlight"):
		GameServer.submit(Sim.ToggleFlashlightCommand.new())

	# guarda enquanto o botão direito estiver segurado
	# (no modo de posicionamento o direito cancela, então não guarda)
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) \
			and p.pending_build == "":
		GameServer.submit(Sim.GuardCommand.new())

	# ---------------- RENDER ----------------
	var t: float = GameServer.tick_progress()
	var ix: float = lerpf(GameServer.prev_x, p.x, t)
	var iz: float = lerpf(GameServer.prev_z, p.z, t)
	if p.alive:
		# jump_height vem da simulação (0..1) e vira arco visual
		var y: float = p.jump_height * Sim.JUMP_HEIGHT
		_player_mesh.position = Vector3(ix, y, iz)

		# sentado: encolhe o corpo, sem trocar de modelo
		var sit_w: float = 1.0 - exp(-10.0 * delta)
		var target_scale: float = 0.62 if p.sitting else 1.0
		_player_mesh.scale.y = lerpf(_player_mesh.scale.y, target_scale, sit_w)
	else:
		_player_mesh.position.x = ix
		_player_mesh.position.z = iz

	if p.alive:
		var weight: float = 1.0 - exp(-TURN_SHARPNESS * delta)
		_player_mesh.rotation.y = lerp_angle(_player_mesh.rotation.y, p.facing, weight)
		_player_mesh.rotation.x = 0.0
		_player_mesh.rotation.z = 0.0
	else:
		# tomba de lado e afunda um pouco: o corpo cai no chão
		var dw: float = 1.0 - exp(-5.0 * delta)
		_player_mesh.rotation.z = lerpf(_player_mesh.rotation.z,
			deg_to_rad(-84.0), dw)
		_player_mesh.position.y = lerpf(_player_mesh.position.y, 0.30, dw)

	var zw: float = 1.0 - exp(-ZOOM_SMOOTH * delta)
	_camera.size = lerpf(_camera.size, _zoom_target, zw)

	# A câmera acompanha o personagem. Tem que vir ANTES do shader do cone,
	# senão os uniforms usam a posição do frame anterior e o efeito descola.
	# mira na altura do peito: com os pés como alvo, o corpo fica na metade
	# de baixo da tela em vez de centralizado
	var cam_target := Vector3(ix, 0.9, iz) + _camera_offset
	var cw: float = 1.0 - exp(-CAMERA_FOLLOW * delta)
	_camera.position = _camera.position.lerp(cam_target, cw)

	_update_aim(p)
	_update_swing(p, delta)
	_update_guard(p, delta)
	_update_alien_anim(s, delta)
	_consume_events(s)
	_update_blood(p, delta)
	_update_ghost(s, p)
	_update_wall_fade(s, p, ix, iz, delta)
	_sync_items()
	_sync_structures(delta)
	_sync_aliens(t, delta)
	_update_vision_overlay(s, p, ix, iz)
	_update_daylight(s)
	_update_flashlight(p, delta)


# Traduz o daylight() da simulação em atmosfera. Nada aqui volta pro Sim.
func _update_daylight(s) -> void:
	var d: float = s.daylight()

	# tinge de laranja nas transições: pico em daylight ~0.5
	var transition := 1.0 - absf(d - 0.5) * 2.0
	transition = clampf(transition, 0.0, 1.0)

	var sky := SKY_NIGHT.lerp(SKY_DAY, d)
	sky = sky.lerp(SKY_DUSK, transition * 0.55)

	# o fundo continua PRETO; só a névoa acompanha a hora, então o chão
	# se dissolve no vazio em vez de terminar numa borda dura
	_env.fog_light_color = sky.darkened(0.45)
	_env.fog_density = lerpf(0.045, 0.012, d)

	_env.ambient_light_color = AMBIENT_NIGHT.lerp(AMBIENT_DAY, d)
	_env.ambient_light_energy = lerpf(AMBIENT_ENERGY_NIGHT, AMBIENT_ENERGY_DAY, d)

	# o sol vira lua: cor e intensidade mudam, e o ângulo acompanha a hora
	_sun.light_color = MOON_COLOR.lerp(SUN_COLOR, d)
	_sun.light_energy = lerpf(MOON_ENERGY, SUN_ENERGY, d)
	_sun.rotation_degrees.x = lerpf(-20.0, -62.0, d)


func _update_flashlight(p, delta: float) -> void:
	_flashlight.visible = p.flashlight_on

	if not p.flashlight_on:
		return

	# pilha acabando: a luz falha. Puro visual, mas dá pânico.
	var target := 1.0
	if p.battery < Sim.BATTERY_LOW:
		var severity: float = 1.0 - (p.battery / Sim.BATTERY_LOW)
		if randf() < 0.06 + severity * 0.10:
			target = randf_range(0.15, 0.6)

	_flicker = lerpf(_flicker, target, 1.0 - exp(-22.0 * delta))
	_flashlight.light_energy = FLASH_ENERGY * _flicker


func _sync_aliens(t: float, delta: float) -> void:
	var s = GameServer.state
	var p = s.player
	var aliens = s.aliens

	for i in _alien_nodes.size():
		var a = aliens[i]
		var node: Node3D = _alien_nodes[i]

		# posição e giro continuam atualizando mesmo invisível: quando ele
		# reaparece, está no lugar certo, não no último ponto visto
		node.position = Vector3(
			lerpf(a.prev_x, a.x, t),
			0.0,
			lerpf(a.prev_z, a.z, t)
		)
		if a.alive:
			var w: float = 1.0 - exp(-8.0 * delta)
			node.rotation.y = lerp_angle(node.rotation.y, a.facing, w)
			node.rotation.x = 0.0
		else:
			# cadáver: tomba no chão e os olhos apagam
			node.rotation.x = lerpf(node.rotation.x, deg_to_rad(-78.0),
				1.0 - exp(-6.0 * delta))
			var gm: StandardMaterial3D = _alien_glow_mats[i]
			gm.emission_energy_multiplier = 0.0

		# --- campo de visão ---
		var mem: float = _alien_memory[i]
		if s.can_see(p, a.x, a.z):
			mem = SIGHT_MEMORY
		else:
			mem = maxf(0.0, mem - delta)
		_alien_memory[i] = mem

		var target: float = 1.0 if mem > 0.0 else 0.0
		var fw: float = 1.0 - exp(-SIGHT_FADE * delta)
		var fade: float = lerpf(_alien_fade[i], target, fw)
		_alien_fade[i] = fade

		node.visible = fade > 0.01
		if node.visible:
			var body: StandardMaterial3D = _alien_body_mats[i]
			var glow: StandardMaterial3D = _alien_glow_mats[i]
			var bc: Color = body.albedo_color
			bc.a = fade
			body.albedo_color = bc
			var gc: Color = glow.albedo_color
			gc.a = fade
			glow.albedo_color = gc
			# opaco quando totalmente visível: sem isto ele briga com as
			# paredes na ordenação de transparência
			_set_transparency(body, fade)
			_set_transparency(glow, fade)


# Alimenta o shader. Calcula a matriz inversa tela -> mundo aproveitando que a
# câmera ortográfica dá um mapeamento linear.
#
# ATENÇÃO AO STRETCH MODE: com Stretch Mode = canvas_items, o Godot renderiza
# numa resolução base e ESCALA o resultado. O shader recebe FRAGCOORD em pixels
# reais da janela, mas unproject_position() devolve no espaço da resolução base.
# Sem converter, o cone descola do personagem. get_final_transform() é a
# transformação que o Godot aplica — usamos ela pra alinhar os dois espaços.
func _update_vision_overlay(s, p, px: float, pz: float) -> void:
	if _vision_mat == null:
		return

	var vp: Viewport = get_viewport()
	var xform: Transform2D = vp.get_final_transform()
	var real_size: Vector2 = Vector2(vp.get_visible_rect().size) * xform.get_scale()

	var p0: Vector2 = xform * _camera.unproject_position(Vector3.ZERO)
	var ex: Vector2 = xform * _camera.unproject_position(Vector3(1.0, 0.0, 0.0)) - p0
	var ez: Vector2 = xform * _camera.unproject_position(Vector3(0.0, 0.0, 1.0)) - p0

	var det: float = ex.x * ez.y - ez.x * ex.y
	if absf(det) < 0.00001:
		return

	# usa a rotação DESENHADA, não o facing cru: o cone acompanha o que
	# você está vendo na tela, sem descolar durante o giro suave
	var yaw: float = _player_mesh.rotation.y
	var forward := Vector2(-sin(yaw), -cos(yaw))

	var sight: Vector2 = s.sight(p)

	_vision_mat.set_shader_parameter("viewport_size", real_size)
	_vision_mat.set_shader_parameter("screen_origin", p0)
	_vision_mat.set_shader_parameter("inv_row0", Vector2(ez.y, -ez.x) / det)
	_vision_mat.set_shader_parameter("inv_row1", Vector2(-ex.y, ex.x) / det)
	_vision_mat.set_shader_parameter("player_world", Vector2(px, pz))
	_vision_mat.set_shader_parameter("facing_dir", forward)
	_vision_mat.set_shader_parameter("sight_range", sight.x)
	_vision_mat.set_shader_parameter("half_cone", sight.y)
	_vision_mat.set_shader_parameter("peripheral", 2.2)





# Liga a transparência SÓ quando o material está de fato desvanecendo.
#
# Isto não é micro-otimização, é correção de ordenação: material transparente
# no Godot não escreve profundidade e é ordenado pelo centro do objeto. Uma
# parede longa com alpha 1.0 mas marcada como transparente tem o centro mais
# perto da câmera que um alien à frente dela — e é desenhada por cima dele.
# Opaco escreve profundidade, e aí o teste de profundidade resolve certo.
func _set_transparency(mat: StandardMaterial3D, alpha: float) -> void:
	var want: int = BaseMaterial3D.TRANSPARENCY_DISABLED if alpha >= 0.999 \
		else BaseMaterial3D.TRANSPARENCY_ALPHA
	if mat.transparency != want:
		mat.transparency = want


# Distância até a ENTRADA na caixa desta parede, seguindo um raio de direção
# unitária. Devolve -1.0 se não há interseção dentro de max_dist.
#
# Precisa devolver a DISTÂNCIA, não apenas sim/não, por dois motivos:
#   1. altura — com pitch de 45 graus o raio sobe 1m por metro horizontal,
#      então uma parede de altura h só esconde algo dentro de h metros
#   2. só o occlusor MAIS PRÓXIMO deve desvanecer (ver _update_wall_fade)
func _wall_hit_dist(x1: float, z1: float, dx: float, dz: float,
		max_dist: float, wall) -> float:

	var minx: float = wall.x
	var maxx: float = wall.x + wall.w
	var minz: float = wall.z
	var maxz: float = wall.z + wall.d

	var t0 := 0.0
	var t1 := max_dist

	if absf(dx) < 0.00001:
		if x1 < minx or x1 > maxx:
			return -1.0
	else:
		var ta: float = (minx - x1) / dx
		var tb: float = (maxx - x1) / dx
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
		if t0 > t1:
			return -1.0

	if absf(dz) < 0.00001:
		if z1 < minz or z1 > maxz:
			return -1.0
	else:
		var ta2: float = (minz - z1) / dz
		var tb2: float = (maxz - z1) / dz
		t0 = maxf(t0, minf(ta2, tb2))
		t1 = minf(t1, maxf(ta2, tb2))
		if t0 > t1:
			return -1.0

	return t0


# Altura de uma parede, pra saber a que distância ela deixa de esconder o chão.
func _wall_height_of(wall) -> float:
	return 0.75 if wall.low else WALL_HEIGHT


# Desvanece paredes que atrapalham. Puramente visual — a simulação continua
# tratando toda parede como sólida, então esconder-se atrás dela ainda
# funciona (o alien não te vê, você só passa a se ver).
#
# Dois casos, com transparências diferentes:
#   1. parede entre a CÂMERA e você  -> quase invisível, ver o corpo é essencial
#   2. parede que esconde algo que você OLHA -> bem transparente
#
# No caso 2 apenas o occlusor MAIS PRÓXIMO desvanece: um raio até a câmera pode
# atravessar duas paredes seguidas, e apagar as duas revelaria o interior.
# No caso 1 valem todas — revelar meio corpo não resolve nada.
func _update_wall_fade(s, p, px: float, pz: float, delta: float) -> void:
	var walls = s.walls

	# direção horizontal do jogador PARA a câmera, unitária
	var to_cam := Vector2(_camera_offset.x, _camera_offset.z).normalized()

	# com pitch de 45 graus o raio sobe 1m por metro horizontal
	var rise: float = tan(CAMERA_PITCH)

	var fade_occlude := {}
	var fade_view := {}

	# --- 1. paredes que escondem o personagem ---
	for i in mini(_wall_nodes.size(), walls.size()):
		var wall = walls[i]
		if wall.low:
			continue
		var limit: float = _wall_height_of(wall) / rise
		var d: float = _wall_hit_dist(px, pz, to_cam.x, to_cam.y, limit, wall)
		if d >= 0.0:
			fade_occlude[i] = true

	# --- 2. paredes que escondem algo no campo de visão ---
	var yaw: float = _player_mesh.rotation.y
	var forward := Vector2(-sin(yaw), -cos(yaw))
	var sight: Vector2 = s.sight(p)
	var view_dist: float = minf(WALL_VIEW_DIST, sight.x)
	var half: float = minf(WALL_GAZE_HALF, sight.y)

	for dir_i in 3:
		var ang: float = [-half, 0.0, half][dir_i]
		var dir := forward.rotated(ang)

		for step in WALL_SAMPLE_STEPS:
			var t: float = view_dist * float(step + 1) / float(WALL_SAMPLE_STEPS)
			var sx: float = px + dir.x * t
			var sz: float = pz + dir.y * t

			# Se o ponto também está atrás de obstáculo para o JOGADOR, ele não
			# vê nada lá — não há o que revelar, e o resto do raio está igual.
			if s.line_blocked(px, pz, sx, sz):
				break

			var best := -1
			var best_d := 1e9

			for i in mini(_wall_nodes.size(), walls.size()):
				var wall = walls[i]
				if wall.low:
					continue
				var limit: float = _wall_height_of(wall) / rise
				var d: float = _wall_hit_dist(sx, sz, to_cam.x, to_cam.y,
					limit, wall)
				if d >= 0.0 and d < best_d:
					best_d = d
					best = i

			if best >= 0:
				fade_view[best] = true

	# --- aplica nas paredes ---
	for i in _wall_nodes.size():
		var target := 1.0
		if fade_occlude.has(i):
			target = WALL_FADE_OCCLUDE
		elif fade_view.has(i):
			target = WALL_FADE_VIEW

		var w: float = 1.0 - exp(-WALL_FADE_SPEED * delta)
		var alpha: float = lerpf(_wall_alpha[i], target, w)
		_wall_alpha[i] = alpha

		var mat: StandardMaterial3D = _wall_mats[i]
		var c: Color = mat.albedo_color
		c.a = alpha
		mat.albedo_color = c
		_set_transparency(mat, alpha)

		# Parede quase invisível que continua projetando sombra se denuncia.
		var node: MeshInstance3D = _wall_nodes[i]
		if alpha < 0.55:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# --- copas que escondem o personagem ---
	# Mesma regra das paredes. Teste por CÍRCULO, usando o raio da copa (é ela
	# que tapa a visão) e a altura da árvore como alcance.
	var trees = s.trees
	for i in _canopy_mats.size():
		if i >= trees.size():
			break

		var t = trees[i]
		var reach: float = t.height / rise
		var hides: bool = s.seg_hits_circle(
			px, pz,
			px + to_cam.x * reach, pz + to_cam.y * reach,
			t.x, t.z, t.canopy
		)

		var target: float = TREE_FADE if hides else 1.0
		var w: float = 1.0 - exp(-WALL_FADE_SPEED * delta)
		var alpha: float = lerpf(_tree_alpha[i], target, w)
		_tree_alpha[i] = alpha

		var cmat: StandardMaterial3D = _canopy_mats[i]
		var cc: Color = cmat.albedo_color
		cc.a = alpha
		cmat.albedo_color = cc
		_set_transparency(cmat, alpha)

		var cnode: Node3D = _canopy_nodes[i]
		for child in cnode.get_children():
			var mi: MeshInstance3D = child
			if alpha < 0.55:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


# Estruturas são criadas DURANTE o jogo, então este sync cria os nós que
# ainda não existem, em vez de montar tudo no _ready como paredes e itens.
func _sync_structures(delta: float) -> void:
	var structs = GameServer.state.structures

	while _structure_nodes.size() < structs.size():
		var i: int = _structure_nodes.size()
		_spawn_structure_node(structs[i])

	# tremulação da chama
	for i in _fire_lights.size():
		var light: OmniLight3D = _fire_lights[i]
		if light == null:
			continue
		var t: float = Time.get_ticks_msec() * 0.004
		var flicker: float = 0.85 + 0.15 * sin(t * 3.1) + 0.08 * sin(t * 7.7)
		light.light_energy = 3.4 * flicker


func _spawn_structure_node(st) -> void:
	var root := Node3D.new()
	root.position = Vector3(st.x, 0.0, st.z)
	add_child(root)

	if st.kind == "fogueira":
		# pedras em círculo
		var stone_mat := StandardMaterial3D.new()
		stone_mat.albedo_color = Color(0.34, 0.34, 0.36)

		for k in 7:
			var ang: float = TAU * float(k) / 7.0
			var stone := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.11
			sm.height = 0.18
			stone.mesh = sm
			stone.material_override = stone_mat
			stone.position = Vector3(cos(ang) * 0.42, 0.06, sin(ang) * 0.42)
			root.add_child(stone)

		# lenha cruzada
		var wood_mat := StandardMaterial3D.new()
		wood_mat.albedo_color = Color(0.26, 0.17, 0.10)

		for k in 2:
			var log_mesh := BoxMesh.new()
			log_mesh.size = Vector3(0.62, 0.10, 0.10)
			var log_node := MeshInstance3D.new()
			log_node.mesh = log_mesh
			log_node.material_override = wood_mat
			log_node.position = Vector3(0, 0.09, 0)
			log_node.rotation.y = deg_to_rad(45.0 + 90.0 * k)
			root.add_child(log_node)

		# chama: cone emissivo
		var flame_mat := StandardMaterial3D.new()
		flame_mat.albedo_color = Color(1.0, 0.55, 0.15)
		flame_mat.emission_enabled = true
		flame_mat.emission = Color(1.0, 0.55, 0.15)
		flame_mat.emission_energy_multiplier = 4.5
		flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

		var flame := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.22
		cone.height = 0.55
		flame.mesh = cone
		flame.material_override = flame_mat
		flame.position = Vector3(0, 0.35, 0)
		root.add_child(flame)

		# a LUZ, que é o ponto da fogueira
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.62, 0.30)
		light.light_energy = 3.4
		light.omni_range = st.light_range
		light.shadow_enabled = true
		light.position = Vector3(0, 0.6, 0)
		root.add_child(light)

		_fire_lights.append(light)
	else:
		_fire_lights.append(null)

	_structure_nodes.append(root)


func _sync_items() -> void:
	var items = GameServer.state.items
	for i in _item_nodes.size():
		var it = items[i]
		var node: MeshInstance3D = _item_nodes[i]
		node.visible = not it.taken
		if not it.taken:
			node.position = Vector3(it.x, 0.14, it.z)
