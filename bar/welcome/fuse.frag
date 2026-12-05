#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 color;
    vec2 size;
    float gap;   // centre distance between the two beads, in units of R
    float squash; // small wobble of the drop, -1..1
    float grow;   // drop size, 0..1
    float k;      // neck smoothing, in units of R
    float morph;  // 0 = two beads, 1 = exact Azog mark
};
layout(binding = 1) uniform sampler2D markSdf; // signed distance of the v2 mark, +-16 path units

// Two beads of mercury. Flat colour, polynomial smooth-min for the neck.
float smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * size;      // px, y down
    float R = size.x * 0.2;                    // sphere radius
    vec2 dir = normalize(vec2(1.0, -1.0));      // 45 deg, up and right
    vec2 c1 = -dir * R * 0.325;                  // keeps the pair centred
    vec2 c2 = c1 + dir * R * gap;
    float r2 = R * 0.42 * grow;
    vec2 q = p - c2;
    float along = dot(q, dir);
    vec2 perp = q - dir * along;
    q = dir * along * (1.0 - 0.10 * squash) + perp * (1.0 + 0.10 * squash);
    float d1 = length(p - c1) - R;
    float d2 = grow > 0.001 ? length(q) - r2 : 1e5;
    float kk = k * R;
    float d = kk > 0.001 ? smin(d1, d2, kk) : min(d1, d2);
    // exact mark: path units (sphere R = 80) centred on the sphere
    vec2 mu = (p - c1) / R * 80.0;
    float dm = (texture(markSdf, (mu + 128.0) / 256.0).r * 2.0 - 1.0) * 16.0 * R / 80.0;
    d = mix(d, dm, morph);
    // smin flattens the field in the neck, so measure the edge in screen pixels
    float aa = max(fwidth(d), 0.0001) * 0.75;
    float a = 1.0 - smoothstep(-aa, aa, d);
    fragColor = vec4(color.rgb, 1.0) * color.a * a * qt_Opacity;
}
