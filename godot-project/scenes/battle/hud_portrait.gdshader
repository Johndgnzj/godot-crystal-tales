shader_type canvas_item;
// 半身像：下緣與兩側融進暗幕，倒下時褪色，輪到時由下往上打暖光。
uniform float gray = 0.0;
uniform float lit = 0.0;
uniform vec4 region = vec4(0, 0, 1, 1);

void fragment() {
	vec4 c = COLOR;
	vec2 q = (UV - region.xy) / region.zw;
	float a = smoothstep(1.0, .66, q.y) * smoothstep(0.0, .14, q.x) * smoothstep(1.0, .80, q.x);
	c.rgb = mix(c.rgb, vec3(dot(c.rgb, vec3(.3, .55, .15))) * vec3(.55, .58, .75), gray);
	c.rgb += vec3(1.0, .72, .32) * lit * .28 * smoothstep(.2, 1.0, q.y) * c.rgb;
	COLOR = vec4(c.rgb, c.a * a);
}
