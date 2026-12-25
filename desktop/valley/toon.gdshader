shader_type spatial;
// Two flat tones, a warm edge and a violet shade: Kosika's golden-dusk film style, cheap enough
// for a laptop with no graphics card. Colours come from the vertices.
uniform float cut = 0.50;
uniform float edge = 0.45;
uniform float sway = 0.0;
uniform vec4 glow : source_color = vec4(0.0);
uniform vec4 flash : source_color = vec4(1.0, 1.0, 1.0, 0.0);

void vertex() {
	if (sway > 0.0) {
		vec3 base = MODEL_MATRIX[3].xyz;
		float bend = sway * max(0.0, VERTEX.y - 1.5) * 0.02;
		VERTEX.x += bend * sin(TIME * 1.3 + base.x * 0.31 + VERTEX.y * 0.4);
		VERTEX.z += bend * cos(TIME * 1.1 + base.z * 0.27);
	}
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = mix(paint, flash.rgb, flash.a);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float up = clamp((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.5 + 0.5, 0.0, 1.0);
	EMISSION = paint * vec3(1.0, 0.78, 0.55) * smoothstep(0.35, 0.6, rim) * edge * up + glow.rgb * glow.a * paint;
}

void light() {
	float facing = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float lit = smoothstep(cut - 0.03, cut + 0.05, facing) * ATTENUATION;
	DIFFUSE_LIGHT += lit * LIGHT_COLOR / PI;
}
