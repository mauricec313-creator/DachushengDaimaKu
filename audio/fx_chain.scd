/*
 * AV3RY-布依 — 效果处理链
 *
 * 信号路径: 混合总线 → 核心E(Glitch) → 效果链 → 主输出
 *
 * 效果:
 *   1. 轻微房间混响 (FreeVerb2)
 *   2. 多段压缩 (Compander)
 *   3. 硬限幅器 (Limiter, -3dB ceiling)
 *   4. 直流偏移去除 (LeakDC)
 */

(
SynthDef(\fxChain, {
    arg inBus = 0;

    var sig, left, right;

    // 读取效果总线的信号
    sig = In.ar(inBus, 2);

    // ═══════════════════════════════════════════════════
    // 1. 轻微房间混响
    //    mix很低，只为增加空间感，不是明显的混响效果
    // ═══════════════════════════════════════════════════

    left = sig[0];
    right = sig[1];

    #left, right = FreeVerb2.ar(
        left, right,
        mix: 0.08,      // 很低的湿声比例
        room: 0.3,      // 小房间
        damp: 0.7       // 高频衰减
    );

    sig = [left, right];

    // ═══════════════════════════════════════════════════
    // 2. 多段压缩
    //    保证动态范围不会过大导致直播音频失真
    //    使用两段：温和压缩 + 强限制
    // ═══════════════════════════════════════════════════

    // 温和压缩 (threshold: -20dB, ratio ~3:1)
    sig = Compander.ar(
        sig,
        sig,
        thresh: 0.1,     // -20dB
        slopeBelow: 1,   // 不扩展
        slopeAbove: 0.33, // 约3:1压缩
        clampTime: 0.01,
        relaxTime: 0.1
    );

    // 强限制 (threshold: -6dB, ratio ~10:1)
    sig = Compander.ar(
        sig,
        sig,
        thresh: 0.5,     // -6dB
        slopeBelow: 1,
        slopeAbove: 0.1,  // 约10:1
        clampTime: 0.001,
        relaxTime: 0.05
    );

    // ═══════════════════════════════════════════════════
    // 3. 直流偏移去除
    // ═══════════════════════════════════════════════════

    sig = LeakDC.ar(sig);

    // ═══════════════════════════════════════════════════
    // 4. 硬限幅器 — 绝对安全措施
    //    -3dB ceiling，防止爆音损坏设备/听力
    // ═══════════════════════════════════════════════════

    sig = Limiter.ar(sig, 0.707); // -3dB ≈ 0.707

    // 输出到主输出总线 (bus 0)
    ReplaceOut.ar(0, sig);
}).add;

"效果链 SynthDef 已加载".postln;
)
