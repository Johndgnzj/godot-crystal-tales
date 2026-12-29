shader_type canvas_item;
// 沒有外框的暗幕：四邊各自淡出，讓字浮在場景上。edge＝左、上、右、下淡出的比例。
uniform vec4 tint : source_color = vec4(.02, .03, .08, .8);
uniform vec4 edge = vec4(.0, .3, .5, .0);

void fragment() {
	float a = smoothstep(0.0, max(edge.x, 1e-4), UV.x) * smoothstep(0.0, max(edge.z, 1e-4), 1.0 - UV.x)
		* smoothstep(0.0, max(edge.y, 1e-4), UV.y) * smoothstep(0.0, max(edge.w, 1e-4), 1.0 - UV.y);
	float n = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(.06711056, .00583715)))) - .5;
	COLOR = vec4(tint.rgb, clamp(tint.a * a + n * .012, 0.0, 1.0) * COLOR.a);
}
