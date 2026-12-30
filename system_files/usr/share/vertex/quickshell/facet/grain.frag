#version 440
// Brushed metal: fine streaks and a few soft bands of light, drawn by the graphics chip over
// a plate that already has its colour. Nothing moves, so it only costs something when redrawn.
// After a change: pyside6-qsb --glsl "300 es,330" -o grain.frag.qsb grain.frag  (tests check it was done)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float strength;   // the streaks
    float sheen;      // the bands of light
    float corner;     // the cut at the bottom right (0: none)
    vec2 size;        // in pixels
    vec2 slants;      // how far the left and right sides lean
    vec4 folds;       // the background's two folds: where each starts, how far it leans (0: none)
    vec4 ink;         // the dark streaks' colour (a deep shade of the metal)
};
float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y) - 0.5;
}
float brushed(vec2 p) {
    return noise(vec2(p.x / 130.0, p.y * 1.25)) * 0.95 + noise(vec2(p.x / 34.0 + 71.0, p.y * 1.2 + 13.5)) * 0.65
         + noise(vec2(p.x / 380.0 + 9.0, p.y * 0.36 + 5.0)) * 0.28 + noise(vec2(p.x / 7.0, p.y + 401.0)) * 0.2;
}
void main() {
    vec2 p = qt_TexCoord0 * size;
    float t = qt_TexCoord0.y;
    float m = 1.0;
    if (slants.x > 0.0) m *= clamp(p.x - slants.x * (1.0 - t) + 0.5, 0.0, 1.0);
    if (slants.y > 0.0) m *= clamp(size.x - slants.y * t - p.x + 0.5, 0.0, 1.0);
    if (slants.y < 0.0) m *= clamp(size.x + slants.y * (1.0 - t) - p.x + 0.5, 0.0, 1.0);      // leaning the other way (the clock's block)
    if (corner > 0.0) m *= clamp(((size.x - p.x) / 0.55 + size.y - p.y - corner) * 0.5 + 0.5, 0.0, 1.0);
    vec2 g = p;
    float turn = 0.0;
    if (folds.x > 0.0) {      // each sheet of the background is brushed its own way
        if (p.x > folds.x + folds.y * t) { g = mat2(0.52, -0.854, 0.854, 0.52) * p; turn = 1.7; }
        if (p.x > folds.z + folds.w * t) { g = mat2(0.94, 0.342, -0.342, 0.94) * p; turn = 3.9; }
    }
    float v = brushed(g) * strength;
    float a = (p.x + 0.55 * p.y) / max(size.x, 500.0);
    float b = 0.5 + 0.5 * sin(a * 8.2 + 0.9 + turn);
    float c = 0.5 + 0.5 * sin(a * 3.1 + 4.2 + turn);
    v += (b * b * b * 0.7 + c * c * 0.5 - 0.42) * sheen;
    float k = clamp(abs(v), 0.0, 1.0) * m * qt_Opacity;
    fragColor = vec4((v > 0.0 ? vec3(1.0) : ink.rgb) * k, k);
}
