#version 440
// Rebuild after edits: cd bar/components/shaders && /usr/lib/qt6/bin/qsb --qt6 -o silhouette-timeline.frag.qsb silhouette-timeline.frag
// Silhouette: a single line draws the song's shape. The envelope comes
// from an N×1 texture (red channel, 0..1); when the song changes the new one enters
// from left to right over the previous one. The played part flows and beats
// next to the head; the remainder stays still and dim. The magnifier shifts x
// (inverted via a fixed point) and increases the amplitude under the pointer.
// Distance to the curve is measured by sampling the curve next to each column.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec4 track;    // x0, x1, head, scale s
    vec4 wave;     // wavelength, phase (px), max amplitude, song blend 0..1
    vec4 amps;     // played amplitude, rest amplitude, beat next to the head, -
    vec4 lensInfo; // centre x, amount 0..1, -, -
    vec4 widths;   // played thickness, rest thickness, -, -
    vec4 colorA;   // played start
    vec4 colorB;   // head
    vec4 colorRest;
};
layout(binding = 1) uniform sampler2D envNew;
layout(binding = 2) uniform sampler2D envOld;

const float TAU = 6.28318530718;

float rise(float a, float b, float x) { return smoothstep(a, b, x); }
float fall(float a, float b, float x) { return 1.0 - smoothstep(a, b, x); }

float shift(float x) {
    float d = (x - lensInfo.x) / (46.0 * track.w);
    return lensInfo.y * 16.0 * track.w * d * exp(-0.9 * d * d);
}

float envelope(float x) {
    float u = clamp((x - track.x) / max(track.y - track.x, 1.0), 0.0, 1.0);
    float a = texture(envOld, vec2(u, 0.5)).r;
    float b = texture(envNew, vec2(u, 0.5)).r;
    float w = clamp((wave.w * 1.7 - u * 0.7) / 0.6, 0.0, 1.0);
    return mix(a, b, w * w * (3.0 - 2.0 * w));
}

// played = 1 for the played stretch, 0 for the rest.
float curve(float x, float played) {
    float s = track.w, x0 = track.x, x1 = track.y, hx = track.z;
    float a = envelope(x) * wave.z;
    float dh = (x - hx) / (18.0 * s);
    float live = amps.z * exp(-dh * dh);
    a *= mix(amps.y, amps.x * (1.0 + live), played);
    float dl = (x - lensInfo.x) / (40.0 * s);
    a *= 1.0 + 0.45 * lensInfo.y * exp(-dl * dl);
    float taper = rise(x0, x0 + 8.0 * s, x) * fall(x1 - 8.0 * s, x1, x);
    taper *= played > 0.5 ? fall(hx - 6.0 * s, hx, x) : rise(hx, hx + 6.0 * s, x);
    return a * taper * sin(TAU * (x - x0 - wave.y * played) / wave.x);
}

float stroke(vec2 p, float xs, float jac, float played, float width) {
    // Real distance to the curve: samples at ±2 px around the column.
    // (The slope approximation left notches on steep crests.)
    float d = 1e3;
    for (int i = -14; i <= 14; i++) {
        float dx = float(i) * 0.15 * track.w;
        float f = curve(xs + dx, played);
        d = min(d, length(vec2(dx * jac, p.y - f)));
    }
    // One device pixel of smoothing, whatever the scale.
    float aa = max(fwidth(p.y), 1e-3);
    return clamp((width * 0.5 - d) / aa + 0.5, 0.0, 1.0);
}

void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    p.y -= itemSize.y * 0.5;
    float xs = p.x;
    for (int i = 0; i < 4; i++) xs = p.x - shift(xs);
    float jac = 1.0 + (shift(xs + 0.5) - shift(xs - 0.5));
    if (xs < track.x - 2.0 || xs > track.y + 2.0) { fragColor = vec4(0.0); return; }

    float aRest = xs >= track.z - 1.0 ? stroke(p, xs, jac, 0.0, widths.y) : 0.0;
    float aPlay = xs <= track.z + 1.0 ? stroke(p, xs, jac, 1.0, widths.x) : 0.0;
    vec4 rest = vec4(colorRest.rgb * colorRest.a, colorRest.a) * aRest;
    float t = clamp((xs - track.x) / max(track.z - track.x, 1.0), 0.0, 1.0);
    vec4 play = vec4(mix(colorA.rgb, colorB.rgb, t), 1.0) * aPlay;
    fragColor = (play + rest * (1.0 - play.a)) * qt_Opacity;
}
