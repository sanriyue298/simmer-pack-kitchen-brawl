shader_type canvas_item;

// Simmer Pack v1.2.0 — Lightweight OpenGL ES 3.0 (gl_compatibility) 2D Foil & Fake-3D Tilt Shader.
// Safe for both textured Controls and custom _draw() Controls: preserves original alpha & crisp text
// while layering warm-gold diagonal foil sweep, tilt-reactive sheen, and pearlescent edge luster.

uniform float foil_strength : hint_range(0.0, 1.0) = 0.0;
uniform float shimmer_speed : hint_range(0.0, 4.0) = 0.72;
uniform float tilt_x : hint_range(-1.0, 1.0) = 0.0;
uniform float tilt_y : hint_range(-1.0, 1.0) = 0.0;
uniform vec4 foil_tint : source_color = vec4(1.0, 0.87, 0.42, 1.0);
uniform vec4 accent_tint : source_color = vec4(1.0, 0.96, 0.78, 1.0);
uniform float time_offset : hint_range(0.0, 6.28318) = 0.0;

void vertex() {
	// Subtle fake-3D corner perspective nudge driven by drag velocity tilt (zero clipping risk at rest)
	float tx = clamp(tilt_x, -1.0, 1.0);
	float ty = clamp(tilt_y, -1.0, 1.0);
	if (abs(tx) > 0.001 || abs(ty) > 0.001) {
		vec2 centered = UV - vec2(0.5);
		VERTEX.x += centered.y * tx * 6.5;
		VERTEX.y += centered.x * ty * 4.5;
	}
}

void fragment() {
	vec4 base = COLOR;
	if (foil_strength > 0.005 && base.a > 0.02) {
		// Use screen-stabilized diagonal coordinate so multi-cell shapes sweep smoothly as one piece
		vec2 p = SCREEN_UV * vec2(1.0, 1.78);
		float phase = TIME * shimmer_speed + time_offset + tilt_x * 0.45 - tilt_y * 0.25;
		float diag = p.x * 2.4 + p.y * 1.45 - fract(phase * 0.34) * 3.6 + 0.8;

		// Primary crisp diagonal gold sweep band + secondary soft glint
		float band1 = exp(-pow(diag * 4.8, 2.0));
		float band2 = exp(-pow((diag - 0.32) * 11.0, 2.0)) * 0.55;

		// Gentle pearlescent shimmer wave reactive to tilt
		float pearl = 0.5 + 0.5 * sin((p.x * 9.0 - p.y * 7.0) + phase * 1.6);
		vec3 sheen_col = mix(foil_tint.rgb, accent_tint.rgb, pearl * 0.65);

		// Keep dark cocoa lineart legible by weighting foil more onto mid/bright tones
		float luma = dot(base.rgb, vec3(0.299, 0.587, 0.114));
		float mask = smoothstep(0.18, 0.72, luma);
		float glint = (band1 * 0.52 + band2 * 0.38 + pearl * 0.06) * foil_strength * mask;

		base.rgb = clamp(base.rgb + sheen_col * glint, 0.0, 1.0);
	}
	COLOR = base;
}
