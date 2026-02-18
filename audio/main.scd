/*
 * AV3RY-布依 — SuperCollider 主启动文件
 *
 * 加载所有子模块，启动scsynth服务器，建立OSC通信。
 * 包含错误恢复机制和心跳发送。
 */

(
// ═══════════════════════════════════════════════════
// 服务器配置
// ═══════════════════════════════════════════════════

s.options.memSize_(65536);       // 64MB内存，防止内存不足崩溃
s.options.maxNodes_(4096);       // 增大最大节点数
s.options.numOutputBusChannels_(2); // 立体声输出
s.options.numInputBusChannels_(0);  // 不需要输入
s.options.sampleRate_(44100);

// Node.js通信地址
~nodeAddr = NetAddr("127.0.0.1", 57121);

// ═══════════════════════════════════════════════════
// 服务器启动
// ═══════════════════════════════════════════════════

s.waitForBoot({

    "=== AV3RY-布依 SuperCollider 启动中 ===".postln;

    // 预留音频总线
    // 核心A-D各占2通道（立体声），混合总线2通道
    ~busA = Bus.audio(s, 2);
    ~busB = Bus.audio(s, 2);
    ~busC = Bus.audio(s, 2);
    ~busD = Bus.audio(s, 2);
    ~mixBus = Bus.audio(s, 2);    // 混合总线（A+B+C+D → 这里）
    ~fxBus = Bus.audio(s, 2);     // 效果后的总线

    // 控制总线（LFO调制参数）
    ~lfoRateBus = Array.fill(5, { Bus.control(s, 1) });  // 5个核心的LFO速率
    ~lfoDepthBus = Array.fill(5, { Bus.control(s, 1) }); // 5个核心的LFO深度

    // 初始化LFO参数
    ~lfoRateBus.do({ |bus| bus.set(0.1) });
    ~lfoDepthBus.do({ |bus| bus.set(0.5) });

    s.sync;

    // 加载SynthDef定义
    "加载 SynthDef...".postln;
    (PathName(thisProcess.nowExecutingPath).pathOnly ++ "synth_defs.scd").load;

    s.sync;

    // 加载效果链
    "加载 效果链...".postln;
    (PathName(thisProcess.nowExecutingPath).pathOnly ++ "fx_chain.scd").load;

    s.sync;

    // 加载音频分析
    "加载 音频分析...".postln;
    (PathName(thisProcess.nowExecutingPath).pathOnly ++ "analysis.scd").load;

    s.sync;

    // 加载OSC控制接收
    "加载 OSC控制...".postln;
    (PathName(thisProcess.nowExecutingPath).pathOnly ++ "osc_control.scd").load;

    s.sync;

    // 加载Pattern调度
    "加载 Pattern调度...".postln;
    (PathName(thisProcess.nowExecutingPath).pathOnly ++ "patterns.scd").load;

    s.sync;

    // ═══════════════════════════════════════════════════
    // 启动合成器实例（按信号流顺序：源 → 混合 → 效果 → 分析）
    // ═══════════════════════════════════════════════════

    // 源合成器（添加到head，先执行）
    ~synthA = Synth(\coreA_pulse, [
        \outBus, ~busA, \density, 1, \pulseFreq, 440,
        \pulseDur, 0.01, \waveform, 0, \pan, 0, \amp, 0,
        \lfoRate, 0.1, \lfoDepth, 0.5
    ], s, \addToHead);

    ~synthB = Synth(\coreB_spectral, [
        \outBus, ~busB, \numOscs, 0, \freqBase, 100,
        \freqSpread, 0, \freqDrift, 0, \amp, 0
    ], s, \addToHead);

    ~synthC = Synth(\coreC_noise, [
        \outBus, ~busC, \noiseType, 0, \filterFreq, 1000,
        \filterQ, 1, \filterType, 0, \numFilters, 1, \amp, 0
    ], s, \addToHead);

    ~synthD = Synth(\coreD_feedback, [
        \outBus, ~busD, \inBus, ~mixBus,
        \feedbackCoeff, 0, \delayDrift, 0, \amp, 0
    ], s, \addToHead);

    s.sync;

    // 混合器（在源之后执行）
    ~mixer = Synth(\mixer, [
        \inBusA, ~busA, \inBusB, ~busB, \inBusC, ~busC,
        \inBusD, ~busD, \outBus, ~mixBus
    ], s, \addToTail);

    s.sync;

    // Glitch处理（核心E）
    ~synthE = Synth(\coreE_glitch, [
        \inBus, ~mixBus, \outBus, ~fxBus,
        \downsampleRate, 44100, \bitDepth, 16,
        \freezeProb, 0, \shuffleAmount, 0, \intensity, 0
    ], s, \addToTail);

    s.sync;

    // 效果链
    ~fxChain = Synth(\fxChain, [
        \inBus, ~fxBus
    ], s, \addToTail);

    s.sync;

    // 音频分析
    ~analyzer = Synth(\audioAnalyzer, nil, s, \addToTail);

    s.sync;

    // ═══════════════════════════════════════════════════
    // 心跳发送（每10秒）
    // ═══════════════════════════════════════════════════

    ~heartbeatTask = Task({
        loop {
            ~nodeAddr.sendMsg('/sc/heartbeat', 1);
            10.wait;
        }
    });
    ~heartbeatTask.play;

    // ═══════════════════════════════════════════════════
    // 通知Node.js：SuperCollider已就绪
    // ═══════════════════════════════════════════════════

    ~nodeAddr.sendMsg('/sc/ready', 1);
    "=== AV3RY-布依 SuperCollider 已就绪 ===".postln;

}, onFailure: {
    "!!! SuperCollider 服务器启动失败 !!!".postln;
});

// ═══════════════════════════════════════════════════
// 错误恢复：如果scsynth崩溃，尝试自动重启
// ═══════════════════════════════════════════════════

ServerBoot.add({
    "SuperCollider 服务器已启动/重启".postln;
});

ServerQuit.add({
    "!!! SuperCollider 服务器已退出 — 尝试重启...".postln;
    // 延迟3秒后尝试重启
    {
        3.wait;
        if(s.serverRunning.not) {
            "尝试重启 scsynth...".postln;
            s.boot;
        };
    }.fork;
});
)
