#version 440
// Фон: почти чёрный, на него падает свет цвета обложки. Дизеринг убирает полосы на тёмных градиентах.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float bass;
    vec2 size;
    vec2 lamp;      // центр обложки, px
    vec4 key;       // главный цвет
    vec4 fill;      // второй цвет
};
float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * .1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
void main() {
    vec2 px = qt_TexCoord0 * size, p = (px - lamp) / size.y;
    // медленное течение: координаты гнутся, поэтому пятна не круглые
    vec2 q = p + .11 * vec2(sin(p.y * 2.7 + time * .17), cos(p.x * 2.3 - time * .13))
               + .05 * vec2(sin(p.y * 5.9 - time * .21 + 1.7), cos(p.x * 5.1 + time * .19));
    float a = exp(-dot(q, q) * 2.1);
    vec2 r = q - vec2(.86, .42);
    float b = exp(-dot(r, r) * 1.9);
    vec2 l = q + vec2(.75, .15);
    float c = exp(-dot(l * vec2(1.3, .8), l * vec2(1.3, .8)) * 2.4);
    vec3 col = mix(key.rgb, vec3(1.), .03) * .016;
    col += key.rgb * a * (.150 + .05 * bass);
    col += fill.rgb * b * .085;
    col += fill.rgb * c * .045;
    vec2 e = qt_TexCoord0 - .5;
    col *= 1. - .55 * dot(e, e);
    col += (hash(px) + hash(px + 91.7) - 1.) * (1.6 / 255.);
    fragColor = vec4(max(col, 0.), 1.) * qt_Opacity;
}
