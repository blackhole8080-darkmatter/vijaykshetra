shader_type spatial;
render_mode cull_disabled, shadows_disabled;
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// v runs down the river, u across it from bank to bank
	float bank = abs(UV.x - 0.5) * 2.0;
	float ripple = sin(UV.y * 2.1 - TIME * 1.7 + sin(place.x * 0.7) * 1.4) * sin(place.x * 1.3 + place.z * 0.5 + TIME * 0.6);
	float glint = smoothstep(0.82, 0.93, ripple);
	float foam = smoothstep(0.60, 0.66, bank + 0.05 * sin(UV.y * 1.7 + TIME) + 0.03 * sin(UV.y * 5.3 - TIME * 1.4)) * 0.5;
	vec3 deep = vec3(0.035, 0.17, 0.20);
	vec3 pale = vec3(0.12, 0.36, 0.34);
	float sky = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(mix(deep, pale, smoothstep(0.1, 0.7, bank)), vec3(0.95, 0.62, 0.42), sky * 0.6);
	EMISSION = vec3(1.0, 0.82, 0.62) * (glint * 0.35 + foam * 0.35);
	ALPHA = 0.88;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
