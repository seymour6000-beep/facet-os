#version 440
// Night Drive: the road, the sky and the weather, drawn by the graphics chip.
// After a change: pyside6-qsb --glsl "300 es,330" -o road.frag.qsb road.frag  (tests check it was done)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;      // seconds
    float dist;      // metres driven
    float lane;      // metres from the middle of the road
    float aspect;    // width / height
    float snow;      // 0..1
    float rain;      // 0..1
    float cloud;     // 0..1 (hides the stars)
    float dusk;      // 0..1 (glow left after sunset, or before sunrise)
    float beam;      // 0 low, 1 high
    float town;      // 0..1 how close the town's lights are
    float xmas;      // 0 or 1: lights on the trees
    float oncoming;  // metres to the car coming the other way (<= 0: none)
    float ahead;     // metres to the car in front
    float ground;    // 0..1 snow lying on the ground (comes and goes slower than it falls)
    float wet;       // 0..1 how wet the road is
    float fog;       // 0..1
    float flash;     // 0..1 lightning
    float wind;      // -1..1 pushes rain and snow sideways
    float bolt;      // which bolt this one is
    vec4 accent;
    vec4 accent2;
};

const float HORIZON = 0.47;
const float CAM = 1.55;          // eye height, metres

float hash(float n) { return fract(sin(mod(n, 4096.0) * 12.9898) * 43758.5453); }
float hash2(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(float x) { float i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(hash(i), hash(i + 1.0), f); }
float noise2(vec2 p) {
    vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash2(i), hash2(i + vec2(1, 0)), f.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), f.x), f.y);
}
// where the road's middle is, sideways. NightDrive.qml has the same sum.
float road(float d) { return 26.0 * sin(d * 0.0031) + 17.0 * sin(d * 0.0085 + 1.3); }
float slope(float d) { return 26.0 * 0.0031 * cos(d * 0.0031) + 17.0 * 0.0085 * cos(d * 0.0085 + 1.3); }
float bend(float z) { return road(dist + z) - road(dist) - slope(dist) * z; }

float ridge(float x, float s, float o) { return noise(x * s + o) * 0.6 + noise(x * s * 2.3 + o * 1.7) * 0.28 + noise(x * s * 6.1 + o) * 0.12; }

void main() {
    vec2 uv = qt_TexCoord0;
    float x = (uv.x - 0.5) * aspect, up = HORIZON - uv.y;
    float px = fwidth(uv.y);
    float turn = slope(dist) * 1.4;
    vec3 sky = mix(vec3(0.030, 0.042, 0.095), vec3(0.006, 0.010, 0.030), smoothstep(0.0, 0.5, up));
    sky += dusk * (vec3(0.42, 0.16, 0.10) * exp(-max(up, 0.0) * 9.0) + vec3(0.10, 0.06, 0.16) * exp(-max(up, 0.0) * 3.5));
    sky = mix(sky, vec3(0.040, 0.047, 0.070), cloud * 0.75);
    sky = mix(sky, vec3(0.105, 0.112, 0.130) * (0.9 + 0.2 * noise2(vec2(x * 1.6 + time * 0.05, up * 4.0))), fog * exp(-max(up, 0.0) * 2.2));
    sky += flash * vec3(0.30, 0.33, 0.46) * (0.35 + 0.65 * noise2(vec2(x * 2.2 + bolt, up * 5.0)));
    vec3 col = sky;
    float sx = x + turn;
    if (up > -0.02) {
        // stars
        float clear = (1.0 - cloud) * (1.0 - 0.8 * fog);
        vec2 g = vec2(sx, up) * 70.0, id = floor(g);
        float h = hash2(id + 7.0);
        if (h > 0.86) {
            vec2 c = vec2(hash2(id + 1.3), hash2(id + 4.7)) * 0.7 + 0.15;
            float r = length(fract(g) - c), b = (h - 0.86) / 0.14;
            col += clear * smoothstep(0.02, 0.2, up) * (0.35 + 0.65 * b) * smoothstep(0.06 + 0.07 * b * b, 0.0, r) * (0.75 + 0.25 * sin(time * (1.0 + 3.0 * b) + h * 90.0)) * mix(vec3(0.75, 0.84, 1.0), vec3(1.0, 0.92, 0.8), hash2(id));
        }
        // northern lights in your accent colours
        float w = noise(sx * 1.6 + time * 0.03) * 0.13 + noise(sx * 4.0 - time * 0.05) * 0.05 + 0.13;
        float curtain = smoothstep(w, w + 0.015, up) * exp(-(up - w) * 9.0);
        float rays = 0.45 + 0.55 * noise(sx * 34.0 + time * 0.22 + noise(sx * 5.0) * 4.0);
        float patchy = smoothstep(0.35, 0.8, noise(sx * 1.1 - time * 0.02 + 3.0));
        col += clear * clear * curtain * rays * patchy * mix(accent.rgb, accent2.rgb, smoothstep(0.0, 0.25, up - w)) * 0.62;
        // the town's glow, then three rows of hills
        col += (0.10 + 0.55 * town) * vec3(1.0, 0.62, 0.30) * exp(-pow(sx * (2.2 - town), 2.0)) * exp(-max(up, 0.0) * (22.0 - 9.0 * town)) * 0.55;
        // clouds drifting over, lit from inside by lightning
        float cl = noise2(vec2(sx * 2.0 + time * 0.018, up * 7.0)) * 0.6 + noise2(vec2(sx * 5.0 + time * 0.03, up * 15.0 + 4.0)) * 0.4;
        col += cloud * smoothstep(0.42, 0.85, cl) * smoothstep(0.02, 0.2, up) * (vec3(0.020, 0.023, 0.034) + flash * vec3(0.20, 0.22, 0.30));
        if (flash > 0.25) {
            float bx = (hash(bolt) - 0.5) * aspect * 0.8, wob = (noise(up * 26.0 + bolt * 7.0) - 0.5) * 0.10 + (noise(up * 90.0 + bolt) - 0.5) * 0.02;
            float bd = abs(x - bx - wob * (1.2 - up));
            col += smoothstep(0.02, 0.06, up) * flash * (vec3(0.95, 0.96, 1.0) * smoothstep(0.0032, 0.0008, bd) + vec3(0.40, 0.42, 0.75) * exp(-bd * 42.0) * 0.45);
        }
        vec3 haze = mix(vec3(0.050, 0.062, 0.115), vec3(0.075, 0.085, 0.120), max(cloud, ground)) + flash * 0.05;
        for (int i = 0; i < 3; i++) {
            float f = float(i), top = ridge(x + turn * (1.0 + f * 0.7) + 40.0, 2.4 + f * 2.4, f * 17.0) * (0.17 - f * 0.045);
            float m = smoothstep(px, -px, up - top);
            vec3 hc = haze * (0.62 - f * 0.17) + ground * 0.03 * smoothstep(0.06, 0.0, top - up);
            col = mix(col, mix(hc, sky, fog * (0.92 - f * 0.12)), m);
        }
        // lit windows near the horizon as the town comes closer
        vec2 wg = vec2((x + turn * 2.4) * 150.0, up * 210.0), wi = floor(wg);
        float lit = step(1.0 - 0.30 * town, hash2(wi + 11.0)) * step(0.0, up) * step(up, 0.012 + 0.03 * ridge(wi.x / 150.0, 9.0, 3.0));
        col += (1.0 - fog * 0.85) * lit * smoothstep(0.55, 0.1, abs(x)) * vec3(1.0, 0.75, 0.42) * smoothstep(0.5, 0.15, length(fract(wg) - 0.5)) * 1.3;
    }

    float down = -up;
    float reach = mix(42.0, 95.0, beam);
    if (down > 0.0005) {
        float z = CAM / down * 0.9;                       // metres ahead
        float gx = x * z / 0.9 + lane - bend(z);          // metres from the road's middle
        float wz = dist + z;
        float aw = max(fwidth(gx), 0.0015), ax = abs(gx);
        float zw = fwidth(wz);
        float near = exp(-z / reach);
        // your headlights: two soft pools, a little to the right
        float beamx = exp(-pow((x * z / 0.9 - 0.8) / (3.4 + z * 0.20), 2.0));
        float light = (0.05 + 3.8 * near * beamx * smoothstep(2.0, 9.0, z)) ;
        float grain = mix(noise2(vec2(gx * 22.0, wz * 9.0)), 0.5, smoothstep(6.0, 40.0, z));
        vec3 verge = mix(vec3(0.050, 0.060, 0.042), vec3(0.42, 0.47, 0.56), ground) * (0.72 + 0.5 * mix(noise2(vec2(gx * 1.3, wz * 0.8)), 0.5, smoothstep(30.0, 120.0, z)));
        vec3 tar = vec3(0.105, 0.108, 0.120) * (0.80 + 0.4 * grain);
        tar *= 1.0 - 0.16 * exp(-pow((abs(ax - 1.85) - 0.85) / 0.35, 2.0));           // worn wheel tracks
        tar = mix(tar, tar * 0.55, wet);
        // snow drifting over the edges of the road, clear in the wheel tracks
        float drift = ground * smoothstep(0.25, 0.95, noise2(vec2(gx * 0.7 + 9.0, wz * 0.10)) + 0.32 * smoothstep(2.6, 4.2, ax) - 0.35 * exp(-pow((abs(ax - 1.85) - 0.85) / 0.4, 2.0)) + 0.18);
        tar = mix(tar, vec3(0.40, 0.45, 0.54), drift * 0.65);
        float isroad = smoothstep(4.35 + aw, 4.35 - aw, ax);
        vec3 s = mix(verge, tar, isroad);
        // paint: a dashed yellow middle, white edges
        float seg = fract(wz / 12.0), da = min(zw / 12.0, 0.5);
        float dash = smoothstep(0.0, da + 0.001, seg) * smoothstep(0.42 + da, 0.42, seg);
        dash = mix(dash, 0.42, smoothstep(0.15, 0.5, da));
        float mid = smoothstep(0.075 + aw, 0.075 - aw * 0.2, ax) * dash * min(1.0, 0.16 / aw);
        float edge = smoothstep(0.075 + aw, 0.075 - aw * 0.2, abs(ax - 3.75)) * min(1.0, 0.16 / aw);
        s = mix(s, vec3(0.95, 0.66, 0.13), mid * (1.0 - drift * 0.8));
        s = mix(s, vec3(0.78), edge * (1.0 - drift * 0.85));
        vec3 lamp = vec3(1.0, 0.94, 0.82);
        vec3 g3 = s * (light * lamp + vec3(0.020, 0.026, 0.050) + dusk * vec3(0.09, 0.05, 0.05) + flash * vec3(0.42, 0.45, 0.62));
        g3 += (mid + edge * 0.7) * near * 0.35 * lamp * (1.0 - drift);                 // paint shines back
        // wet road: the sky and the lights in it
        float shiny = wet * isroad * (0.6 + 0.4 * noise2(vec2(gx * 0.8, wz * 0.25)));
        g3 += shiny * (sky * 1.2 + accent.rgb * 0.02);
        if (oncoming > 0.0) {
            float ox = (-1.85 - lane + bend(oncoming)) * 0.9 / oncoming, oy = CAM * 0.9 / oncoming;
            g3 += (0.10 + shiny * 1.3) * vec3(1.0, 0.95, 0.85) * exp(-pow((x - ox) * (5.0 + oncoming * 0.18), 2.0)) * exp(-abs(down - oy) * (4.0 + oncoming * 0.05)) * smoothstep(400.0, 60.0, oncoming);
        }
        // in fog your own lights hang in front of you
        g3 += fog * near * beamx * 0.10 * vec3(0.9, 0.92, 1.0) * smoothstep(3.0, 14.0, z);
        col = mix(sky * 0.9 + vec3(0.012, 0.014, 0.022) + fog * vec3(0.004, 0.004, 0.006), g3, exp(-z / mix(mix(320.0, 130.0, max(max(snow, rain), cloud * 0.5)), 24.0, fog)));
    }

    // along the road, far to near: trees, posts with reflectors
    for (int i = 26; i >= 0; i--) {
        float n = floor(dist / 14.0) + float(i) + 1.0, z = n * 14.0 - dist;
        if (z < 2.5) continue;
        float k = 0.9 / z, base = -CAM * k;
        if (up < base - 1.2 * k || up > base + 13.1 * k) continue;          // nothing of this row here
        float b = bend(z), clearz = exp(-z / mix(170.0, 22.0, fog));
        float lit = exp(-z / reach) * 2.6;
        for (int sd = 0; sd < 2; sd++) {
            float side = sd == 0 ? -1.0 : 1.0, q = n * 2.0 + float(sd);
            float cx = (side * (9.5 + 13.0 * hash(q + 3.0)) + b - lane) * k, th = (5.5 + 7.5 * hash(q)) * k;
            float u = (x - cx) / th, v = (up - base) / th;
            if (hash(q + 9.0) > 0.16 && v > -0.02 && v < 1.0 && abs(u) < 0.34) {
                float tier = fract(v * 5.5), wd = (1.0 - v) * 0.21 * (1.18 - 0.55 * tier) + 0.004;
                float e = px / th, m = smoothstep(wd + e, wd - e, abs(u)) * step(0.09, v) + smoothstep(0.018 + e, 0.018 - e, abs(u)) * step(v, 0.09);
                vec3 leaf = mix(vec3(0.030, 0.055, 0.045), vec3(0.42, 0.48, 0.58), ground * smoothstep(0.55, 0.05, tier));
                float shade = 0.65 + 0.35 * (side * -u) / max(wd, 0.01);
                vec3 tc = leaf * (vec3(0.16, 0.20, 0.36) * 0.55 + flash * 1.3 + lit * vec3(1.0, 0.94, 0.82) * shade * exp(-abs(cx) * 1.3));
                if (xmas > 0.5 && hash(q + 5.0) > 0.45) {
                    vec2 lg = vec2(u * 26.0 + floor(v * 17.0) * 0.5, v * 17.0), li = floor(lg);
                    float on = step(0.55, hash2(li + q)) * smoothstep(0.42, 0.10, length(fract(lg) - 0.5)) * (0.65 + 0.35 * sin(time * 2.0 + hash2(li) * 40.0));
                    float ck = hash2(li + 2.0);
                    tc += on * 1.4 * (ck < 0.3 ? vec3(1.0, 0.22, 0.18) : ck < 0.55 ? vec3(0.25, 0.95, 0.42) : ck < 0.8 ? vec3(1.0, 0.76, 0.28) : vec3(0.35, 0.60, 1.0));
                }
                col = mix(col, mix(sky * mix(0.45, 1.0, fog), tc, clearz), clamp(m, 0.0, 1.0));
            }
            // reflector post, every third
            if (mod(n, 3.0) < 0.5) {
                float pxx = (side * 5.1 + b - lane) * k, ph = 1.05 * k, hw = max(0.055 * k, px * 0.6);
                float inp = smoothstep(hw + px, hw - px * 0.3, abs(x - pxx)) * step(base, up) * step(up, base + ph);
                col = mix(col, vec3(0.75) * (0.03 + lit * 0.5), inp * clearz);
                float r = length(vec2(x - pxx, up - base - ph * 0.86)) / k;
                col += (side < 0.0 ? vec3(1.0, 0.95, 0.85) : vec3(1.0, 0.62, 0.12)) * exp(-z / (reach * mix(1.9, 0.7, fog))) * (smoothstep(0.10 + px / k, 0.02, r) * 1.6 + 0.22 * exp(-r * 5.0));
            }
        }
    }

    // the car in front, and the one coming towards you
    if (ahead > 3.0) {
        float k = 0.9 / ahead, cx = (1.85 + bend(ahead) - lane) * k, base = -CAM * k;
        vec2 p = vec2(x - cx, up - base) / k;
        float body = smoothstep(0.03 + px / k, 0.0, max(abs(p.x) - 0.90 + 0.16 * smoothstep(0.8, 1.4, p.y), abs(p.y - 0.80) - 0.62));
        col = mix(col, vec3(0.018, 0.020, 0.028) + exp(-ahead / reach) * 0.09, body * exp(-ahead / 300.0));
        for (int e = 0; e < 2; e++) {
            vec2 l = p - vec2(e == 0 ? -0.72 : 0.72, 0.88);
            col += vec3(1.0, 0.07, 0.05) * (smoothstep(0.06 + px / k, 0.0, max(abs(l.x) - 0.13, abs(l.y) - 0.05)) * 1.1 + 0.30 * exp(-length(l) * 3.2) + 0.05 * exp(-length(l * vec2(1.0, 0.35)) * 1.1)) * exp(-ahead / mix(260.0, 60.0, fog)) * (1.0 + fog * 0.6);
        }
    }
    if (oncoming > 2.0) {
        float k = 0.9 / oncoming, cx = (-1.85 + bend(oncoming) - lane) * k, base = -CAM * k, far = smoothstep(mix(700.0, 210.0, fog), mix(120.0, 40.0, fog), oncoming);
        for (int e = 0; e < 2; e++) {
            vec2 l = vec2(x - cx - (e == 0 ? -0.65 : 0.65) * k, up - base - 0.70 * k);
            float r = length(l);
            col += vec3(1.0, 0.95, 0.86) * far * (smoothstep(0.12 * k + px, 0.0, r) * 1.6 + 0.0022 / (r + 0.0035) * 0.22 + (0.25 + 0.35 * fog) * exp(-r / ((0.55 + fog) * k + 0.012 + 0.03 * fog)));
            col += vec3(0.75, 0.85, 1.0) * far * 0.10 * exp(-abs(l.y) * 260.0) * exp(-abs(l.x) * 9.0);
        }
    }

    // falling snow or rain, streaming towards you
    if (snow > 0.01) {
        vec2 c = vec2(x + wind * 0.10, up);
        for (int i = 0; i < 5; i++) {
            float f = float(i), t = fract(time * 0.22 + f * 0.2), sc = mix(26.0, 2.4, t);
            vec2 g = c * sc + vec2(f * 13.7 + floor(time * 0.22 + f * 0.2) * 5.3, f * 7.1), id = floor(g);
            vec2 o = vec2(hash2(id), hash2(id + 3.1)) * 0.8 + 0.1;
            float r = length((fract(g) - o));
            col += snow * step(0.72 - 0.42 * snow, hash2(id + 8.0)) * smoothstep(0.075, 0.012, r) * smoothstep(0.0, 0.25, t) * smoothstep(1.0, 0.75, t) * vec3(0.72, 0.80, 0.95) * 0.75;
        }
    }
    if (rain > 0.01) {
        for (int i = 0; i < 3; i++) {
            float f = float(i);
            vec2 g = vec2(x * (46.0 + f * 26.0) + up * (3.0 + wind * 16.0) * (f + 1.0), up * (3.2 + f) + time * (5.5 - f)), id = vec2(floor(g.x), 0.0);
            g.y += hash2(id + f) * 9.0; id.y = floor(g.y);
            float on = step(0.72, hash2(id + f * 5.0));
            col += rain * on * smoothstep(0.10, 0.0, abs(fract(g.x) - 0.5)) * smoothstep(0.0, 0.3, fract(g.y)) * smoothstep(0.75, 0.4, fract(g.y)) * vec3(0.55, 0.66, 0.85) * 0.16;
        }
    }

    col *= 1.0 - 0.38 * pow(length(vec2((uv.x - 0.5) * 1.5, uv.y - 0.55)), 2.2);
    col = col / (1.0 + max(col - 0.75, 0.0) * 0.6);
    col = pow(max(col, 0.0), vec3(0.86));
    col += (hash2(gl_FragCoord.xy + fract(time)) - 0.5) / 255.0 * 1.6;                 // no bands in the dark sky
    fragColor = vec4(col, 1.0) * qt_Opacity;
}
