/*
 * AV3RY-布依 — OSC 控制接收
 *
 * 监听来自Node.js的控制消息，调整合成器参数。
 * Node.js发送到端口57120（SuperCollider默认监听端口）。
 *
 * 消息格式:
 *   /control/state [stateIndex]
 *   /control/coreA [density, pulseFreq, pulseDur, waveform, pan, amp]
 *   /control/coreB [numOscs, freqBase, freqSpread, freqDrift, amp]
 *   /control/coreC [noiseType, filterFreq, filterQ, filterType, numFilters, amp]
 *   /control/coreD [numDelays, feedbackCoeff, delayDrift, amp]
 *   /control/coreE [downsampleRate, bitDepth, freezeProb, shuffleAmount, intensity]
 *   /control/lfo [coreIndex, rate, depth]
 *   /control/shutdown
 */

(
// ═══════════════════════════════════════════════════
// 状态切换
// ═══════════════════════════════════════════════════

OSCdef(\ctrlState, { |msg|
    var stateIndex = msg[1].asInteger;
    ("状态切换: " ++ stateIndex).postln;
}, '/control/state');

// ═══════════════════════════════════════════════════
// 核心A: 脉冲几何
// ═══════════════════════════════════════════════════

OSCdef(\ctrlCoreA, { |msg|
    if(~synthA.notNil) {
        ~synthA.set(
            \density,   msg[1].asFloat.clip(0.1, 15000),
            \pulseFreq, msg[2].asFloat.clip(20, 20000),
            \pulseDur,  msg[3].asFloat.clip(0.00001, 0.05),
            \waveform,  msg[4].asFloat.round.clip(0, 3),
            \pan,       msg[5].asFloat.clip(-1, 1),
            \amp,       msg[6].asFloat.clip(0, 1)
        );
    };
}, '/control/coreA');

// ═══════════════════════════════════════════════════
// 核心B: 频谱织体
// ═══════════════════════════════════════════════════

OSCdef(\ctrlCoreB, { |msg|
    if(~synthB.notNil) {
        ~synthB.set(
            \numOscs,   msg[1].asFloat.clip(0, 200),
            \freqBase,  msg[2].asFloat.clip(20, 2000),
            \freqSpread, msg[3].asFloat.clip(0, 1),
            \freqDrift, msg[4].asFloat.clip(0, 1),
            \amp,       msg[5].asFloat.clip(0, 1)
        );
    };
}, '/control/coreB');

// ═══════════════════════════════════════════════════
// 核心C: 噪声雕塑
// ═══════════════════════════════════════════════════

OSCdef(\ctrlCoreC, { |msg|
    if(~synthC.notNil) {
        ~synthC.set(
            \noiseType,  msg[1].asFloat.round.clip(0, 2),
            \filterFreq, msg[2].asFloat.clip(20, 20000),
            \filterQ,    msg[3].asFloat.clip(0.1, 100),
            \filterType, msg[4].asFloat.round.clip(0, 3),
            \numFilters, msg[5].asFloat.clip(1, 20),
            \amp,        msg[6].asFloat.clip(0, 1)
        );
    };
}, '/control/coreC');

// ═══════════════════════════════════════════════════
// 核心D: 反馈网络
// ═══════════════════════════════════════════════════

OSCdef(\ctrlCoreD, { |msg|
    if(~synthD.notNil) {
        ~synthD.set(
            // msg[1] = numDelays — 在当前实现中延迟线数量固定为8
            \feedbackCoeff, msg[2].asFloat.clip(0, 0.99),  // 硬限制！
            \delayDrift,    msg[3].asFloat.clip(0, 2),
            \amp,           msg[4].asFloat.clip(0, 1)
        );
    };
}, '/control/coreD');

// ═══════════════════════════════════════════════════
// 核心E: 数字降解
// ═══════════════════════════════════════════════════

OSCdef(\ctrlCoreE, { |msg|
    if(~synthE.notNil) {
        ~synthE.set(
            \downsampleRate, msg[1].asFloat.clip(100, 44100),
            \bitDepth,       msg[2].asFloat.clip(1, 16),
            \freezeProb,     msg[3].asFloat.clip(0, 1),
            \shuffleAmount,  msg[4].asFloat.clip(0, 1),
            \intensity,      msg[5].asFloat.clip(0, 1)
        );
    };
}, '/control/coreE');

// ═══════════════════════════════════════════════════
// LFO调制参数（核心F: 呼吸层）
// ═══════════════════════════════════════════════════

OSCdef(\ctrlLFO, { |msg|
    var coreIndex = msg[1].asInteger;
    var rate = msg[2].asFloat.clip(0.001, 20);
    var depth = msg[3].asFloat.clip(0, 1);

    // 目前LFO集成在核心A中
    if(coreIndex == 0 && ~synthA.notNil) {
        ~synthA.set(\lfoRate, rate, \lfoDepth, depth);
    };

    // 将LFO参数也存到控制总线（供其他核心使用）
    if(coreIndex >= 0 && coreIndex < 5) {
        ~lfoRateBus[coreIndex].set(rate);
        ~lfoDepthBus[coreIndex].set(depth);
    };
}, '/control/lfo');

// ═══════════════════════════════════════════════════
// 安全关闭
// ═══════════════════════════════════════════════════

OSCdef(\ctrlShutdown, { |msg|
    "收到关闭指令 — 正在安全关闭 SuperCollider...".postln;

    // 停止心跳
    if(~heartbeatTask.notNil) { ~heartbeatTask.stop };

    // 渐变至沉默
    {
        // 1秒内淡出所有合成器
        [~synthA, ~synthB, ~synthC, ~synthD, ~synthE].do({ |synth|
            if(synth.notNil) {
                synth.set(\amp, 0);
            };
        });
        1.wait;

        // 释放所有合成器
        [~synthA, ~synthB, ~synthC, ~synthD, ~synthE, ~mixer, ~fxChain, ~analyzer].do({ |synth|
            if(synth.notNil) {
                synth.free;
            };
        });
        0.5.wait;

        // 关闭服务器
        s.quit;
        1.wait;
        0.exit;
    }.fork;
}, '/control/shutdown');

"OSC控制 已加载 — 监听端口 57120".postln;
)
