shader_type spatial;
uniform sampler2D paint : source_color, filter_linear_mipmap;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float g = texture(grain, place.xz * 0.031).r;
	float fine = texture(grain, place.xz * 0.21 + 0.3).r;
	vec3 c = texture(paint, UV).rgb;
	c *= 0.90 + 0.10 * smoothstep(0.42, 0.52, g) + 0.05 * smoothstep(0.52, 0.58, fine);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += smoothstep(0.02, 0.42, facing) * ATTENUATION * LIGHT_COLOR / PI;
}
