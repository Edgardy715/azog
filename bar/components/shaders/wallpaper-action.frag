#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 extent;
    vec2 contact;
    vec4 accent;
    float progress;
    float strength;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 ray = qt_TexCoord0 * extent - contact;
    float dist = length(ray);
    float reach = length(max(contact, extent - contact));
    float width = clamp(min(extent.x, extent.y) * 0.06, 16.0, 40.0);
    // Gather briefly under the pointer before the front gains speed.
    float travel = progress * progress * (3.0 - 2.0 * progress);
    float radius = (reach + 2.3 * width) * travel;
    float u = (dist - radius) / width;
    float life = 1.0 - smoothstep(0.55, 1.0, progress);
    float crest = exp(-3.6 * u * u) * life;
    float behind = u + 0.84;
    float wake = exp(-3.0 * behind * behind) * life * smoothstep(0.02, 0.19, progress);
    float pressure = crest - 0.48 * wake;
    vec2 offset = ray / max(dist, 1.0) * (0.18 * width * pressure * strength);
    vec4 surface = texture(source, clamp(qt_TexCoord0 + offset / extent, vec2(0.0), vec2(1.0)));
    // The narrow highlight and softer returning shade read as one moving ridge.
    vec3 light = mix(accent.rgb, vec3(1.0), 0.36 + 0.23 * crest);
    // Kept light so labels under the ridge stay legible.
    float glow = strength * (0.17 * crest + 0.04 * crest * crest * crest);
    surface.rgb *= 1.0 - 0.14 * strength * wake;
    fragColor = (surface * (1.0 - glow) + vec4(light, 1.0) * glow) * qt_Opacity;
}
