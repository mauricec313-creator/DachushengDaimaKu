// ============================================================
// DECOHERENCE — Composite Shader
// Combines Wigner field, CJK field, and feedback layer
// Applies scanline artifacts, vignette, gamma correction
// ============================================================
#version 410

in vec2 vUV;
out vec4 fragColor;

uniform sampler2D wignerTex;
uniform sampler2D cjkTex;
uniform sampler2D feedbackTex;
uniform float H;
uniform float collapseAmount;
uniform float scanlineIntensity;
uniform float coupling;
uniform float feedbackIntensity;
uniform float time;
uniform vec2 resolution;

// Pseudo-random
float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void main() {
    vec3 wigner = texture(wignerTex, vUV).rgb;
    vec4 cjk = texture(cjkTex, vUV);
    vec3 fb = texture(feedbackTex, vUV).rgb;

    // 1. Start with feedback layer (additive blend, scaled)
    vec3 color = fb * feedbackIntensity * 0.6;

    // 2. Add Wigner field
    if (coupling > 0.0) {
        // During coupling: additive blend (brighter)
        color += wigner;
    } else {
        // Normal: screen blend
        color = 1.0 - (1.0 - color) * (1.0 - wigner);
    }

    // 3. Overlay CJK field (normal blend with alpha)
    color = mix(color, cjk.rgb, cjk.a);

    // 4. Scanline artifact
    float pixelY = gl_FragCoord.y;
    float scanlineMod = mod(floor(pixelY), 7.0);
    // During coupling: irregular scanline spacing
    float scanlineSpacing = 7.0;
    if (coupling > 0.0) {
        scanlineSpacing = 7.0 + 3.0 * sin(pixelY * 0.007 + time * 5.3);
        scanlineMod = mod(floor(pixelY), max(scanlineSpacing, 2.0));
    }
    if (scanlineMod < 1.0) {
        float scanlineNoise = hash(vec2(pixelY, floor(time * 30.0)));
        color *= (1.0 - scanlineIntensity * 0.6 * scanlineNoise);
    }

    // 5. Vignette: smooth radial darkening
    float vignetteIntensity = 0.15;
    if (coupling > 0.0) {
        vignetteIntensity = 0.0; // Full field illumination during coupling
    }
    vec2 vignetteUV = vUV * (1.0 - vUV);
    float vignette = vignetteUV.x * vignetteUV.y * 15.0;
    vignette = clamp(pow(vignette, vignetteIntensity * 2.0 + 0.25), 0.0, 1.0);
    color *= vignette;

    // 6. Gamma correction
    color = pow(color, vec3(0.88));

    // 7. Global brightness tied to H
    float brightness = mix(0.7, 1.0, H);
    color *= brightness;

    // Clamp output
    color = clamp(color, 0.0, 1.0);

    fragColor = vec4(color, 1.0);
}
