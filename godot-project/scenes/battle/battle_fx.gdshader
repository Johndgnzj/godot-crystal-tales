shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// 像素化的戰鬥特效。kind：0 斬擊弧光、1 突刺、2 衝擊環、3 光柱、4 星芒
uniform int kind = 0;
uniform vec4 color : source_color = vec4(1.);
uniform float t = 0.;              // 0～1 播放進度
uniform float side = 1.;            // 1 往左揮、-1 往右揮
uniform vec2 grid = vec2(96.);     // 一片切成幾格像素
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }

void fragment() {
	vec2 cell = floor(UV * grid);
	vec2 p = (cell + .5) / grid * 2. - 1.;
	if (kind < 2) p.x *= side;
	float r = length(p), a = 0., core = 0.;
	if (kind == 0) {
		float ang = (.25 - atan(p.x, -p.y) / 3.1416) / 1.5;            // 由頭上經前方掃到腳下
		float head = mix(-.05, 1.25, min(1., t * 1.9)), tail = mix(-.35, 1.25, max(0., t * 1.7 - .45));
		float s = smoothstep(tail, tail + .45, ang) * step(ang, head) * step(.06, ang) * step(ang, .94);
		float w = .22 * s * sin(clamp(ang, 0., 1.) * 3.1416) + .004;
		float d = (.92 - r) / w;
		a = step(0., d) * step(d, 1.) * s * (1. - d * .75);
		core = step(0., d) * step(d, .34) * s;
	} else if (kind == 1) {
		p.x = -p.x;
		float head = mix(-1.1, 1.1, min(1., t * 2.6)), tail = mix(-1.1, 1.05, clamp(t * 1.8 - .55, 0., 1.));
		float s = smoothstep(tail, head, p.x) * step(p.x, head);
		float w = .16 * s * (1. - max(0., t - .5));
		a = step(abs(p.y), w) * s; core = step(abs(p.y), w * .4) * s;
		a = max(a, step(abs(p.y), .035) * step(tail, p.x) * step(p.x, head) * .5);
	} else if (kind == 2) {
		float R = mix(.15, .95, 1. - pow(1. - t, 3.)), w = mix(.34, .02, t);
		float d = abs(r - R + w * .5) / (w * .5);
		a = step(d, 1.) * (1. - t); core = step(d, .4) * (1. - t);
	} else if (kind == 3) {
		float w = mix(.2, .85, sin(min(1., t * 1.6) * 1.57)) * (1. - smoothstep(.6, 1., t) * .8);
		float n = hash(vec2(cell.x, floor(cell.y / 6. - t * 14.)));
		float edge = 1. - smoothstep(0., w, abs(p.x)), ends = smoothstep(-1., -.5, p.y) * (1. - smoothstep(.45, 1., p.y)) * (1. - smoothstep(.55, 1., t));
		a = (.18 + .40 * step(.62, n)) * edge * ends;
		core = step(abs(p.x), w * .14) * ends * .35;
	} else {
		float k = 1. - t, s = min(abs(p.x), abs(p.y));
		a = step(s * 7. + max(abs(p.x), abs(p.y)), k) ; core = step(s * 14. + max(abs(p.x), abs(p.y)) * 1.3, k);
		a = max(a, step(r, k * .42) * .8);
	}
	if (kind < 2 && t > .97) discard;                                  // 弧光與突刺播完就收，不留下整條線
	if (a + core <= .01) discard;
	ALBEDO = mix(color.rgb, vec3(1.), min(1., core));
	ALPHA = clamp(max(a, core), 0., 1.) * color.a;
}
