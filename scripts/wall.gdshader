shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

// ============================================================================
//  PAREDE — dois mecanismos independentes de transparência.
//
//  1. wall_alpha (a parede TODA)
//     Controlado pelo cliente. Só é reduzido quando o jogador está OLHANDO
//     numa direção que aquela parede esconde. É a regra "só vejo atrás de uma
//     parede se estou olhando para lá".
//
//  2. buraco local em volta do personagem
//     Ver o próprio corpo não é "ver atrás da parede" — é uma concessão de
//     câmera. Então em vez de apagar a parede inteira (o que revelaria o
//     interior da casa), abre-se um recorte suave só em volta dele.
//
//  O teste de profundidade é essencial: sem ele, uma parede ATRÁS do jogador
//  que por acaso se projete perto dele na tela também ganharia buraco.
// ============================================================================

uniform vec4 base_color : source_color = vec4(0.38, 0.38, 0.40, 1.0);
uniform float wall_alpha = 1.0;

uniform vec2 player_screen = vec2(0.0, 0.0);   // em pixels
uniform float player_depth = 10000.0;          // distância ao longo da câmera
uniform float hole_radius = 70.0;              // em pixels
uniform float hole_alpha = 0.10;

void fragment() {
	float a = wall_alpha;

	// -VERTEX.z é a profundidade em espaço de câmera.
	// Só geometria NA FRENTE do jogador pode ganhar buraco.
	float depth = -VERTEX.z;
	if (depth < player_depth - 0.15) {
		vec2 px = SCREEN_UV * VIEWPORT_SIZE;
		float d = distance(px, player_screen);
		float hole = 1.0 - smoothstep(hole_radius * 0.55, hole_radius, d);
		a = min(a, mix(1.0, hole_alpha, hole));
	}

	ALBEDO = base_color.rgb;
	ROUGHNESS = 0.85;
	ALPHA = a;
}
