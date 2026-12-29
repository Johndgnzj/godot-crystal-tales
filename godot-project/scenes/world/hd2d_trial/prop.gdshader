shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;
// 建築與植被共用；擋在鏡頭與主角之間的部分會以網點淡出。
uniform sampler2D tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.);
uniform vec3 hero;
uniform float fade = 1.;
uniform float sway = 0.;
uniform float glow = 0.;
uniform float self_lit = 0.;       // 水晶、鏡草：整體自發光
varying vec3 vcol;
varying float wz;
void vertex(){
	vec3 o=(MODEL_MATRIX*vec4(0.,0.,0.,1.)).xyz;
	VERTEX.x+=sway*VERTEX.y*sin(TIME*1.3+o.x*.7+o.z*1.1);
	vcol=COLOR.rgb;
	wz=(MODEL_MATRIX*vec4(VERTEX,1.)).z;
}
void fragment(){
	vec4 c=texture(tex,UV);
	if(c.a<.5) discard;
	if(!IN_SHADOW_PASS && fade>.5){
		// 主角圖立在 hero.z+.62 的直立面（hero.gd 的 FORWARD）：地面位置比它靠近鏡頭才算擋住
		float front=smoothstep(.62,1.1,wz-hero.z);
		if(front>0.){
			vec3 h=(VIEW_MATRIX*vec4(hero,1.)).xyz;
			float k=distance(VERTEX.xy/-VERTEX.z,h.xy/-h.z)*(-h.z);
			ivec2 f=ivec2(FRAGCOORD.xy)/2;
			float dither=float((f.x*2+f.y*3)%4)/4.+.12;
			if(dither>smoothstep(.7,1.9,k)+1.-front) discard;
		}
	}
	ALBEDO=c.rgb*tint.rgb*vcol;
	// 窗內燈光：像素偏亮的暖色自發光
	EMISSION=c.rgb*glow*smoothstep(.55,.9,c.r)*step(c.b*1.9,c.r)+c.rgb*vcol*self_lit*(.75+.25*sin(TIME*1.8+wz));
	ROUGHNESS=1.;
}
