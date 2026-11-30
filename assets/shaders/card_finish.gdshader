shader_type canvas_item;
render_mode unshaded;
uniform sampler2D surface_roughness : filter_linear_mipmap;
uniform vec2 face_size = vec2(252.0,354.0);
uniform vec4 artwork_rect = vec4(0.0);
uniform bool has_artwork = false;
// 0.18.0 foil: 0 none, 1 闪光 (glare), 2 微光 (+ angle glitter), 3 炫彩 (+ iridescence), 4 爆闪 (+ stronger glare and a rainbow rim).
uniform int foil = 0;
uniform float foil_seed = 0.0;
uniform vec2 foil_tilt = vec2(0.0);
varying vec2 face_position;
varying float face_angle;

void vertex() {
 face_position=VERTEX;
 face_angle=atan(MODEL_MATRIX[0].y,MODEL_MATRIX[0].x);
}

float foil_hash(vec2 p) {
 return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}

vec3 foil_hue(float h) {
 return clamp(abs(mod(h*6.0+vec3(0.0,4.0,2.0),6.0)-3.0)-1.0,0.0,1.0);
}

// Light added on top of the printed face, driven by the viewing angle (foil_tilt from the pointer or the phone,
// plus the card's own rotation in the hand fan) rather than by timers: a soft glare slides opposite to the viewer,
// a fine pattern sits a little "below" the surface (parallax) and the rainbow and glitter only catch at some angles.
vec3 foil_light(vec2 p) {
 vec2 tilt=foil_tilt+vec2(sin(face_angle)*0.35,0.0);
 float lean=clamp(length(tilt),0.0,1.3);
 vec2 glare_center=vec2(0.5)-tilt*0.6;
 vec2 d=(p-glare_center)*vec2(1.0,0.72);
 float glare=exp(-dot(d,d)*6.0);
 vec3 light=vec3(1.0,0.98,0.94)*glare*(foil==1?0.2:0.13);
 if(foil==1) return light;
 vec2 deep=p+tilt*0.04;
 if(foil>=2){
  vec2 grid=deep*vec2(30.0,42.0);
  float pick=foil_hash(floor(grid)+foil_seed);
  float facing=max(0.0,cos(pick*6.2832-atan(tilt.y,tilt.x+1e-4)));
  float star=smoothstep(0.3,0.0,length(fract(grid)-0.5))*step(0.78,pick);
  light+=vec3(1.0,0.96,0.86)*star*pow(facing,6.0)*smoothstep(0.05,0.45,lean)*(0.7+glare)*1.3;
 }
 if(foil>=3){
  float shift=dot(deep-0.5,vec2(0.9,0.6))*1.3+tilt.x*0.8-tilt.y*0.55+sin((deep.x+deep.y)*70.0)*0.015;
  float visible=clamp(glare*1.3,0.0,1.0)*0.85+lean*0.06;
  light+=foil_hue(fract(shift))*visible*(foil>=4?0.3:0.2);
 }
 if(foil>=4){
  float edge=1.0-smoothstep(0.0,0.03,min(min(p.x,1.0-p.x),min(p.y,1.0-p.y)));
  light+=foil_hue(fract(p.y*0.8+p.x*0.4+tilt.x*0.7))*edge*(0.15+lean*0.5);
  light+=vec3(1.0,0.95,0.84)*pow(glare,3.0)*0.22;
 }
 return light;
}

void fragment() {
 vec4 ink=COLOR;
 vec2 p=face_position/face_size;
 float inside=step(0.008,p.x)*step(p.x,0.992)*step(0.008,p.y)*step(p.y,0.992);
 float art=step(artwork_rect.x,face_position.x)*step(face_position.x,artwork_rect.z)*step(artwork_rect.y,face_position.y)*step(face_position.y,artwork_rect.w);
 float printed=smoothstep(0.28,0.64,max(ink.r,max(ink.g,ink.b)));
 float substrate=inside*(1.0-art*float(has_artwork))*(1.0-printed);
 // Soft reflected light and a darker reflected room distinguish coated
 // metal from a flat fill. No scrolling sheen or decorative hatch pattern.
 // Artwork and pale glyphs keep their original colors and contrast.
 vec2 reflection=p-vec2(0.12+sin(face_angle)*0.38,0.16);
 float softbox=exp(-dot(reflection*vec2(2.4,0.9),reflection*vec2(2.4,0.9)));
 float shoulder=exp(-pow((p.x-0.96)/0.10,2.0));
 float room=exp(-pow((p.x-0.66)/0.23,2.0));
	float wear=texture(surface_roughness,p).r-0.5;
	vec3 finish=ink.rgb*(0.78+softbox*0.32-room*0.12)
	 +vec3(0.96,0.98,1.0)*(softbox*0.14+shoulder*0.095+wear*0.015);
 vec3 color=mix(ink.rgb,finish,substrate);
 // Foil sits mostly on the art and the coated substrate, lightly on printed glyphs so text stays readable.
 if(foil>0) color+=foil_light(p)*inside*(1.0-printed*0.6);
 COLOR=vec4(color,ink.a);
}
