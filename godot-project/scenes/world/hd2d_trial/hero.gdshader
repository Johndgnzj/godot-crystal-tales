shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;
// 像素圖角色：依法線圖受場景光；像素邊緣依螢幕縮放做抗鋸齒，非整數倍時顆粒大小仍一致。
uniform sampler2D tex : source_color, filter_linear;
uniform sampler2D nrm : filter_linear;
uniform vec2 cell;
uniform float tint = .66;
uniform float fill = .10;

void fragment() {
	vec2 size = vec2(textureSize(tex, 0));
	vec2 p = (UV + cell) / vec2(12., 8.) * size;
	vec2 b = floor(p + .5);
	vec2 u = (b + clamp((p - b) / max(fwidth(p), vec2(1e-4)), -.5, .5)) / size;
	vec4 c = texture(tex, u);
	if (c.a < .5) discard;
	vec3 n = normalize(texture(nrm, u).rgb * 2. - 1. + vec3(0., 0., .15));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.)).xyz);
	ALBEDO = c.rgb * tint;
	EMISSION = c.rgb * fill;
	ROUGHNESS = 1.;
}

void light() {
	float d = dot(NORMAL, LIGHT);
	float l = clamp(LIGHT_IS_DIRECTIONAL ? d * .5 + .5 : d * .25 + .95, 0., 1.2) * ATTENUATION;
	DIFFUSE_LIGHT += l * LIGHT_COLOR / PI;
}
