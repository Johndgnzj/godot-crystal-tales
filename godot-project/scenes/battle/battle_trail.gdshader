shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// 刀光：path 每一項是某一瞬間的護手 xy 與劍尖 zw（格子內像素），相鄰兩項圍成的範圍就是刀掃過的地方
uniform vec4 path[17];
uniform vec2 cell;
uniform vec4 color : source_color = vec4(1., .86, .58, 1.);
uniform float fade = 0.;
uniform bool on = false;
float side(vec2 a, vec2 b, vec2 p) { return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x); }
bool inside(vec2 a, vec2 b, vec2 c, vec2 p) { float x = side(a, b, p), y = side(b, c, p), z = side(c, a, p); return min(x, min(y, z)) >= 0. || max(x, max(y, z)) <= 0.; }

void fragment() {
	if (!on) discard;
	vec2 p = floor(UV * cell) + .5;
	float a = 0., core = 0.;
	for (int i = 0; i < 16; i++) {
		vec4 u = path[i], v = path[i + 1];
		if (inside(u.xy, u.zw, v.zw, p) || inside(u.xy, v.zw, v.xy, p)) {
			vec2 d = v.zw - v.xy;
			float along = clamp(dot(p - v.xy, d) / max(dot(d, d), 1.), 0., 1.), age = float(i) / 15.;    // 越靠劍尖、越新越亮
			float g = smoothstep(.15, .95, along) * smoothstep(fade, 1., age + .02);
			a = max(a, g); core = max(core, step(.80, along) * step(.45 + fade * .5, age));
		}
	}
	a = floor(a * 5. + .5) / 5.;
	if (a + core <= .01) discard;
	ALBEDO = mix(color.rgb, vec3(1.), core);
	ALPHA = clamp(max(a * .75, core), 0., 1.) * (1. - fade * fade);
}
