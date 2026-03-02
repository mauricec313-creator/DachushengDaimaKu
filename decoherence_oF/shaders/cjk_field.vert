// DECOHERENCE — CJK Character SDF Field Vertex Shader
#version 410

uniform mat4 modelViewProjectionMatrix;
in vec4 position;
in vec2 texcoord;

out vec2 vUV;

void main() {
    vUV = texcoord;
    gl_Position = modelViewProjectionMatrix * position;
}
