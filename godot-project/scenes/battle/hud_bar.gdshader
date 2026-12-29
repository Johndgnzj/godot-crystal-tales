shader_type canvas_item;
// 兩端收尖的細長量條：金邊、深色凹槽、主色、慢慢追上的殘影、前緣亮點。
uniform vec2 px = vec2(200, 12);
uniform float ratio = 1.0;
uniform float trail = 1.0;
uniform vec4 tint : source_color = vec4(.4, .8, .4, 1);
uniform float pulse = 0.0;

void fragment() {
	vec2 p = UV * px;
	float h = px.y * .5;
	float d = abs(p.y - h) + max(0.0, abs(p.x - px.x * .5) - (px.x * .5 - h)) - h;
	float aa = fwidth(p.y);
	float rim = max(1.4, px.y * .11);
	float inner = 1.0 - smoothstep(-aa, 0.0, d + rim);
	float shape = 1.0 - smoothstep(-aa, 0.0, d);
	float x = clamp((p.x - rim) / (px.x - rim * 2.0), 0.0, 1.0);
	float y = UV.y;
	vec3 c = mix(vec3(.025, .03, .06), vec3(.09, .10, .17), y);
	float slant = x + (y - .5) * px.y / px.x * .9;
	c = mix(c, vec3(1.0, .90, .66), step(slant, trail) * .85);
	vec3 f = tint.rgb * mix(1.25, .55, smoothstep(.1, .95, y)) + vec3(.26) * smoothstep(.16, .0, abs(y - .27));
	f += tint.rgb * .55 * smoothstep(.22, .0, ratio - slant) * step(.02, ratio) + vec3(pulse * .5);
	c = mix(c, f, step(slant, ratio) * step(.001, ratio));
	vec3 gold = mix(vec3(1.0, .90, .62), vec3(.46, .29, .11), smoothstep(.0, 1.0, y));
	COLOR = vec4(mix(gold, c, inner), shape * mix(.95, .94, inner) * COLOR.a);
}
