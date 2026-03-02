// ============================================================
// DECOHERENCE — ofApp Implementation
// FBO pipeline, CJK character field, shader rendering
// ============================================================

#include "ofApp.h"

void ofApp::setup() {
    ofSetFrameRate(60);
    ofSetVerticalSync(true);
    ofBackground(0);
    ofDisableArbTex(); // Use normalized texture coordinates

    width = ofGetWidth();
    height = ofGetHeight();

    // -- OSC Setup --
    osc.setup(57121);

    // -- Allocate FBOs --
    ofFboSettings fboSettings;
    fboSettings.width = width;
    fboSettings.height = height;
    fboSettings.internalformat = GL_RGBA32F;
    fboSettings.useDepth = false;
    fboSettings.numSamples = 0;

    fboWigner.allocate(fboSettings);
    fboCjk.allocate(fboSettings);
    fboFeedback.allocate(fboSettings);
    fboComposite.allocate(fboSettings);

    // Clear FBOs
    fboWigner.begin(); ofClear(0); fboWigner.end();
    fboCjk.begin(); ofClear(0); fboCjk.end();
    fboFeedback.begin(); ofClear(0); fboFeedback.end();
    fboComposite.begin(); ofClear(0); fboComposite.end();

    // -- Load Shaders --
    wignerShader.load("shaders/wigner");
    cjkFieldShader.load("shaders/cjk_field");
    feedbackShader.load("shaders/feedback");
    compositeShader.load("shaders/composite");
    collapseShader.load("shaders/collapse");

    // -- Load CJK Font --
    // Source Han Sans must be in data/ folder
    ofTrueTypeFontSettings fontSettings("SourceHanSans.otf", 48);
    fontSettings.addRanges(ofUnicode::CJKUnified);
    fontSettings.antialiased = true;
    cjkFont.load(fontSettings);

    ofTrueTypeFontSettings smallFontSettings("SourceHanSans.otf", 14);
    smallFontSettings.antialiased = true;
    cjkFontSmall.load(smallFontSettings);

    // -- Initialize CJK Characters --
    initCJKChars();

    // -- Last frame texture for hard cut --
    lastFrameTexture.allocate(width, height, GL_RGBA);

    ofLogNotice("ofApp") << "Setup complete. Resolution: " << width << "x" << height;
}

void ofApp::initCJKChars() {
    cjkChars.clear();
    cjkChars.resize(200);

    for (int i = 0; i < 200; i++) {
        CJKChar& ch = cjkChars[i];
        ch.position = glm::vec2(ofRandom(width), ofRandom(height));
        ch.scale = ofRandom(0.3f, 2.4f);
        ch.opacity = 0.0f;
        // Random CJK Unified Ideograph: U+4E00 – U+9FFF
        ch.character = (wchar_t)(0x4E00 + (int)ofRandom(0x9FFF - 0x4E00));
        ch.phase = ofRandom(TWO_PI);
        ch.fragmentProgress = 0.0f;
        ch.velocity = glm::vec2(ofRandom(-2.0f, 2.0f), ofRandom(-2.0f, 2.0f));
        ch.fragmentDelay = ofRandom(0.0f, 1.0f); // Staggered timing
    }
}

std::string ofApp::getCodepointLabel(wchar_t ch) {
    // Convert character to "U+XXXX" format
    char buf[16];
    snprintf(buf, sizeof(buf), "U+%04X", (unsigned int)ch);
    return std::string(buf);
}

void ofApp::updateCJKChars() {
    float dt = ofGetLastFrameTime();
    bool isCoupling = (osc.coupling > 0);

    for (int i = 0; i < (int)cjkChars.size(); i++) {
        CJKChar& ch = cjkChars[i];

        // Visibility based on density (staggered by index)
        float threshold = (float)i / (float)cjkChars.size();
        float targetOpacity = (osc.cjkDensity > threshold) ? 1.0f : 0.0f;
        ch.opacity = ofLerp(ch.opacity, targetOpacity, 0.02f);

        // Fragment progress with staggered delay
        float fragTarget = ofClamp(osc.cjkFragment - ch.fragmentDelay * 0.3f, 0.0f, 1.0f);
        ch.fragmentProgress = ofLerp(ch.fragmentProgress, fragTarget, 0.03f);

        // Movement: slow drift with oscillation
        float oscX = sin(elapsedTime * 0.3f + ch.phase) * 0.5f;
        float oscY = cos(elapsedTime * 0.23f + ch.phase * 1.3f) * 0.5f;

        if (isCoupling) {
            // Violent jitter during coupling events
            float jitterScale = 30.0f + osc.coupling * 20.0f;
            ch.position.x += ofRandom(-jitterScale, jitterScale);
            ch.position.y += ofRandom(-jitterScale, jitterScale);
        } else {
            // Normal slow drift (1-4 pixels/second)
            ch.position += ch.velocity * dt + glm::vec2(oscX, oscY) * dt;
        }

        // Wrap around screen
        if (ch.position.x < -50) ch.position.x = width + 50;
        if (ch.position.x > width + 50) ch.position.x = -50;
        if (ch.position.y < -50) ch.position.y = height + 50;
        if (ch.position.y > height + 50) ch.position.y = -50;

        // Scale variation based on local field value (approximated by position)
        float normalizedX = ch.position.x / width;
        float normalizedY = ch.position.y / height;
        float localField = sin(normalizedX * 5.0f + elapsedTime * 0.1f)
                         * cos(normalizedY * 3.7f + elapsedTime * 0.07f);
        ch.scale = ofClamp(0.3f + (1.0f + localField) * 1.0f, 0.3f, 2.4f);

        // Collapse phase: all characters fade out
        if (osc.collapseAmount > 0.3f) {
            float fadeFactor = ofClamp((osc.collapseAmount - 0.3f) / 0.3f, 0.0f, 1.0f);
            ch.opacity *= (1.0f - fadeFactor);
        }
    }
}

void ofApp::drawCJKField() {
    for (const CJKChar& ch : cjkChars) {
        if (ch.opacity < 0.01f) continue;

        // Color: slight blue tint that shifts toward white with fragmentation
        float blueTint = ofLerp(0.92f, 1.0f, ch.fragmentProgress);
        ofSetColor(255 * blueTint, 255 * 0.96f, 255, (int)(ch.opacity * 200));

        ofPushMatrix();
        ofTranslate(ch.position.x, ch.position.y);
        ofScale(ch.scale);

        if (ch.fragmentProgress < 0.5f) {
            // Draw full character
            std::wstring ws(1, ch.character);
            std::string s(ws.begin(), ws.end());
            if (cjkFont.isLoaded()) {
                cjkFont.drawString(s, 0, 0);
            }
        } else {
            // Blend toward codepoint label
            std::string label = getCodepointLabel(ch.character);
            float labelAlpha = (ch.fragmentProgress - 0.5f) * 2.0f;
            ofSetColor(255, 255, 255, (int)(ch.opacity * 200 * labelAlpha));
            if (cjkFontSmall.isLoaded()) {
                cjkFontSmall.drawString(label, 0, 0);
            }
        }

        ofPopMatrix();
    }
}

void ofApp::update() {
    elapsedTime = ofGetElapsedTimef();

    // Update OSC state
    osc.update();

    // Handle hard cut
    if (osc.hardCut == 1 && !isHardCut) {
        isHardCut = true;
        hardCutTime = elapsedTime;
        // Capture last frame
        fboComposite.readToPixels(lastFramePixels);
        lastFrameTexture.loadData(lastFramePixels);
    }

    if (isHardCut) return; // Stop updating after hard cut

    // Update CJK character field
    updateCJKChars();
}

void ofApp::draw() {
    // -- Handle hard cut --
    if (isHardCut) {
        float timeSinceCut = elapsedTime - hardCutTime;
        if (timeSinceCut < 0.5f) {
            // Hold last frame for 0.5s
            lastFrameTexture.draw(0, 0, width, height);
        } else {
            // Black
            ofClear(0);
        }
        return;
    }

    // ================================
    // 1. Render Wigner field to FBO
    // ================================
    fboWigner.begin();
    ofClear(0);
    wignerShader.begin();
    wignerShader.setUniform1f("H", osc.H);
    wignerShader.setUniform1f("time", elapsedTime);
    wignerShader.setUniform1f("coupling", (float)osc.coupling);
    wignerShader.setUniform1f("collapse", osc.collapseAmount);
    wignerShader.setUniform1f("scanline", osc.scanlineIntensity);
    wignerShader.setUniform1f("feedback", osc.feedbackIntensity);
    wignerShader.setUniform2f("resolution", (float)width, (float)height);
    // Collapse phase uniforms
    wignerShader.setUniform1f("gaussianRadius", osc.gaussianRadius);
    wignerShader.setUniform1f("gaussianShiftX", osc.gaussianShiftX);
    wignerShader.setUniform1f("gaussianShiftY", osc.gaussianShiftY);
    ofDrawRectangle(0, 0, width, height);
    wignerShader.end();
    fboWigner.end();

    // ================================
    // 2. Render CJK field to FBO
    // ================================
    fboCjk.begin();
    ofClear(0);
    drawCJKField();
    fboCjk.end();

    // ================================
    // 3. Composite: Wigner + CJK + Feedback -> Composite
    // ================================
    fboComposite.begin();
    ofClear(0);
    compositeShader.begin();
    compositeShader.setUniformTexture("wignerTex", fboWigner.getTexture(), 0);
    compositeShader.setUniformTexture("cjkTex", fboCjk.getTexture(), 1);
    compositeShader.setUniformTexture("feedbackTex", fboFeedback.getTexture(), 2);
    compositeShader.setUniform1f("H", osc.H);
    compositeShader.setUniform1f("collapseAmount", osc.collapseAmount);
    compositeShader.setUniform1f("scanlineIntensity", osc.scanlineIntensity);
    compositeShader.setUniform1f("coupling", (float)osc.coupling);
    compositeShader.setUniform1f("feedbackIntensity", osc.feedbackIntensity);
    compositeShader.setUniform1f("time", elapsedTime);
    compositeShader.setUniform2f("resolution", (float)width, (float)height);
    ofDrawRectangle(0, 0, width, height);
    compositeShader.end();
    fboComposite.end();

    // ================================
    // 4. Feedback: Composite -> Feedback (scale 0.998, slight blur)
    // ================================
    fboFeedback.begin();
    feedbackShader.begin();
    feedbackShader.setUniformTexture("previousFrame", fboComposite.getTexture(), 0);
    feedbackShader.setUniform1f("feedbackIntensity", osc.feedbackIntensity);
    feedbackShader.setUniform1f("time", elapsedTime);
    feedbackShader.setUniform2f("resolution", (float)width, (float)height);
    ofDrawRectangle(0, 0, width, height);
    feedbackShader.end();
    fboFeedback.end();

    // ================================
    // 5. Display final composite
    // ================================
    fboComposite.draw(0, 0, width, height);
}

void ofApp::keyPressed(int key) {
    if (key == 'f' || key == 'F') {
        ofToggleFullscreen();
    }
    if (key == OF_KEY_ESC) {
        ofExit();
    }
}
