extends Node3D

# ============================================================================
#  BONECO PLACEHOLDER — sobrevivente montado com primitivas.
#  Serve pra ver posição, escala, DIREÇÃO e POSE até o modelo do artista chegar.
#
#  Respeita a especificação travada:
#    altura total 1.8 unidades | origem entre os pés | frente virada pro -Z
#
#  O corpo é dividido em dois grupos, QUADRIL e PERNAS. Posar passa a ser
#  rotacionar dois nós em vez de reposicionar cada peça — e quando o modelo
#  animado chegar, é trocar isto por um AnimationPlayer sem mexer no resto.
#
#  A interpolação da pose mora aqui (script de apresentação, igual ao HUD),
#  então o game_client não precisa conhecer a anatomia do boneco.
#
#  Anexe este script a um nó Node3D chamado "Player" na main.tscn.
# ============================================================================

const SKIN  := Color(0.82, 0.68, 0.55)
const CLOTH := Color(0.30, 0.34, 0.38)
const FRONT := Color(0.95, 0.75, 0.20)   # marcador de frente, bem visível

const POSE_SPEED := 9.0

# --- pose sentada: pernas estendidas pra FRENTE (-Z), quadril no chão ---
const SIT_LEG_PITCH := -PI * 0.5         # gira a perna do vertical pro -Z
const SIT_LEG_LIFT := 0.11               # tira do chão, senão afunda
const SIT_HIP_DROP := -0.60              # senta: o quadril desce
const SIT_HIP_LEAN := 0.20               # ~11 graus recostado pra trás

var _legs: Node3D
var _hips: Node3D
var _sit := 0.0        # 0 = de pé, 1 = sentado


func _ready() -> void:
	_legs = Node3D.new()
	_legs.name = "Legs"
	add_child(_legs)

	_hips = Node3D.new()
	_hips.name = "Hips"
	add_child(_hips)

	# --- pernas (giram no grupo, a partir da origem entre os pés) ---
	_box(_legs, Vector3(0.15, 0.75, 0.17), Vector3(-0.11, 0.38, 0), CLOTH)
	_box(_legs, Vector3(0.15, 0.75, 0.17), Vector3(0.11, 0.38, 0), CLOTH)

	# --- tronco ---
	_box(_hips, Vector3(0.42, 0.62, 0.24), Vector3(0, 1.06, 0), CLOTH)
	# --- cabeça ---
	_sphere(_hips, 0.13, Vector3(0, 1.55, 0), SKIN)
	# --- braços ---
	_box(_hips, Vector3(0.11, 0.58, 0.14), Vector3(-0.27, 1.06, 0), SKIN)
	_box(_hips, Vector3(0.11, 0.58, 0.14), Vector3(0.27, 1.06, 0), SKIN)

	# MARCADOR DE FRENTE — a "viseira" no -Z. É isso que deixa o giro visível.
	_box(_hips, Vector3(0.18, 0.05, 0.06), Vector3(0, 1.57, -0.13), FRONT)
	# lasca no peito, pra ler a direção de longe
	_box(_hips, Vector3(0.10, 0.20, 0.04), Vector3(0, 1.20, -0.13), FRONT)


func _process(delta: float) -> void:
	var target := 0.0
	if GameServer.state.player.sitting:
		target = 1.0

	if absf(_sit - target) > 0.001:
		var w: float = 1.0 - exp(-POSE_SPEED * delta)
		_sit = lerpf(_sit, target, w)
		_apply_pose()


func _apply_pose() -> void:
	# pernas: do vertical para estendidas à frente
	_legs.rotation.x = SIT_LEG_PITCH * _sit
	_legs.position.y = SIT_LEG_LIFT * _sit

	# quadril: desce e recosta um pouco
	_hips.position.y = SIT_HIP_DROP * _sit
	_hips.rotation.x = SIT_HIP_LEAN * _sit


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(parent, mesh, pos, color)


func _sphere(parent: Node3D, radius: float, pos: Vector3, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	_add(parent, mesh, pos, color)


func _add(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	parent.add_child(node)
