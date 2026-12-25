shader_type spatial;
// The ink line: the body drawn once more, slightly fatter, inside out and dark.
render_mode unshaded, cull_front, shadows_disabled;
uniform float line = 0.0021;

void vertex() {
	float away = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	VERTEX += NORMAL * clamp(line * away, 0.004, 0.035);
}

void fragment() {
	ALBEDO = vec3(0.028, 0.012, 0.022);
}
