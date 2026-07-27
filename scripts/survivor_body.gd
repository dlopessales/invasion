extends Node3D

# ============================================================================
#  BONECO PLACEHOLDER — sobrevivente montado com primitivas.
#  Serve pra ver posição, escala e DIREÇÃO até o modelo do artista chegar.
#
#  Respeita a especificação travada:
#    altura total 1.8 unidades | origem entre os pés | frente virada pro -Z
#
#  Anexe este script a um nó Node3D chamado "Player" na main.tscn.
# ============================================================================

const SKIN  := Color(0.82, 0.68, 0.55)
const CLOTH := Color(0.30, 0.34, 0.38)
const FRONT := Color(0.95, 0.75, 0.20)   # marcador de frente, bem visível


func _ready() -> void:
	# tronco
	_box(Vector3(0.42, 0.62, 0.24), Vector3(0, 1.06, 0), CLOTH)
	# cabeça
	_sphere(0.13, Vector3(0, 1.55, 0), SKIN)
	# pernas
	_box(Vector3(0.15, 0.75, 0.17), Vector3(-0.11, 0.38, 0), CLOTH)
	_box(Vector3(0.15, 0.75, 0.17), Vector3(0.11, 0.38, 0), CLOTH)
	# braços
	_box(Vector3(0.11, 0.58, 0.14), Vector3(-0.27, 1.06, 0), SKIN)
	_box(Vector3(0.11, 0.58, 0.14), Vector3(0.27, 1.06, 0), SKIN)

	# MARCADOR DE FRENTE — a "viseira" no -Z. É isso que deixa o giro visível.
	_box(Vector3(0.18, 0.05, 0.06), Vector3(0, 1.57, -0.13), FRONT)
	# lasca no peito, pra ler a direção de longe
	_box(Vector3(0.10, 0.20, 0.04), Vector3(0, 1.20, -0.13), FRONT)


func _box(size: Vector3, pos: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(mesh, pos, color)


func _sphere(radius: float, pos: Vector3, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	_add(mesh, pos, color)


func _add(mesh: Mesh, pos: Vector3, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	add_child(node)
