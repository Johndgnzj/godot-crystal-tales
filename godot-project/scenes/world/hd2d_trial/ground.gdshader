shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// 改自 hd2d-world-builder（MIT）的 pixel_ground：雙尺度取樣打散重複；道路改讀 40x40 藍圖遮罩。
uniform sampler2D grass : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D path : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform float span = 5.;           // 路面貼圖一張鋪幾公尺
varying vec2 xz;
float hash(vec2 p){vec3 q=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n2(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);}
void vertex(){xz=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;}
void fragment(){
	vec2 p=floor(xz*64.)/64.;
	float a=n2(p*.35),b=n2(p*1.6),c=n2(p*5.2);
	vec2 r=mat2(vec2(.79,.61),vec2(-.61,.79))*p;
	vec3 g=mix(texture(grass,p/7.).rgb,texture(grass,r/6.).rgb,smoothstep(.3,.7,n2(p*.6)));
	g*=vec3(.80,.84,.78)*(.80+.38*a+.10*c);
	vec2 q=p+.55*(vec2(b,n2(p*1.6+31.))-.5)+.22*(vec2(c,n2(p*5.2+17.))-.5);
	vec3 m=texture(mask,q/40.).rgb;
	vec3 d=mix(texture(path,p/span).rgb,texture(path,r/span).rgb,smoothstep(.4,.6,n2(p*.5+9.)))*vec3(.86,.80,.74)*(.80+.26*a+.12*b);
	float w=m.r;
	vec3 col=mix(g,g*vec3(.80,.72,.62),smoothstep(.22,.42,w)*.7);
	col=mix(col,d,step(.44,w));
	col*=1.-.22*smoothstep(.60,.44,w)*step(.44,w);
	col*=mix(1.,.62,smoothstep(.35,.9,m.g));
	ALBEDO=col; ROUGHNESS=1.;
}
