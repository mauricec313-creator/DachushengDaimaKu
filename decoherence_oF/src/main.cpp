// ============================================================
// DECOHERENCE (退相干) — openFrameworks Visual Engine
// Main entry point
// ============================================================

#include "ofMain.h"
#include "ofApp.h"

int main() {
    ofGLWindowSettings settings;
    settings.setSize(1920, 1080);
    settings.setGLVersion(4, 1);
    settings.windowMode = OF_FULLSCREEN;
    settings.title = "DECOHERENCE";

    auto window = ofCreateWindow(settings);
    ofRunApp(window, make_shared<ofApp>());
    ofRunMainLoop();
    return 0;
}
