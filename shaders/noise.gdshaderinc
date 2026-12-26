float hash(vec2 p) {
    vec3 q = fract(p.xyx * vec3(.1031,.11369,.13787));
    q += dot(q,q.yzx+19.19);
    return fract((q.x+q.y)*q.z);
}
float noise2(vec2 p) {
    vec2 i=floor(p), f=fract(p);
    f=f*f*(3.-2.*f);
    return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
mat2 rot(float a) {
    return mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
}
float fbm(vec2 p) {
    float v=0., a=.5;
    for(int i=0;i<7;i++){
        v+=a*noise2(p);
        p=mat2(vec2(1.63,1.26),vec2(-1.26,1.63))*p+5.8;
        a*=.51;
    }
    return v;
}
