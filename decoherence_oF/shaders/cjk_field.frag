// ============================================================
// DECOHERENCE — CJK Character SDF Field Fragment Shader
// Characters rendered via font texture from CPU,
// this shader handles compositing and effects
// ============================================================
#version 410

in vec2 vUV;
out vec4 fragColor;

uniform sampler2D cjkTexture;    // CJK character field rendered by CPU
uniform float cjkDensity;        // Overall density multiplier
uniform float cjkFragment;       // Fragmentation amount
uniform float collapseAmount;    // Collapse phase fading
uniform float coupling;          // Coupling event flag
uniform float time;

void main() {
    vec4 texColor = texture(cjkTexture, vUV);

    // Base color: white with slight blue tint
    vec3 baseColor = vec3(0.92, 0.96, 1.0);

    // Shift toward pure white as fragmentation increases
    vec3 tintedColor = mix(baseColor, vec3(1.0), cjkFragment);

    // Apply density and individual opacity
    vec3 color = tintedColor * texColor.rgb;
    float alpha = texColor.a * cjkDensity;

    // Collapse phase: fade to 0 over 4 seconds
    if (collapseAmount > 0.3) {
        float fadeFactor = clamp((collapseAmount - 0.3) / 0.3, 0.0, 1.0);
        alpha *= (1.0 - fadeFactor);
    }

    // During coupling: brief micro-distortion of character positions
    if (coupling > 0.0) {
        float distort = coupling * 0.003;
        vec2 offset = vec2(
            sin(vUV.y * 120.0 + time * 17.3) * distort,
            cos(vUV.x * 90.0 + time * 13.1) * distort
        );
        vec4 distortedTex = texture(cjkTexture, vUV + offset);
        color = mix(color, tintedColor * distortedTex.rgb, 0.5);
        alpha = max(alpha, distortedTex.a * cjkDensity * 0.5);
    }

    fragColor = vec4(color, alpha);
}
