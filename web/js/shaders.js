(function (G) {
  const IF = G.IF || (G.IF = {});

  const HEAD = `#version 300 es
precision highp float;
precision highp int;
precision highp sampler2DShadow;
`;

  const SKY_FN = `
uniform vec3 uSunDir, uSunColor, uZenith, uHorizon, uGround;
uniform float uTime, uNight;
float hash21(vec2 p){ p = fract(p*vec2(123.34,456.21)); p += dot(p,p+45.32); return fract(p.x*p.y); }
float vnoise(vec2 p){ vec2 i=floor(p), f=fract(p); f=f*f*(3.-2.*f);
  return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x), mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x), f.y); }
float fbm2(vec2 p){ float s=0., a=.5; for(int i=0;i<5;i++){ s+=a*vnoise(p); p=p*2.03+17.; a*=.5; } return s; }
vec3 skyColor(vec3 d, float disk){
  float up = max(d.y, 0.);
  float sd = max(dot(d, uSunDir), 0.);
  vec3 c = mix(uHorizon, uZenith, pow(up, .45));
  c += uSunColor * (pow(sd, 6.)*.12 + pow(sd, 48.)*.25) * (1. - uNight*.8);
  if (d.y > 0.01) {
    vec2 uv = d.xz/(d.y+.16)*1.3 + uTime*.004;
    float cl = smoothstep(.48, .82, fbm2(uv));
    float lit = smoothstep(.45, .9, fbm2(uv + uSunDir.xz*.18));
    vec3 cc = mix(uHorizon*1.25 + uSunColor*(.18+.5*pow(sd,4.)), uZenith*.8 + uHorizon*.35, lit*.7);
    c = mix(c, cc, cl*smoothstep(.01,.2,d.y)*.85);
    if (uNight > .5) c += vec3(step(.9975, hash21(floor(d.xz/(d.y+.3)*420.)))) * (1.-cl) * .8;
  }
  c += uSunColor * disk * (smoothstep(.9993, .9996, sd) * (uNight > .5 ? 1.5 : 14.));
  if (d.y < 0.) c = mix(c, uGround, smoothstep(0., -.14, d.y));
  return c;
}
`;

  const LIGHT_FN = `
uniform vec3 uCam;
uniform samplerCube uEnv;
uniform sampler2DShadow uShadow;
uniform mat4 uShadowVP;
uniform float uEnvMips, uFogDensity, uClipY, uExposure;
uniform vec4 uLightPos[10], uLightDir[10];
uniform vec3 uLightCol[10];
uniform int uLights;
uniform float uLightScale;

float shadowAt(vec3 wp, vec3 N){
  vec4 p = uShadowVP * vec4(wp + N*.12, 1.);
  vec3 q = p.xyz/p.w*.5+.5;
  if (q.x<0.||q.x>1.||q.y<0.||q.y>1.||q.z>1.) return 1.;
  float a = fract(52.9829189*fract(dot(gl_FragCoord.xy, vec2(.06711056,.00583715))))*6.2831;
  mat2 R = mat2(cos(a), sin(a), -sin(a), cos(a));
  vec2 k[8] = vec2[](vec2(-.61,.62),vec2(.17,-.04),vec2(-.3,-.66),vec2(.64,.36),vec2(.52,-.6),vec2(-.82,-.1),vec2(.05,.86),vec2(-.18,.28));
  vec2 texel = 2.2/vec2(textureSize(uShadow,0));
  float s = 0.;
  for (int i=0;i<8;i++) s += texture(uShadow, vec3(q.xy + R*k[i]*texel, q.z - .0007));
  vec2 e = abs(q.xy-.5)*2.;
  return mix(s/8., 1., smoothstep(.85, 1., max(e.x,e.y)));
}
float ggx(float NoH, float r){ float a=r*r, a2=a*a, d=NoH*NoH*(a2-1.)+1.; return a2/(3.14159*d*d+1e-6); }
vec3 envAt(vec3 d, float lod){ return textureLod(uEnv, d, lod).rgb; }

vec3 localLights(vec3 wp, vec3 N, vec3 V, vec3 albedo, float rough, float metal){
  vec3 o = vec3(0);
  for (int i=0;i<uLights;i++){
    vec3 L = uLightPos[i].xyz - wp; float d = length(L); L /= d;
    float range = uLightPos[i].w;
    float att = max(0., 1. - d/range); att *= att;
    if (att <= 0.) continue;
    float cone = smoothstep(uLightDir[i].w, mix(uLightDir[i].w, 1., .45), dot(-L, uLightDir[i].xyz));
    float NoL = max(dot(N,L), 0.);
    vec3 H = normalize(L+V);
    float spec = min(ggx(max(dot(N,H),0.), max(rough,.12)), 30.) * mix(.04, .6, metal);
    o += uLightCol[i] * uLightScale * att * cone * (albedo*(1.-metal)*NoL + spec*NoL);
  }
  return o;
}

vec3 shade(vec3 wp, vec3 N, vec3 albedo, float rough, float metal, float ao, float sh){
  vec3 V = normalize(uCam - wp);
  float NoL = max(dot(N, uSunDir), 0.), NoV = max(dot(N,V), 1e-3);
  vec3 H = normalize(uSunDir + V);
  vec3 F0 = mix(vec3(.04), albedo, metal);
  vec3 F = F0 + (1.-F0)*pow(clamp(1.-dot(V,H),0.,1.), 5.);
  float k = (rough+1.)*(rough+1.)/8.;
  float G = NoL/(NoL*(1.-k)+k) * NoV/(NoV*(1.-k)+k);
  vec3 spec = min(ggx(max(dot(N,H),0.), max(rough,.05))*G/(4.*NoL*NoV+1e-4), 60.) * F;
  vec3 c = (albedo*(1.-metal) + spec) * uSunColor * NoL * sh;
  vec3 amb = envAt(N, uEnvMips-2.2) * .9 + uGround*(.5 - .5*N.y)*.35;
  c += amb * albedo * (1.-metal) * ao;
  vec3 R = reflect(-V, N);
  vec3 Fr = F0 + (max(vec3(1.-rough), F0) - F0)*pow(clamp(1.-NoV,0.,1.), 5.);
  c += envAt(R, rough*(uEnvMips-2.)) * Fr * ao * (1. - rough*.7);
  c += localLights(wp, N, V, albedo, rough, metal);
  return c;
}

vec3 applyFog(vec3 c, vec3 wp){
  vec3 d = wp - uCam; float dist = length(d); d /= dist;
  float f = 1. - exp(-pow(dist*uFogDensity, 1.35) * exp(-max(wp.y,0.)*.012));
  vec3 fc = envAt(normalize(vec3(d.x, .06, d.z)), 3.);
  fc += uSunColor * pow(max(dot(d, uSunDir),0.), 8.) * .12 * (1.-uNight);
  return mix(c, fc, min(f, .9));
}
`;

  const VS_STATIC = HEAD + `
layout(location=0) in vec3 aPos;
layout(location=1) in vec3 aNormal;
layout(location=2) in vec3 aColor;
layout(location=3) in vec2 aUV;
layout(location=4) in vec4 aPar;
layout(location=5) in vec4 iPos;
layout(location=6) in vec4 iScale;
uniform mat4 uVP, uModel;
uniform float uTime;
out vec3 vW, vN, vColor, vL;
out vec2 vUV;
flat out vec4 vPar;
flat out vec4 vInst;
void main(){
  float c = cos(iPos.w), s = sin(iPos.w);
  mat3 R = mat3(c,0.,-s, 0.,1.,0., s,0.,c);
  vec3 lp = R*(aPos*iScale.xyz) + iPos.xyz;
  vec3 ln = R*normalize(aNormal/iScale.xyz);
  if (aPar.w > 4.5 && aPar.w < 5.5) {
    float sway = max(aPos.y-1.5, 0.)*.012;
    lp.x += sin(uTime*1.7 + iPos.x*.3 + iPos.z*.2)*sway;
    lp.z += cos(uTime*1.3 + iPos.z*.4)*sway*.6;
  }
  vec4 w = uModel * vec4(lp,1.);
  vW = w.xyz; vN = mat3(uModel)*ln; vColor = aColor; vUV = aUV; vPar = aPar; vL = aPos*iScale.xyz; vInst = vec4(iScale.xyz, iScale.w);
  gl_Position = uVP * w;
}`;

  const FS_STATIC = HEAD + SKY_FN + LIGHT_FN + `
in vec3 vW, vN, vColor, vL;
in vec2 vUV;
flat in vec4 vPar;
flat in vec4 vInst;
uniform vec3 uTint;
uniform float uBrake, uHead, uMask;
uniform samplerCube uProbe;
uniform float uProbeMips;
uniform sampler2D uDecal;
out vec4 o;
void main(){
  if (vW.y < uClipY) discard;
  int type = int(vPar.w + .5);
  float rough = vPar.x, metal = vPar.y;
  vec3 V = normalize(uCam - vW);
  vec3 N = normalize(vN);
  if (dot(N, V) < -.15) N = -N;
  vec3 alb = vColor;
  float sh = shadowAt(vW, N);
  float ao = 1.;
  vec3 col;
  if (type == 1 || type == 11) {
    vec3 paint = type == 1 ? uTint : (dot(uTint, vec3(.33)) > .3 ? vec3(.012) : vec3(.82));
    float flake = hash21(floor(vL.xz*260.) + floor(vL.y*260.));
    vec3 base = shade(vW, N, paint*(.92 + flake*.16), .38, .55, 1., sh);
    float NoV = max(dot(N,V), 0.);
    vec3 R = reflect(-V, N);
    vec3 refl = textureLod(uProbe, R, .4).rgb;
    float F = .045 + .955*pow(clamp(1.-NoV,0.,1.), 4.);
    float sun = pow(max(dot(R, uSunDir), 0.), 260.) * 5.;
    col = base*(1.-F*.6) + refl*F + uSunColor*sun*sh + textureLod(uProbe, R, 2.2).rgb*paint*.28;
    o = vec4(applyFog(col, vW), uMask); return;
  }
  if (type == 2) {
    float NoV = max(dot(N,V), 0.);
    vec3 R = reflect(-V, N);
    float F = .14 + .86*pow(clamp(1.-NoV,0.,1.), 4.);
    col = vColor*.25 + textureLod(uProbe, R, 0.).rgb*F + uSunColor*pow(max(dot(R,uSunDir),0.), 500.)*8.*sh;
    o = vec4(applyFog(col, vW), uMask); return;
  }
  if (type == 4) {
    vec3 an = abs(N);
    vec2 g = vec2(an.x > an.z ? vW.z : vW.x, vW.y);
    vec2 cell = floor(g/vec2(2.2, 3.1)), f = fract(g/vec2(2.2, 3.1));
    float win = step(.16,f.x)*step(f.x,.84)*step(.2,f.y)*step(f.y,.78)*step(an.y, .5);
    float r = hash21(cell + floor(vInst.w*97.));
    float on = step(.62, r);
    vec3 lc = r > .93 ? vec3(.2,.9,1.) : (r > .86 ? vec3(1.,.2,.6) : vec3(1.,.62,.28));
    col = shade(vW, N, mix(alb, vec3(.01,.014,.025), win), mix(.6,.08,win), mix(.1,.6,win), 1., sh);
    col += lc*win*on*(.45 + hash21(cell*3.1)*1.6);
    col += vec3(.05,.01,.09)*exp(-vW.y*.09)*(1.-win);
    o = vec4(applyFog(col, vW), 1.); return;
  }
  if (type == 6) {
    float cover = smoothstep(.25,.65, N.y + (hash21(floor(vW.xz*3.))-.5)*.25);
    alb = mix(alb, vec3(.78,.83,.92), cover);
    rough = mix(rough, .6, cover);
  }
  if (type == 10) {
    vec4 t = texture(uDecal, gl_FrontFacing ? vUV : vec2(1.-vUV.x, vUV.y));
    o = vec4(applyFog(t.rgb*(.5 + vPar.z*2.), vW), 1.); return;
  }
  if (type == 0 && rough > .6) ao = .55 + .45*clamp(vL.y*.7, 0., 1.);
  if (type == 5) ao = .45 + .55*clamp(vL.y*.18, 0., 1.);
  col = shade(vW, N, alb, rough, metal, ao, sh);
  if (type == 5) col += alb * uSunColor * pow(max(dot(-V, uSunDir),0.), 3.) * .5 * mix(.25,1.,sh);
  if (type == 6) col += vec3(.35,.5,.8)*alb*.06 + alb*uSunColor*pow(max(dot(-V,uSunDir),0.),4.)*.14;
  if (type == 7) col = vColor*(1.6 + vPar.z*1.4)*(.9 + .1*sin(uTime*3. + vW.x));
  if (type == 8) col = vColor*(.5 + uBrake*5.);
  if (type == 9) col = vColor*(.4 + uHead*4.5);
  o = vec4(applyFog(col, vW), uMask);
}`;

  const VS_GROUND = HEAD + `
layout(location=0) in vec3 aPos;
layout(location=1) in vec3 aNormal;
layout(location=2) in vec3 aColor;
layout(location=3) in vec2 aUV;
uniform mat4 uVP;
out vec3 vW, vN, vColor;
out vec2 vUV;
void main(){ vW = aPos; vN = aNormal; vColor = aColor; vUV = aUV; gl_Position = uVP*vec4(aPos,1.); }`;

  const FS_GROUND = HEAD + SKY_FN + LIGHT_FN + `
in vec3 vW, vN, vColor;
in vec2 vUV;
uniform int uTheme, uIsRoad;
uniform sampler2D uRoadTex, uRoadNrm, uGndTex, uGndNrm, uTrail, uReflect;
uniform vec2 uTrailSize, uViewport;
uniform vec4 uIce;
uniform float uPlaneY, uHasReflect, uWaterY;
uniform vec4 uCars[6];
uniform vec3 uCarY[6];
out vec4 o;

mat3 frame(vec3 N, vec3 p, vec2 uv){
  vec3 a = dFdx(p), b = dFdy(p); vec2 u = dFdx(uv), v = dFdy(uv);
  vec3 bp = cross(b, N), ap = cross(N, a);
  vec3 T = bp*u.x + ap*v.x, B = bp*u.y + ap*v.y;
  float m = inversesqrt(max(max(dot(T,T), dot(B,B)), 1e-12));
  return mat3(T*m, B*m, N);
}
void main(){
  if (vW.y < uClipY) discard;
  vec3 N = normalize(vN);
  int type = uIsRoad == 1 ? int(vColor.g + .5) : 0;
  float ao = vColor.r;
  vec3 alb; float rough; float snow = 0., ice = 0., wet = 0.;
  vec2 duv = vW.xz/7.;
  mat3 flatT = mat3(vec3(1,0,0), vec3(0,0,1), N);
  float macro = vnoise(vW.xz*.045);
  if (type == 1 || type == 2) {
    vec2 ruv = vec2(vUV.x, vUV.y)/8.;
    vec4 t = texture(uRoadTex, ruv);
    vec3 nm = texture(uRoadNrm, ruv).xyz*2.-1.;
    mat3 T = frame(N, vW, vUV);
    N = normalize(T*nm);
    alb = t.rgb * (.85 + macro*.3); rough = t.a;
    if (uTheme == 0) {
      snow = smoothstep(.12,.35, dot(t.rgb, vec3(.33)));
      float rut = exp(-pow((abs(vUV.x)-3.6)/1.3, 2.)) * (.5 + vnoise(vW.xz*.4));
      alb *= vec3(.6,.66,.78) * (1. - .38*rut);
      rough = mix(rough, .3, rut*.6);
    }
    float halfW = uTrailSize.x - 4.;
    if (type == 1) {
      if (uTheme != 0) {
        float edge = step(halfW-.55, abs(vUV.x))*step(abs(vUV.x), halfW-.25);
        float dash = step(abs(abs(vUV.x)-halfW*.34), .09)*step(fract(vUV.y/9.), .45);
        float paint = max(edge, dash) * step(.28, texture(uRoadTex, ruv*3.1).a);
        vec3 pc = uTheme == 3 && edge < .5 ? vec3(.75,.45,.04) : vec3(.62);
        alb = mix(alb, pc, paint); rough = mix(rough, .45, paint);
      }
      if (vUV.y < 2.4 && vUV.y > 0.) {
        float ch = mod(floor(vUV.x/1.2) + floor(vUV.y/1.2), 2.);
        alb = mix(vec3(.015), vec3(.8), ch); rough = .5; snow = 0.;
      }
    } else {
      if (uTheme == 0) { alb = vec3(.72,.77,.86); rough = .65; snow = 1.; }
      else { alb = mod(floor(vUV.y/2.5), 2.) < .5 ? (uTheme == 2 ? vec3(.02,.35,.55) : vec3(.5,.02,.02)) : vec3(.68); rough = .42; }
    }
    // tyre tracks pressed into the surface
    vec2 tuv = vec2((vUV.x + uTrailSize.x)/(2.*uTrailSize.x), vUV.y/uTrailSize.y);
    vec2 tx = 1./vec2(textureSize(uTrail,0));
    float h = texture(uTrail, tuv).r;
    float hx = texture(uTrail, tuv+vec2(tx.x*1.5,0)).r - texture(uTrail, tuv-vec2(tx.x*1.5,0)).r;
    float tread = .72 + .28*step(.5, fract(vUV.y*2.4 + abs(fract(vUV.x*3.)-.5)));
    if (h + abs(hx) > .003) {
      float depth = uTheme == 0 || uTheme == 3 ? 1.6 : .35;
      N = normalize(N + T[0]*hx*depth + T[1]*(tread-.86)*h*depth*.8);
      if (uTheme == 0) { alb = mix(alb, vec3(.22,.27,.37)*tread, h*.8); rough = mix(rough, .42, h); ao *= 1.-h*.25; }
      else if (uTheme == 3) { alb = mix(alb, alb*.6, h*tread); }
      else { alb = mix(alb, vec3(.008), h*.75*tread); rough = mix(rough, .93, h*.85); }
      snow *= 1.-h*.7;
    }
    if (uTheme == 0 && vUV.y > uIce.x && vUV.y < uIce.y && type == 1) {
      float fade = smoothstep(uIce.x, uIce.x+14., vUV.y)*(1.-smoothstep(uIce.y-14., uIce.y, vUV.y));
      ice = fade * smoothstep(.3,.5, vnoise(vW.xz*.11) + .28);
    } else if (uTheme == 0 && type == 1) ice = smoothstep(.73,.8, vnoise(vW.xz*.09))*.8;
    if (ice > 0.) {
      float crack = 1.-smoothstep(0.,.025, abs(vnoise(vW.xz*.55)-.5));
      vec3 ic = mix(vec3(.035,.11,.17), vec3(.09,.2,.28), vnoise(vW.xz*.3)) + crack*.14;
      alb = mix(alb, ic, ice*(1.-h*.55)); rough = mix(rough, .045 + h*.6, ice); snow *= 1.-ice;
      N = normalize(mix(N, vec3(0,1,0), ice*.85));
    }
    if (uTheme == 2) {
      wet = smoothstep(.42,.62, vnoise(vW.xz*.13)*.7 + vnoise(vW.xz*.6)*.3);
      wet *= 1.-h*.7;
      alb *= mix(1., .45, wet); rough = mix(rough*.75, .03, wet);
      vec2 rp = vW.xz*2.3; vec2 cell = floor(rp); float ph = fract(uTime*1.4 + hash21(cell));
      vec2 dp = fract(rp)-.5; float ring = sin((length(dp)-ph*.45)*46.)*step(abs(length(dp)-ph*.45), .07)*(1.-ph);
      N = normalize(mix(N, vec3(0,1,0), wet*.9) + vec3(dp.x,0,dp.y)*ring*.9*wet);
    }
    if (uTheme == 1) wet = 0.;
  } else {
    vec4 t = texture(uGndTex, duv);
    vec3 nm = texture(uGndNrm, duv).xyz*2.-1.;
    N = normalize(flatT*nm);
    alb = t.rgb*(.82 + macro*.36); rough = t.a;
    float slope = 1.-normalize(vN).y;
    if (uTheme == 0) { alb = mix(alb, vec3(.09,.095,.11), smoothstep(.2,.36,slope)); snow = 1.-smoothstep(.16,.3,slope); }
    else if (uTheme == 1) {
      vec3 grass = vec3(.055,.17,.035)*(.6 + t.r + macro*.5);
      float g = smoothstep(.3, 2.2, vW.y + macro*1.6 - 1.);
      alb = mix(alb, grass, g); rough = mix(rough, .9, g);
      alb *= mix(1., .55, smoothstep(.5,0., vW.y-uWaterY));
    } else if (uTheme == 3) {
      float band = fract(vW.y*.16 + vnoise(vW.xz*.03)*.6);
      alb = mix(alb, mix(vec3(.3,.09,.035), vec3(.5,.22,.09), band), smoothstep(.12,.3,slope));
    }
  }
  // contact shadow under the cars
  for (int i=0;i<6;i++){
    vec2 d = vW.xz - uCars[i].xy;
    if (dot(d,d) > 16.) continue;
    vec2 q = vec2(d.x*uCars[i].w - d.y*uCars[i].z, d.x*uCars[i].z + d.y*uCars[i].w);
    float k = length(max(abs(q)-vec2(.55,1.55), 0.));
    float lift = clamp(1. - (uCarY[i].x - vW.y)*.6, 0., 1.);
    ao *= 1. - .72*lift*(1.-smoothstep(0., .9, k));
  }
  float sh = shadowAt(vW, normalize(vN));
  vec3 V = normalize(uCam - vW);
  vec3 col = shade(vW, N, alb, rough, 0., ao, sh);
  if (snow > 0.) {
    float wrap = max(0., (dot(N,uSunDir)+.55)/1.55) - max(dot(N,uSunDir),0.);
    float back = pow(max(dot(-V, uSunDir), 0.), 4.);
    col += alb * snow * uSunColor * (wrap*vec3(.16,.22,.36)*mix(.4,1.,sh) + back*vec3(.34,.24,.22)*mix(.3,1.,sh));
    col += alb * snow * vec3(.02,.05,.11) * (1.-sh);
    vec2 cell = floor(vW.xz*26.);
    float spark = step(.985, hash21(cell)) * pow(max(dot(N, normalize(uSunDir+V + (vec3(hash21(cell+3.),0,hash21(cell+9.))-.5)*.7)),0.), 30.);
    col += uSunColor*spark*snow*sh*1.6 * (1.-smoothstep(12.,45., length(uCam-vW)));
  }
  float mirror = max(ice, wet);
  if (mirror > .01 && uHasReflect > .5 && abs(vW.y - uPlaneY) < .7) {
    vec2 uv = gl_FragCoord.xy/uViewport + N.xz*.035;
    vec3 r = textureLod(uReflect, uv, 0.).rgb;
    float F = .12 + .88*pow(clamp(1.-dot(N,V),0.,1.), 3.5);
    col = col*(1.-mirror*F*.7) + r*mirror*F*(uTheme == 2 ? 1.25 : 1.05);
  }
  o = vec4(applyFog(col, vW), 1.);
}`;

  const FS_WATER = HEAD + SKY_FN + LIGHT_FN + `
in vec3 vW, vN, vColor;
in vec2 vUV;
uniform int uTheme;
uniform sampler2D uReflect;
uniform vec2 uViewport;
uniform float uHasReflect;
out vec4 o;
void main(){
  vec3 V = normalize(uCam - vW);
  float frozen = uTheme == 0 ? 1. : 0.;
  float t = uTime*(1.-frozen);
  vec2 p = vW.xz;
  float e = .25;
  #define H(q) (vnoise((q)*.22 + vec2(t*.35, t*.2))*.6 + vnoise((q)*.71 - vec2(t*.5, -t*.33))*.28 + vnoise((q)*1.9 + t*.8)*.1)
  float amp = mix(uTheme == 1 ? 1.1 : .6, .07, frozen);
  vec3 N = normalize(vec3((H(p-vec2(e,0))-H(p+vec2(e,0)))*amp, 2.*e, (H(p-vec2(0,e))-H(p+vec2(0,e)))*amp));
  N = normalize(mix(N, vec3(0,1,0), smoothstep(40., 500., length(uCam-vW))*.85));
  float F = .05 + .95*pow(clamp(1.-dot(N,V),0.,1.), 4.);
  vec3 refl;
  if (uHasReflect > .5) refl = textureLod(uReflect, gl_FragCoord.xy/uViewport + N.xz*.06, frozen > .5 ? 0. : 0.).rgb;
  else refl = envAt(reflect(-V,N), 0.);
  float sh = shadowAt(vW, vec3(0,1,0));
  vec3 deep = uTheme == 1 ? vec3(.0,.085,.12) : (uTheme == 3 ? vec3(.008,.08,.07) : vec3(.03,.09,.14));
  vec3 col = deep*(uSunColor*.3*sh + envAt(vec3(0,1,0), uEnvMips-2.));
  if (frozen > .5) {
    float crack = 1.-smoothstep(0.,.018, abs(vnoise(p*.31)-.5));
    float drift = smoothstep(.55,.8, vnoise(p*.06)*.7 + vnoise(p*.4)*.3);
    col += crack*.09;
    F = max(F, .42);
    col = mix(mix(col, refl, F), vec3(.7,.76,.86)*(uSunColor*.22*sh + envAt(vec3(0,1,0), uEnvMips-2.)), drift*.85);
  } else col = mix(col, refl, clamp(F + .1, 0., 1.));
  vec3 R = reflect(-V, N);
  col += uSunColor * pow(max(dot(R, uSunDir),0.), 380.) * (frozen > .5 ? 3. : 10.) * sh;
  o = vec4(applyFog(col, vW), 1.);
}`;

  const VS_DEPTH = VS_STATIC;
  const FS_DEPTH = HEAD + `out vec4 o; void main(){ o = vec4(1.); }`;

  const VS_FULL = HEAD + `
out vec2 vUV;
void main(){ vec2 p = vec2((gl_VertexID<<1)&2, gl_VertexID&2); vUV = p; gl_Position = vec4(p*2.-1., 0., 1.); }`;

  const FS_SKY = HEAD + SKY_FN + `
in vec2 vUV;
uniform mat4 uInvVP;
uniform vec3 uCam;
out vec4 o;
void main(){
  vec4 w = uInvVP * vec4(vUV*2.-1., 1., 1.);
  vec3 d = normalize(w.xyz/w.w - uCam);
  o = vec4(skyColor(d, 1.), 1.);
}`;

  const VS_PART = HEAD + `
layout(location=0) in vec2 aCorner;
layout(location=1) in vec4 iA;
layout(location=2) in vec4 iB;
uniform mat4 uVP;
uniform vec3 uRight, uUp;
out vec2 vC; out vec4 vColor; out float vSeed;
void main(){
  vec3 w = iA.xyz + (uRight*aCorner.x + uUp*aCorner.y)*iA.w;
  vC = aCorner; vColor = iB; vSeed = fract(float(gl_InstanceID)*.6180339);
  gl_Position = uVP*vec4(w,1.);
}`;
  const FS_PART = HEAD + `
in vec2 vC; in vec4 vColor; in float vSeed;
out vec4 o;
float h(vec2 p){ return fract(sin(dot(p, vec2(12.9898,78.233)))*43758.5453); }
float n(vec2 p){ vec2 i=floor(p), f=fract(p); f=f*f*(3.-2.*f);
  return mix(mix(h(i),h(i+vec2(1,0)),f.x), mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x), f.y); }
void main(){
  float r = length(vC);
  if (r > 1.) discard;
  float a = (1.-r*r) * (.55 + .75*n(vC*2.6 + vSeed*31.));
  o = vec4(vColor.rgb, clamp(a*vColor.a, 0., 1.));
}`;

  const VS_WEATHER = HEAD + `
layout(location=0) in vec2 aCorner;
uniform mat4 uVP;
uniform vec3 uCam, uRight, uUp;
uniform float uTime, uRain;
out vec2 vC;
float h(float n){ return fract(sin(n*91.3458)*47453.5453); }
void main(){
  float id = float(gl_InstanceID);
  vec3 box = vec3(46., 22., 46.);
  vec3 vel = uRain > .5 ? vec3(1.5, -24., 0.) : vec3(sin(uTime*.6+id)*.7, -1.9, cos(uTime*.5+id*1.7)*.7);
  vec3 p = vec3(h(id), h(id+17.), h(id+43.))*box + vel*uTime;
  p = mod(p - uCam, box) - box*.5 + uCam;
  vec3 w = uRain > .5 ? p + uRight*aCorner.x*.008 + vec3(-.03,.55,0)*aCorner.y
                      : p + (uRight*aCorner.x + uUp*aCorner.y)*(.022 + .03*h(id+5.));
  vC = aCorner;
  gl_Position = uVP*vec4(w,1.);
}`;
  const FS_WEATHER = HEAD + `
in vec2 vC; uniform float uRain; out vec4 o;
void main(){
  if (uRain > .5) o = vec4(vec3(.45,.55,.75), .28*(1.-abs(vC.y)));
  else { float r = length(vC); if (r>1.) discard; o = vec4(vec3(.9,.93,1.), .75*(1.-r)); }
}`;

  const VS_CONE = HEAD + `
layout(location=0) in vec3 aPos;
layout(location=1) in vec3 aNormal;
layout(location=3) in vec2 aUV;
uniform mat4 uVP, uModel;
out vec3 vW, vN; out float vT;
void main(){ vec4 w = uModel*vec4(aPos,1.); vW = w.xyz; vN = mat3(uModel)*aNormal; vT = aUV.y; gl_Position = uVP*w; }`;
  const FS_CONE = HEAD + `
in vec3 vW, vN; in float vT;
uniform vec3 uCam, uColor; uniform float uStrength, uGroundY, uTime;
out vec4 o;
void main(){
  vec3 V = normalize(uCam - vW);
  float edge = pow(clamp(abs(dot(normalize(vN), V)),0.,1.), 2.2);
  float dust = .82 + .18*sin(vW.x*3.1 + uTime*5.)*sin(vW.z*2.7 - uTime*4.);
  float a = uStrength * edge * pow(max(1.-vT,0.), 1.6) * smoothstep(0.,.05,vT) * smoothstep(-.05,.6, vW.y-uGroundY) * dust;
  o = vec4(uColor*a, 1.);
}`;

  const VS_TRAIL = HEAD + `
layout(location=0) in vec3 aP;
out float vA;
void main(){ vA = aP.z; gl_Position = vec4(aP.xy, 0., 1.); }`;
  const FS_TRAIL = HEAD + `in float vA; out vec4 o; void main(){ o = vec4(vA, 0., 0., 1.); }`;

  const FS_DOWN = HEAD + `
in vec2 vUV; uniform sampler2D uTex; uniform vec2 uTexel; uniform float uThreshold;
out vec4 o;
void main(){
  vec3 c = vec3(0);
  c += texture(uTex, vUV + uTexel*vec2(-1,-1)).rgb + texture(uTex, vUV + uTexel*vec2(1,-1)).rgb;
  c += texture(uTex, vUV + uTexel*vec2(-1,1)).rgb + texture(uTex, vUV + uTexel*vec2(1,1)).rgb;
  c *= .25;
  if (uThreshold > 0.) { float l = max(c.r, max(c.g,c.b)); c *= max(l-uThreshold, 0.)/max(l, 1e-4); c = min(c, vec3(12.)); }
  o = vec4(c, 1.);
}`;
  const FS_UP = HEAD + `
in vec2 vUV; uniform sampler2D uTex; uniform vec2 uTexel;
out vec4 o;
void main(){
  vec3 c = texture(uTex, vUV).rgb*4.;
  c += (texture(uTex, vUV+uTexel*vec2(1,0)).rgb + texture(uTex, vUV-uTexel*vec2(1,0)).rgb + texture(uTex, vUV+uTexel*vec2(0,1)).rgb + texture(uTex, vUV-uTexel*vec2(0,1)).rgb)*2.;
  c += texture(uTex, vUV+uTexel).rgb + texture(uTex, vUV-uTexel).rgb + texture(uTex, vUV+uTexel*vec2(1,-1)).rgb + texture(uTex, vUV+uTexel*vec2(-1,1)).rgb;
  o = vec4(c/16., 1.);
}`;

  const FS_FINAL = HEAD + `
in vec2 vUV;
uniform sampler2D uColorTex, uDepthTex, uBloomTex;
uniform mat4 uInvVP, uPrevVP;
uniform float uBlur, uSpeed, uNitro, uExposure, uSat, uContrast, uTime, uBloom;
uniform vec3 uLift, uGain;
uniform vec2 uSunUV; uniform float uRays;
out vec4 o;
float h(vec2 p){ return fract(52.9829189*fract(dot(p, vec2(.06711056,.00583715)))); }
vec3 aces(vec3 x){ return clamp((x*(2.51*x+.03))/(x*(2.43*x+.59)+.14), 0., 1.); }
void main(){
  vec2 uv = vUV;
  vec2 fromC = uv - vec2(.5,.52);
  vec4 base = texture(uColorTex, uv);
  float ca = .0006 + uNitro*.0035;
  vec3 col = vec3(texture(uColorTex, uv - fromC*ca*2.).r, base.g, texture(uColorTex, uv + fromC*ca*2.).b);
  if (uBlur > 0. && base.a > .5) {
    float z = texture(uDepthTex, uv).r;
    vec4 w = uInvVP * vec4(uv*2.-1., z*2.-1., 1.); w /= w.w;
    vec4 p = uPrevVP * w;
    vec2 vel = (uv - (p.xy/p.w*.5+.5)) * uBlur;
    vel += fromC * smoothstep(.12,.7,length(fromC)) * uSpeed * .055;
    float l = length(vel);
    if (l > .06) vel *= .06/l;
    if (l > .0008) {
      float j = h(gl_FragCoord.xy) - .5, n = 1.;
      for (int i=0;i<10;i++){
        vec4 s = texture(uColorTex, uv - vel*((float(i)+j)/10.));
        if (s.a > .5) { col += s.rgb; n += 1.; }
      }
      col /= n;
    }
  }
  col += texture(uBloomTex, uv).rgb * uBloom;
  if (uRays > 0.) {
    vec2 step_ = (uSunUV - uv)/24.; vec2 q = uv + step_*h(gl_FragCoord.xy); vec3 acc = vec3(0); float fall = 1.;
    for (int i=0;i<24;i++){ q += step_; acc += texture(uBloomTex, q).rgb*fall; fall *= .93; }
    col += acc/24. * uRays;
  }
  col = aces(col*uExposure);
  col = pow(col, vec3(1./2.2));
  float lum = dot(col, vec3(.2126,.7152,.0722));
  col = mix(vec3(lum), col, uSat);
  col = (col - .5)*uContrast + .5;
  col = col*uGain + uLift*(1.-col);
  if (uNitro > 0.) {
    float a = atan(fromC.y, fromC.x);
    float streak = step(.93, h(vec2(floor(a*90.), floor(uTime*24.)))) * smoothstep(.45,.75,length(fromC));
    col += streak*uNitro*vec3(.35,.6,1.)*.3;
  }
  col *= 1. - dot(fromC,fromC)*.55;
  col += (h(gl_FragCoord.xy + fract(uTime)*91.) - .5)*.022;
  o = vec4(clamp(col,0.,1.), 1.);
}`;

  IF.shaders = { VS_STATIC, FS_STATIC, VS_GROUND, FS_GROUND, FS_WATER, VS_DEPTH, FS_DEPTH, VS_FULL, FS_SKY, VS_PART, FS_PART,
    VS_WEATHER, FS_WEATHER, VS_CONE, FS_CONE, VS_TRAIL, FS_TRAIL, FS_DOWN, FS_UP, FS_FINAL };
})(globalThis);
