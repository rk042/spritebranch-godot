shader_type canvas_item;

uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 highlight : source_color = vec4(1.0);

void fragment() {
	COLOR.rgb = mix(COLOR.rgb, highlight.rgb, flash);
}
