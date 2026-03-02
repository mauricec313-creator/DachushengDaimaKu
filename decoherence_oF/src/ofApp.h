// ============================================================
// DECOHERENCE — ofApp Header
// Main application: FBO pipeline, CJK field, shader management
// ============================================================

#pragma once
#include "ofMain.h"
#include "OSCReceiver.h"

// CJK character instance in the field
struct CJKChar {
    glm::vec2 position;
    float scale;
    float opacity;
    wchar_t character;       // CJK Unified Ideographs: U+4E00 – U+9FFF
    float phase;             // Personal oscillation phase
    float fragmentProgress;  // 0.0 = full char, 1.0 = codepoint label
    glm::vec2 velocity;
    float fragmentDelay;     // Staggered fragmentation timing
};

class ofApp : public ofBaseApp {
public:
    void setup();
    void update();
    void draw();
    void keyPressed(int key);

private:
    // -- OSC --
    OSCReceiver osc;

    // -- FBOs --
    ofFbo fboWigner;
    ofFbo fboCjk;
    ofFbo fboFeedback;
    ofFbo fboComposite;

    // -- Shaders --
    ofShader wignerShader;
    ofShader cjkFieldShader;
    ofShader feedbackShader;
    ofShader compositeShader;
    ofShader collapseShader;

    // -- CJK Character System --
    std::vector<CJKChar> cjkChars;
    ofTrueTypeFont cjkFont;
    ofTrueTypeFont cjkFontSmall;  // For codepoint labels
    void initCJKChars();
    void updateCJKChars();
    void drawCJKField();
    std::string getCodepointLabel(wchar_t ch);

    // -- Timing --
    float elapsedTime = 0.0f;

    // -- Hard cut state --
    bool isHardCut = false;
    float hardCutTime = 0.0f;
    ofPixels lastFramePixels;
    ofTexture lastFrameTexture;

    // -- Resolution --
    int width = 1920;
    int height = 1080;
};
