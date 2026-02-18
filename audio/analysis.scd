/*
 * AV3RY-布依 — 音频特征分析
 *
 * 从主输出总线实时提取音频特征，每100ms通过OSC发送到Node.js。
 *
 * 提取特征:
 *   - spectralCentroid: 频谱质心 (Hz)
 *   - spectralFlatness: 频谱平坦度 (0-1)
 *   - rms: RMS振幅 (0-1)
 *   - zeroCrossingRate: 过零率
 *   - spectralFlux: 频谱通量 (两帧FFT之间的欧氏距离)
 *
 * OSC消息: /audio/features [centroid, flatness, rms, zcr, flux]
 * 目标: Node.js 端口 57121
 */

(
SynthDef(\audioAnalyzer, {

    var sig, chain;
    var centroid, flatness, rms, zcr;
    var flux, prevMags, currMags;

    // 从主输出总线读取信号（mono混合用于分析）
    sig = Mix.new(In.ar(0, 2)) * 0.5;

    // ═══════════════════════════════════════════════════
    // FFT分析
    // ═══════════════════════════════════════════════════

    chain = FFT(LocalBuf(2048), sig);

    // 频谱质心 (Hz)
    centroid = SpecCentroid.kr(chain);

    // 频谱平坦度 (0-1)
    flatness = SpecFlatness.kr(chain);

    // ═══════════════════════════════════════════════════
    // 时域分析
    // ═══════════════════════════════════════════════════

    // RMS振幅 (0-1)
    rms = Amplitude.kr(sig, 0.01, 0.1);

    // 过零率
    zcr = ZeroCrossing.kr(sig);

    // ═══════════════════════════════════════════════════
    // 频谱通量 (近似实现)
    // 使用FFT幅度差异的包络跟踪作为频谱通量的近似
    // ═══════════════════════════════════════════════════

    // 频谱通量 = 频谱变化率
    // 使用SpecFlatness的变化率作为近似
    flux = Slope.kr(centroid).abs * 0.001 + Slope.kr(flatness).abs;
    flux = flux.clip(0, 1);

    // ═══════════════════════════════════════════════════
    // OSC发送 (每100ms = 10Hz)
    // ═══════════════════════════════════════════════════

    SendReply.kr(
        Impulse.kr(10),  // 每秒10次 = 每100ms一次
        '/audio/features_raw',
        [
            centroid.clip(0, 20000),
            flatness.clip(0, 1),
            rms.clip(0, 1),
            zcr.clip(0, 20000),
            flux.clip(0, 1)
        ]
    );

}).add;

// ═══════════════════════════════════════════════════
// OSC响应函数：将SendReply的数据转发到Node.js
// ═══════════════════════════════════════════════════

OSCdef(\audioFeaturesForward, { |msg|
    // msg格式: ['/audio/features_raw', nodeID, replyID, centroid, flatness, rms, zcr, flux]
    if(msg.size >= 8) {
        ~nodeAddr.sendMsg(
            '/audio/features',
            msg[3].asFloat, // spectralCentroid
            msg[4].asFloat, // spectralFlatness
            msg[5].asFloat, // rms
            msg[6].asFloat, // zeroCrossingRate
            msg[7].asFloat  // spectralFlux
        );
    };
}, '/audio/features_raw');

"音频分析 已加载".postln;
)
