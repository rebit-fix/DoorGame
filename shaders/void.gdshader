shader_type canvas_item;
render_mode unshaded;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 5; i++) {
		v += amp * noise(p);
		p = p * 2.03 + vec2(17.7, 9.2);
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV;
	vec2 p = uv * vec2(2.2, 1.25);
	float t = TIME * 0.012;
	float n = fbm(p * 2.0 + vec2(t, -t * 0.6));
	float n2 = fbm(p * 4.5 - vec2(t * 0.7, t * 0.3));
	float n3 = fbm(p * 1.1 + vec2(-t * 0.25, t * 0.12));

	vec3 deep = vec3(0.014, 0.022, 0.030);
	vec3 mid = vec3(0.034, 0.056, 0.063);
	vec3 col = mix(deep, mid, smoothstep(0.25, 0.85, n));
	col += vec3(0.018, 0.043, 0.038) * pow(n2, 3.5) * 0.9;
	col += vec3(0.040, 0.028, 0.016) * pow(n3, 4.0) * 0.55;

	// slow aurora ribbons near the middle
	float ribbon = smoothstep(0.62, 0.86, fbm(p * 1.4 + vec2(t * 0.8, -t * 0.4)));
	col += vec3(0.05, 0.10, 0.085) * ribbon * 0.35;

	float vig = smoothstep(1.05, 0.18, length((uv - vec2(0.5, 0.5)) * vec2(1.15, 1.0)));
	col *= mix(0.42, 1.0, vig);
	col *= 0.92 + 0.08 * smoothstep(0.0, 1.0, uv.y);

	float grain = hash(FRAGCOORD.xy * 0.7 + vec2(TIME * 17.0, TIME * 11.0));
	col += (grain - 0.5) * 0.014;

	COLOR = vec4(col, 1.0);
}
