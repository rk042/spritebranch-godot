shader_type canvas_item;

uniform vec4 top_ink : source_color = vec4(1.0);
uniform vec4 bottom_ink : source_color = vec4(1.0);
uniform float sweep_x = -100.0;
varying vec2 canvas_pos;
varying float height_fraction;

void vertex() {
	// Canvas positions precede window scaling and letterboxing. All glyphs share one sweep.
	canvas_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	height_fraction = (VERTEX.y + 34.0) / 68.0;
}

void fragment() {
	// White face only. Keep the dark extrusion and glyph coverage intact.
	if (COLOR.r > 0.85 && COLOR.b > 0.85) {
		float y = clamp(height_fraction, 0.0, 1.0);
		vec3 ink = mix(top_ink.rgb, bottom_ink.rgb, y * 0.68 + step(0.52, y) * 0.32);
		ink = mix(ink, vec3(1.0), 0.42 * (1.0 - smoothstep(0.0, 0.08, y)));
		float d = abs(canvas_pos.x + canvas_pos.y * 0.46 - sweep_x);
		float shine = 0.72 * (1.0 - smoothstep(5.0, 45.0, d));
		COLOR.rgb = mix(ink, vec3(1.0), shine);
	}
}
