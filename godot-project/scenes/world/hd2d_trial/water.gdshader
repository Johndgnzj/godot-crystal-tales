shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// 溪流：像素格化的雙層波紋，往南流。
varying vec2 xz;
float hash(vec2 p){vec3 q=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n2(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);}
void vertex(){xz=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;}
void fragment(){
	vec2 p=floor(xz*32.)/32.;
	float a=n2(vec2(p.x*2.2,p.y*.9-TIME*.55)),b=n2(vec2(p.x*4.6+7.,p.y*1.7-TIME*.9));
	float w=a*.6+b*.4;
	vec3 c=mix(vec3(.05,.20,.27),vec3(.12,.40,.46),smoothstep(.25,.65,w));
	c=mix(c,vec3(.62,.84,.86),step(.74,w));
	ALBEDO=c; EMISSION=c*.12;
}
