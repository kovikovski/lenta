#version 440
// 64 столбика-капсулы со свечением и падающими пиками. Растут от края: снизу вверх или, при flip, сверху вниз.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float flip;
    float gain;     // яркость
    vec2 size;
    vec4 key;
    vec4 fill;
    mat4 v0; mat4 v1; mat4 v2; mat4 v3;
    mat4 p0; mat4 p1; mat4 p2; mat4 p3;
};
const int N = 64;
float at(mat4 m, int k) { return m[k & 3][k >> 2]; }
float val(int i) { int k = i & 15; return i < 16 ? at(v0, k) : i < 32 ? at(v1, k) : i < 48 ? at(v2, k) : at(v3, k); }
float peak(int i) { int k = i & 15; return i < 16 ? at(p0, k) : i < 32 ? at(p1, k) : i < 48 ? at(p2, k) : at(p3, k); }
float capsule(vec2 p, float x, float a, float b, float r) {
    return length(vec2(p.x - x, p.y - clamp(p.y, a, b))) - r;
}
void main() {
    vec2 px = vec2(qt_TexCoord0.x, flip > .5 ? qt_TexCoord0.y : 1. - qt_TexCoord0.y) * size;
    float pitch = size.x / float(N), rad = pitch * .235, room = size.y - rad * 2. - pitch * 1.1;
    int me = int(floor(px.x / pitch));
    vec3 col = vec3(0.);
    float alpha = 0.;
    for (int k = -3; k <= 3; k++) {
        int i = me + k;
        if (i < 0 || i >= N) continue;
        // при flip порядок вывернут: басы снизу в центре, сверху по краям
        int j = flip > .5 ? (i < 32 ? 31 - i : 95 - i) : i;
        float v = val(j), x = (float(i) + .5) * pitch, top = rad + v * room;
        float d = capsule(px, x, rad * -4., top, rad);
        float up = clamp(px.y / size.y, 0., 1.), lit = .35 + .65 * smoothstep(.0, .75, v);
        vec3 body = mix(fill.rgb * .55, key.rgb, smoothstep(.0, .7, up));
        body = mix(body, mix(key.rgb, vec3(1.), .55), smoothstep(top - pitch * 1.6, top + rad, px.y) * smoothstep(.12, .6, v));
        float in_ = 1. - smoothstep(-.6, .6, d);
        float halo = exp(-max(d, 0.) / (pitch * .62)) * .16 * v;
        col += body * lit * in_ * (1. - alpha) + key.rgb * halo * (1. - in_);
        alpha = max(alpha, in_ * lit);
        float ph = peak(j), py = rad + ph * room + pitch * .85;
        float dot_ = 1. - smoothstep(-.6, .6, length(px - vec2(x, py)) - rad * .62);
        dot_ *= smoothstep(.02, .10, ph) * .8;
        col += mix(key.rgb, vec3(1.), .7) * dot_;
        alpha = max(alpha, dot_);
    }
    float side = smoothstep(0., .05, qt_TexCoord0.x) * smoothstep(1., .985, qt_TexCoord0.x);
    // альфа по самому яркому каналу: свечение складывается с фоном, а не затемняет его
    fragColor = vec4(col, max(alpha * .9, 0.)) * side * gain * qt_Opacity;
}
