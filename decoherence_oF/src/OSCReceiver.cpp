// ============================================================
// DECOHERENCE — OSC Receiver Implementation
// ============================================================

#include "OSCReceiver.h"

void OSCReceiver::setup(int port) {
    receiver.setup(port);
    ofLogNotice("OSCReceiver") << "Listening on port " << port;
}

void OSCReceiver::update() {
    // Process all incoming OSC messages
    while (receiver.hasWaitingMessages()) {
        ofxOscMessage msg;
        receiver.getNextMessage(msg);
        std::string addr = msg.getAddress();

        if (addr == "/h") {
            targetH = msg.getArgAsFloat(0);
        }
        else if (addr == "/phase") {
            phase = msg.getArgAsString(0);
        }
        else if (addr == "/coupling") {
            coupling = msg.getArgAsInt(0);
            isCouplingEvent = (coupling > 0);
        }
        else if (addr == "/partial_count") {
            partialCount = msg.getArgAsInt(0);
        }
        else if (addr == "/collapse") {
            targetCollapseAmount = msg.getArgAsFloat(0);
        }
        else if (addr == "/scanline") {
            targetScanlineIntensity = msg.getArgAsFloat(0);
        }
        else if (addr == "/feedback") {
            targetFeedbackIntensity = msg.getArgAsFloat(0);
        }
        else if (addr == "/cjk_density") {
            targetCjkDensity = msg.getArgAsFloat(0);
        }
        else if (addr == "/cjk_fragment") {
            targetCjkFragment = msg.getArgAsFloat(0);
        }
        else if (addr == "/gaussian_radius") {
            targetGaussianRadius = msg.getArgAsFloat(0);
        }
        else if (addr == "/gaussian_shift_x") {
            targetGaussianShiftX = msg.getArgAsFloat(0);
        }
        else if (addr == "/gaussian_shift_y") {
            targetGaussianShiftY = msg.getArgAsFloat(0);
        }
        else if (addr == "/cjk_legible_flash") {
            cjkLegibleFlash = msg.getArgAsInt(0);
        }
        else if (addr == "/hard_cut") {
            hardCut = msg.getArgAsInt(0);
        }
    }

    // Smooth interpolation toward targets
    if (isCouplingEvent) {
        // During coupling: abrupt changes (fast smoothing)
        H = ofLerp(H, targetH, 0.4f);
        scanlineIntensity = ofLerp(scanlineIntensity, targetScanlineIntensity, 0.5f);
        feedbackIntensity = ofLerp(feedbackIntensity, targetFeedbackIntensity, 0.4f);
        cjkDensity = ofLerp(cjkDensity, targetCjkDensity, 0.3f);
        cjkFragment = ofLerp(cjkFragment, targetCjkFragment, 0.35f);
        collapseAmount = ofLerp(collapseAmount, targetCollapseAmount, 0.3f);
        gaussianRadius = ofLerp(gaussianRadius, targetGaussianRadius, 0.15f);
        gaussianShiftX = ofLerp(gaussianShiftX, targetGaussianShiftX, smoothGaussianShift);
        gaussianShiftY = ofLerp(gaussianShiftY, targetGaussianShiftY, smoothGaussianShift);
    } else {
        // Normal smooth interpolation
        H = ofLerp(H, targetH, smoothH);
        scanlineIntensity = ofLerp(scanlineIntensity, targetScanlineIntensity, smoothScanline);
        feedbackIntensity = ofLerp(feedbackIntensity, targetFeedbackIntensity, smoothFeedback);
        cjkDensity = ofLerp(cjkDensity, targetCjkDensity, smoothCjkDensity);
        cjkFragment = ofLerp(cjkFragment, targetCjkFragment, smoothCjkFragment);
        collapseAmount = ofLerp(collapseAmount, targetCollapseAmount, smoothCollapse);
        gaussianRadius = ofLerp(gaussianRadius, targetGaussianRadius, smoothGaussian);
        gaussianShiftX = ofLerp(gaussianShiftX, targetGaussianShiftX, smoothGaussianShift);
        gaussianShiftY = ofLerp(gaussianShiftY, targetGaussianShiftY, smoothGaussianShift);
    }
}
