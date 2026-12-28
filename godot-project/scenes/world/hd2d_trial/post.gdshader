shader_type canvas_item;
// Compatibility 沒有 3D 景深，改用單一 pass 移軸模糊；focus 跟著主角的螢幕高度。
uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float focus = .5;
uniform float strength = 1.;
uniform float sharp = 0.;
uniform float vivid = 1.06;       // 彩度；室內調低
void fragment(){
	float y=SCREEN_UV.y;
	float f=max(smoothstep(.17,.52,focus-y),smoothstep(.22,.55,y-focus))*strength*(1.-sharp);
	vec3 c=vec3(0.);
	for(int i=0;i<12;i++){
		float a=float(i)*2.4,r=sqrt((float(i)+.5)/12.);
		c+=textureLod(scr,SCREEN_UV+vec2(cos(a)*.5625,sin(a))*r*f*.0065,f*1.8).rgb;
	}
	c/=12.;
	float l=dot(c,vec3(.3,.59,.11));
	c+=max(vec3(0.),c-.72)*.35;
	c=mix(vec3(l),c,vivid);
	vec2 v=SCREEN_UV-.5; c*=1.-.5*dot(v,v);
	COLOR=vec4(c,1.);
}
