// ============================================================
// DECOHERENCE — Wigner Quasi-probability Function Field
// Primary visual material: interference patterns from
// superposition of Gaussian wavepackets in phase space
// ============================================================
#version 410

in vec2 vUV;
out vec4 fragColor;

uniform float H;            // Entropy parameter (0.0–1.0)
uniform float time;
uniform float coupling;      // 0.0 or 1.0/2.0/3.0 during events
uniform float collapse;      // 0.0–1.0
uniform float scanline;      // Scanline artifact intensity
uniform float feedback;      // FBO feedback intensity
uniform vec2 resolution;

// Collapse phase uniforms
uniform float gaussianRadius;
uniform float gaussianShiftX;
uniform float gaussianShiftY;

#define PI 3.14159265359
#define MAX_PACKETS 13

// Hash function for pseudo-random values
float hash(float n) {
    return fract(sin(n) * 43758.5453123);
}

float hash2(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Wigner function for a single Gaussian wavepacket at (x0, p0) with width sigma
// W(x, p) = (1/pi) * exp(-((x-x0)^2 + (p-p0)^2) / sigma^2)
float wignerGaussian(vec2 xp, vec2 center, float sigma) {
    vec2 d = xp - center;
    return (1.0 / PI) * exp(-(d.x * d.x + d.y * d.y) / (sigma * sigma));
}

// Cross-term (interference) between two wavepackets
// This produces the characteristic oscillating fringes — the signature of coherence
float wignerCrossTerm(vec2 xp, vec2 c1, vec2 c2, float sigma) {
    vec2 mid = (c1 + c2) * 0.5;
    vec2 diff = c1 - c2;
    vec2 d = xp - mid;
    float envelope = exp(-(d.x * d.x + d.y * d.y) / (sigma * sigma));
    // Oscillating interference fringes perpendicular to the line connecting packets
    float phase = 2.0 * (diff.x * d.y - diff.y * d.x) / (sigma * sigma);
    return (2.0 / PI) * envelope * cos(phase);
}

void main() {
    // Map UV to phase space coordinates
    // x: position, p: momentum
    vec2 xp = (vUV - 0.5) * 4.0; // Phase space range: -2 to +2

    // Number of wavepackets determined by entropy H
    int numPackets = int(floor(H * 12.0)) + 1;
    numPackets = clamp(numPackets, 1, MAX_PACKETS);

    // Generate wavepacket positions with slow organic drift
    vec2 packets[MAX_PACKETS];
    float driftFreqs[MAX_PACKETS] = float[](
        0.007, 0.011, 0.019, 0.013, 0.023, 0.017, 0.029,
        0.031, 0.009, 0.037, 0.041, 0.014, 0.027
    );

    for (int i = 0; i < MAX_PACKETS; i++) {
        float fi = float(i);
        float angle = fi * 2.399 + time * driftFreqs[i]; // Golden angle distribution
        float radius = 0.6 + 0.4 * sin(fi * 1.618 + time * driftFreqs[i] * 0.7);

        packets[i] = vec2(
            radius * cos(angle + time * driftFreqs[i] * 0.5),
            radius * sin(angle * 1.3 + time * driftFreqs[i] * 0.3)
        );

        // During coupling: inject phase noise (rapid fragmentation)
        if (coupling > 0.0) {
            float noiseScale = coupling * 1.5;
            packets[i].x += noiseScale * sin(time * 47.3 + fi * 13.7);
            packets[i].y += noiseScale * cos(time * 31.1 + fi * 17.3);
        }
    }

    // Gaussian width parameter (narrows as H decreases)
    float sigma = 0.3 + H * 0.3;

    // Compute total Wigner function
    float W = 0.0;

    // Self-terms (always positive Gaussians)
    for (int i = 0; i < MAX_PACKETS; i++) {
        if (i >= numPackets) break;
        W += wignerGaussian(xp, packets[i], sigma);
    }

    // Cross-terms (can be negative — quantum interference!)
    // These create the characteristic fringes that disappear during decoherence
    for (int i = 0; i < MAX_PACKETS; i++) {
        if (i >= numPackets) break;
        for (int j = i + 1; j < MAX_PACKETS; j++) {
            if (j >= numPackets) break;
            // Cross-term amplitude decreases with decoherence
            float crossAmp = H * H; // Quadratic: fringes disappear quickly
            W += crossAmp * wignerCrossTerm(xp, packets[i], packets[j], sigma);
        }
    }

    // Normalize
    float absMax = max(abs(W), 0.001);
    float Wnorm = W / (absMax * 2.0 + 1.0);

    // Color mapping
    vec3 color;

    // Near-black background
    vec3 bg = vec3(0.02, 0.02, 0.04);

    // Negative W values: cold blue range (coherent interference)
    vec3 coldLow = vec3(0.08, 0.24, 0.71);
    vec3 coldHigh = vec3(0.0, 0.52, 0.93);

    // Positive W values: warm amber range (decoherent regions)
    vec3 warmLow = vec3(0.41, 0.14, 0.04);
    vec3 warmHigh = vec3(0.71, 0.33, 0.08);

    if (Wnorm < -0.01) {
        // Cold (negative W — quantum coherence signature)
        float t = clamp(-Wnorm * 3.0, 0.0, 1.0);
        color = mix(bg, mix(coldLow, coldHigh, t), t);
    } else if (Wnorm > 0.01) {
        // Warm (positive W — classical-like regions)
        float t = clamp(Wnorm * 2.5, 0.0, 1.0);
        color = mix(bg, mix(warmLow, warmHigh, t), t);
    } else {
        color = bg;
    }

    // Scanline artifact: modulate every ~7th scanline
    float scanlineY = gl_FragCoord.y;
    float scanlinePeriod = 7.0;
    // During coupling: irregular period
    if (coupling > 0.0) {
        scanlinePeriod = 7.0 + 4.0 * sin(scanlineY * 0.01 + time * 3.7);
    }
    float scanlinePattern = sin(scanlineY / scanlinePeriod * PI + time * 180.0);
    float scanlineEffect = scanline * 0.6 * step(0.7, abs(scanlinePattern))
                          * hash2(vec2(scanlineY, time));
    color *= (1.0 - scanlineEffect);

    // Collapse phase: transition to single warm gaussian blob
    if (collapse > 0.0) {
        vec2 center = vec2(0.5 + gaussianShiftX, 0.5 + gaussianShiftY);
        vec2 d = vUV - center;

        // Non-circular distortion (slow ellipsoidal stretching)
        float angle = time / 180.0;
        float stretch = 1.0 + 0.08 * sin(angle);
        float ca = cos(angle * 0.3);
        float sa = sin(angle * 0.3);
        vec2 rotD = vec2(ca * d.x + sa * d.y, -sa * d.x + ca * d.y);
        rotD.x *= stretch;
        float dist = length(rotD);

        float radius = max(gaussianRadius * 0.5, 0.001);
        float gaussian = exp(-(dist * dist) / (radius * radius));

        // Collapse colors: amber to pale warm white
        vec3 collapseAmber = vec3(0.78, 0.44, 0.12);
        vec3 collapseWhite = vec3(0.91, 0.83, 0.71);
        vec3 collapseColor = mix(collapseAmber, collapseWhite, gaussian * 0.6) * gaussian;

        // Transition: wigner field shrinks, gaussian grows
        color = mix(color, collapseColor, collapse);

        // At high collapse, background goes fully dark
        if (collapse > 0.3) {
            float darkFactor = clamp((collapse - 0.3) / 0.4, 0.0, 1.0);
            vec3 darkBg = vec3(0.01, 0.01, 0.02);
            color = mix(color, darkBg + collapseColor, darkFactor);
        }
    }

    fragColor = vec4(color, 1.0);
}
