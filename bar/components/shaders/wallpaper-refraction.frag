#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 extent;
    vec2 crop;
    vec2 origin;
    float progress;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 ray = (qt_TexCoord0 - origin) * extent;
    float dist = length(ray);
    float reach = length(max(origin, 1.0 - origin) * extent);
    float band = clamp(min(extent.x, extent.y) * 0.056, 8.0, 72.0);
    // Keep the crest just inside the expanding reveal, then let its wake dissipate.
    float u = (dist - (progress * (reach + 2.0 * band) - 1.45 * band)) / band;
    if (abs(u) >= 1.6) { fragColor = vec4(0.0); return; }
    float envelope = 1.0 - smoothstep(0.0, 1.6, abs(u));
    float life = smoothstep(0.0, 0.08, progress) * (1.0 - smoothstep(0.68, 1.0, progress));
    float bend = sin(3.7 * u + 0.65) * envelope;
    vec2 delta = ray / max(dist, 1.0) * (0.19 * band * bend * life);
    vec2 uv = (qt_TexCoord0 - 0.5 + delta / extent) * crop + 0.5;
    vec4 photo = texture(source, clamp(uv, vec2(0.0), vec2(1.0)));
    photo.rgb += (0.045 * bend * life) * photo.a;
    fragColor = photo * (envelope * life * qt_Opacity);
}
