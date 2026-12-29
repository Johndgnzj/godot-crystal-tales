shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 光柱（shaft=1）與貼地薄霧（shaft=0）。
uniform vec4 color : source_color = vec4(1.,.9,.7,.15);
uniform float shaft = 1.;
uniform float phase = 0.;
void fragment(){
	vec2 u=UV*2.-1.;
	float a;
	if(shaft>.5) a=smoothstep(1.,.1,abs(u.x))*smoothstep(1.,.2,UV.y)*smoothstep(0.,.25,UV.y)*(.7+.3*sin(TIME*.5+phase));
	else { u.x+=.18*sin(TIME*.13+phase); a=pow(max(0.,1.-dot(u,u)),1.5)*(.8+.2*sin(u.x*7.+TIME*.3+phase)); }
	ALBEDO=color.rgb; ALPHA=color.a*a;
}
