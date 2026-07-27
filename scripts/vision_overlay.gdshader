shader_type canvas_item;

// ============================================================================
//  CONE DE VISÃO — pós-processamento sutil.
//
//  Truque central: a câmera é ORTOGRÁFICA com ângulo fixo, então a relação
//  entre pixel na tela e posição no mundo é LINEAR. O cliente calcula a matriz
//  inversa desse mapeamento e passa aqui, o que permite fazer a conta do cone
//  em coordenadas de mundo — exato, e não uma aproximação em espaço de tela.
//
//  Exato para tudo que está no plano do chão (y=0). Objetos altos ficam
//  levemente deslocados, o que é irrelevante para um efeito discreto.
// ============================================================================

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform vec2 viewport_size;
uniform vec2 screen_origin;     // onde o mundo (0,0,0) cai na tela, em pixels
uniform vec2 inv_row0;          // inversa 2x2: tela -> mundo XZ
uniform vec2 inv_row1;

uniform vec2 player_world;      // posição do jogador no plano XZ
uniform vec2 facing_dir;        // direção que ele encara, normalizada
uniform float half_cone = 0.9;  // radianos
uniform float sight_range = 15.0;
uniform float peripheral = 2.2;

// intensidade do efeito — tudo bem discreto de propósito
uniform float blur_px = 2.5;
uniform float dim_amount = 0.18;
uniform float desat_amount = 0.28;

void fragment() {
	// --- pixel -> posição no mundo ---
	vec2 s = FRAGCOORD.xy - screen_origin;
	vec2 world = vec2(dot(inv_row0, s), dot(inv_row1, s));

	// --- este ponto está no campo de visão? ---
	vec2 d = world - player_world;
	float dist = length(d);

	float ang = 0.0;
	if (dist > 0.0001) {
		ang = acos(clamp(dot(d / dist, facing_dir), -1.0, 1.0));
	}

	// dentro do cone, dentro do alcance, ou encostado (periférica)
	float cone  = 1.0 - smoothstep(half_cone * 0.80, half_cone * 1.20, ang);
	float range = 1.0 - smoothstep(sight_range * 0.80, sight_range, dist);
	float periph = 1.0 - smoothstep(peripheral * 0.70, peripheral * 1.40, dist);

	float visible = max(periph, min(cone, range));
	float hide = 1.0 - visible;

	// --- amostra a tela, com borrão proporcional ao "escondido" ---
	vec4 col = texture(screen_tex, SCREEN_UV);

	if (hide > 0.01 && blur_px > 0.01) {
		vec2 texel = 1.0 / viewport_size;
		float r = blur_px * hide;

		vec4 acc = col;
		acc += texture(screen_tex, SCREEN_UV + vec2( r,  0.0) * texel);
		acc += texture(screen_tex, SCREEN_UV + vec2(-r,  0.0) * texel);
		acc += texture(screen_tex, SCREEN_UV + vec2( 0.0,  r) * texel);
		acc += texture(screen_tex, SCREEN_UV + vec2( 0.0, -r) * texel);
		acc += texture(screen_tex, SCREEN_UV + vec2( r,  r) * texel * 0.7);
		acc += texture(screen_tex, SCREEN_UV + vec2(-r,  r) * texel * 0.7);
		acc += texture(screen_tex, SCREEN_UV + vec2( r, -r) * texel * 0.7);
		acc += texture(screen_tex, SCREEN_UV + vec2(-r, -r) * texel * 0.7);
		col = acc / 9.0;
	}

	// --- dessatura e escurece de leve ---
	float lum = dot(col.rgb, vec3(0.299, 0.587, 0.114));
	col.rgb = mix(col.rgb, vec3(lum), desat_amount * hide);
	col.rgb *= 1.0 - dim_amount * hide;

	COLOR = vec4(col.rgb, 1.0);
}
