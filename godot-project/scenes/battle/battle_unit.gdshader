shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;
// 戰鬥單位的像素圖：和 hero.gdshader 同一套受光，另加受擊閃白、選取提示、消散。
// nrm 的透明度存發光強度（255＝不發光）。
uniform sampler2D tex : source_color, filter_linear;
uniform sampler2D nrm : filter_linear;
uniform vec4 rect;                 // 這一格在圖集裡的左上角與大小（像素）
uniform float tint = .66;
uniform float fill = .10;
uniform vec4 flash : source_color = vec4(1., 1., 1., 0.);
uniform float dissolve = 0.;
uniform vec3 ember : source_color = vec3(.6, .3, 1.);
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }

void fragment() {
	vec2 size = vec2(textureSize(tex, 0));
	vec2 p = clamp(UV * rect.zw, vec2(.5), rect.zw - .5) + rect.xy;
	vec2 b = floor(p + .5);
	vec2 u = (b + clamp((p - b) / max(fwidth(p), vec2(1e-4)), -.5, .5)) / size;
	vec4 c = texture(tex, u);
	if (c.a < .5) discard;
	vec3 burn = vec3(0.);
	if (dissolve > 0.) {
		float h = hash(floor(p / 2.)) * .75 + (1. - UV.y) * .25;
		if (h < dissolve) discard;
		burn = ember * smoothstep(.16, .0, h - dissolve) * 2.;
	}
	vec4 m = texture(nrm, u);
	vec3 n = normalize(m.rgb * 2. - 1. + vec3(0., 0., .15));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.)).xyz);
	ALBEDO = c.rgb * tint * (1. - flash.a);
	EMISSION = c.rgb * (fill + (1. - m.a) * 1.1) * (1. - flash.a) + flash.rgb * flash.a + burn;
	ROUGHNESS = 1.;
}

void light() {
	float d = dot(NORMAL, LIGHT);
	float l = clamp(LIGHT_IS_DIRECTIONAL ? d * .5 + .5 : d * .25 + .95, 0., 1.2) * ATTENUATION;
	DIFFUSE_LIGHT += l * LIGHT_COLOR / PI;
}
