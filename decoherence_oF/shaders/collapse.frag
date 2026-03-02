// ============================================================
// DECOHERENCE — Collapse Phase Shader
// Single warm gaussian blob on near-black field
// Active when collapseAmount > 0
// ============================================================
#version 410

in vec2 vUV;
out vec4 fragColor;

uniform float collapseAmount;     // 0.0–1.0
uniform float gaussianRadius;     // 0.0–1.0
uniform float gaussianShiftX;     // Center offset X
uniform float gaussianShiftY;     // Center offset Y
uniform float time;
uniform vec2 resolution;

void main() {
    if (collapseAmount <= 0.0) {
        fragColor = vec4(0.0);
        return;
    }

    // Center with shift
    vec2 center = vec2(0.5 + gaussianShiftX, 0.5 + gaussianShiftY);

    // Aspect ratio correction
    vec2 uv = vUV;
    uv.x *= resolution.x / resolution.y;
    vec2 c = center;
    c.x *= resolution.x / resolution.y;

    vec2 d = uv - c;

    // Non-circular distortion: slow ellipsoidal stretching
    // Time-varying axis to avoid looking like a perfect shape
    float stretchAngle = time / 180.0; // Very slow rotation
    float stretchAmount = 1.0 + 0.08 * sin(stretchAngle);

    float ca = cos(stretchAngle * 0.3);
    float sa = sin(stretchAngle * 0.3);
    vec2 rotated = vec2(
        ca * d.x + sa * d.y,
        -sa * d.x + ca * d.y
    );
    rotated.x *= stretchAmount;

    float dist = length(rotated);

    // Gaussian with mapped radius
    float radius = max(gaussianRadius * 0.45, 0.001);
    float gaussian = exp(-(dist * dist) / (radius * radius));

    // Color mapping: amber center to pale warm white
    vec3 amber = vec3(0.78, 0.44, 0.12);
    vec3 paleWarm = vec3(0.91, 0.83, 0.71);

    // Distance-based color: warmer at center, more amber at edges
    vec3 blobColor = mix(amber, paleWarm, gaussian * 0.7);
    blobColor *= gaussian;

    // Near-black background
    vec3 bg = vec3(0.01, 0.01, 0.02);

    // Mix with collapse amount
    vec3 color = mix(bg, bg + blobColor, collapseAmount);

    fragColor = vec4(color, collapseAmount * gaussian);
}
