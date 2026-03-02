// ============================================================
// DECOHERENCE — Feedback Shader
// Previous composite frame with spatial distortion,
// hue rotation, and chromatic aberration at high intensity
// ============================================================
#version 410

in vec2 vUV;
out vec4 fragColor;

uniform sampler2D previousFrame;
uniform float feedbackIntensity;  // 0.0–1.0 from OSC
uniform float time;
uniform vec2 resolution;

// Hue rotation matrix
vec3 rotateHue(vec3 color, float angle) {
    float cosA = cos(angle);
    float sinA = sin(angle);
    vec3 k = vec3(0.57735); // 1/sqrt(3)
    return color * cosA + cross(k, color) * sinA + k * dot(k, color) * (1.0 - cosA);
}

void main() {
    // UV perturbation for spatial distortion
    vec2 perturbation = vec2(
        sin(vUV.y * 3.7 + time * 0.3),
        cos(vUV.x * 4.1 + time * 0.2)
    ) * feedbackIntensity * 0.006;

    vec2 distortedUV = vUV + perturbation;

    // Scale factor: decay previous frame
    float scale = mix(0.0, 0.94, feedbackIntensity);

    // Base sampling
    vec3 color;

    if (feedbackIntensity > 0.7) {
        // Chromatic aberration at high feedback
        float aberrationAmount = (feedbackIntensity - 0.7) * 0.008;
        float r = texture(previousFrame, distortedUV + vec2(aberrationAmount, 0.0)).r;
        float g = texture(previousFrame, distortedUV).g;
        float b = texture(previousFrame, distortedUV - vec2(aberrationAmount, 0.0)).b;
        color = vec3(r, g, b);
    } else {
        color = texture(previousFrame, distortedUV).rgb;
    }

    // Slight hue shift on feedback
    float hueShift = feedbackIntensity * 0.03;
    color = rotateHue(color, hueShift);

    // Apply decay scale
    color *= scale;

    // Slight blur (box filter approximation)
    vec2 texel = 1.0 / resolution;
    vec3 blur = vec3(0.0);
    blur += texture(previousFrame, distortedUV + vec2(-texel.x, 0.0)).rgb;
    blur += texture(previousFrame, distortedUV + vec2(texel.x, 0.0)).rgb;
    blur += texture(previousFrame, distortedUV + vec2(0.0, -texel.y)).rgb;
    blur += texture(previousFrame, distortedUV + vec2(0.0, texel.y)).rgb;
    blur *= 0.25;

    // Mix original with blur (slight softening)
    color = mix(color, blur * scale, feedbackIntensity * 0.15);

    fragColor = vec4(color, 1.0);
}
