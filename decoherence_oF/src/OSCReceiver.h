// ============================================================
// DECOHERENCE — OSC Receiver
// Listens on port 57121 for SC messages
// Smoothly interpolates state variables per-frame
// ============================================================

#pragma once
#include "ofMain.h"
#include "ofxOsc.h"

class OSCReceiver {
public:
    void setup(int port = 57121);
    void update();

    // Current interpolated state values
    float H = 1.0f;
    std::string phase = "prelude";
    int coupling = 0;
    int partialCount = 0;
    float collapseAmount = 0.0f;
    float scanlineIntensity = 0.0f;
    float feedbackIntensity = 0.0f;
    float cjkDensity = 0.0f;
    float cjkFragment = 0.0f;
    float gaussianRadius = 0.0f;
    float gaussianShiftX = 0.0f;
    float gaussianShiftY = 0.0f;
    int cjkLegibleFlash = 0;
    int hardCut = 0;

private:
    ofxOscReceiver receiver;

    // Target values (set immediately from OSC)
    float targetH = 1.0f;
    float targetCollapseAmount = 0.0f;
    float targetScanlineIntensity = 0.0f;
    float targetFeedbackIntensity = 0.0f;
    float targetCjkDensity = 0.0f;
    float targetCjkFragment = 0.0f;
    float targetGaussianRadius = 0.0f;
    float targetGaussianShiftX = 0.0f;
    float targetGaussianShiftY = 0.0f;

    // Per-variable smoothing coefficients
    float smoothH = 0.04f;
    float smoothCollapse = 0.03f;
    float smoothScanline = 0.12f;      // Faster for visual impact
    float smoothFeedback = 0.06f;
    float smoothCjkDensity = 0.04f;
    float smoothCjkFragment = 0.03f;
    float smoothGaussian = 0.02f;
    float smoothGaussianShift = 0.02f;

    // During coupling events, bypass smoothing
    bool isCouplingEvent = false;
};
