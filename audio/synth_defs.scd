/*
 * AV3RY-布依 — SynthDef 定义
 *
 * 六个合成核心 + 混合器
 * 所有声音完全从零合成，不使用任何预录采样。
 *
 * 核心A: 脉冲几何 (Ikeda层) — 精密微声脉冲
 * 核心B: 频谱织体 (Drone层) — 加法合成持续音色
 * 核心C: 噪声雕塑 (Noise层) — 滤波噪声
 * 核心D: 反馈网络 (Chaos层) — 延迟反馈混沌
 * 核心E: 数字降解 (Glitch层) — 破坏性数字处理
 * 核心F: 亚音频调制 (呼吸层) — 集成在其他核心的LFO中
 */

(
// ═══════════════════════════════════════════════════
// 核心A: 脉冲几何 — Ryoji Ikeda式精密微声脉冲
//
// 使用服务器端UGen实现高密度脉冲（>5000/s时仍高效）
// 核心F（呼吸层）的LFO集成在内部
// ═══════════════════════════════════════════════════

SynthDef(\coreA_pulse, {
    arg outBus = 0,
        density = 1,        // 脉冲密度 (1-10000)
        pulseFreq = 440,    // 脉冲内部振荡器频率 (20-20000Hz)
        pulseDur = 0.01,    // 单个脉冲持续时间 (0.00001-0.05s)
        waveform = 0,       // 波形: 0=正弦 1=方波 2=三角波 3=噪声burst
        pan = 0,            // 立体声位置 (-1到1)
        amp = 0,            // 振幅 (0-1)
        lfoRate = 0.1,      // 呼吸层LFO速率
        lfoDepth = 0.5;     // 呼吸层LFO深度

    var trig, env, osc, sig;
    var lfo, densityMod, freqMod;

    // 核心F: 呼吸层LFO — 调制密度和频率
    lfo = LFNoise1.kr(lfoRate).range(1 - lfoDepth, 1 + lfoDepth);
    densityMod = (density * lfo).clip(0.1, 15000);
    freqMod = pulseFreq * LFNoise1.kr(lfoRate * 0.7).range(0.95, 1.05);

    // 触发器：使用Dust实现随机密度分布
    trig = Dust.ar(densityMod);

    // 脉冲包络：极短的perc包络
    env = EnvGen.ar(
        Env.perc(0.0001, pulseDur.clip(0.00001, 0.05), 1, -8),
        trig
    );

    // 波形选择（服务器端实现，无需语言端调度）
    osc = Select.ar(waveform.round.clip(0, 3), [
        SinOsc.ar(freqMod),                    // 0: 正弦
        Pulse.ar(freqMod, 0.5),                // 1: 方波
        LFTri.ar(freqMod),                     // 2: 三角波
        WhiteNoise.ar                           // 3: 噪声burst
    ]);

    sig = osc * env;

    // 立体声定位（可随机散布）
    sig = Pan2.ar(sig, pan + LFNoise1.kr(density.sqrt * 0.01).range(-0.3, 0.3));

    // 安全限幅
    sig = LeakDC.ar(sig);
    sig = Limiter.ar(sig, 0.95);

    Out.ar(outBus, sig * amp);
}).add;

// ═══════════════════════════════════════════════════
// 核心B: 频谱织体 — 加法合成持续音色
//
// 使用DynKlang实现多振荡器合成
// 概念映射：振荡器频率可由系统数据驱动
// ═══════════════════════════════════════════════════

SynthDef(\coreB_spectral, {
    arg outBus = 0,
        numOscs = 10,       // 振荡器数量 (0-200, 实际上限由CPU决定)
        freqBase = 100,     // 基础频率 (20-2000Hz)
        freqSpread = 0,     // 频率散布 (0=谐波, 0.5=非谐波, 1=完全随机)
        freqDrift = 0.05,   // 频率漂移速率
        amp = 0;            // 整体振幅

    var sig, numActive, freqs, amps;

    // 活跃振荡器数量（平滑变化）
    numActive = numOscs.clip(0, 64).lag(2); // 实际限制在64以内保证性能

    // 使用多个SinOsc手动构建（比DynKlang更可控）
    // 64个振荡器，通过振幅控制哪些活跃
    sig = Mix.fill(64, { |i|
        var freq, ampScale, drift, isActive;

        // 该振荡器是否活跃
        isActive = (i < numActive).lag(0.5);

        // 频率计算：根据freqSpread在谐波和随机之间插值
        freq = freqBase * (
            // 谐波部分
            ((i + 1) * (1 - freqSpread)) +
            // 非谐波/随机部分（使用确定性但不规则的比例）
            ((i + 1).pow(1.1 + (freqSpread * 0.5)) * freqSpread)
        );

        // 频率漂移（使用LFNoise1缓慢调制）
        drift = LFNoise1.kr(freqDrift * (i * 0.1 + 0.5)).range(0.98, 1.02);
        freq = (freq * drift).clip(20, 20000);

        // 振幅随序号衰减（高次泛音更弱）
        ampScale = (1 / (i + 1).sqrt) * isActive;

        SinOsc.ar(freq, 0, ampScale)
    }) / 64; // 归一化

    // 立体声展宽
    sig = [sig, DelayC.ar(sig, 0.01, LFNoise1.kr(0.1).range(0.001, 0.005))];

    // 安全措施
    sig = LeakDC.ar(sig);
    sig = Limiter.ar(sig, 0.95);

    Out.ar(outBus, sig * amp);
}).add;

// ═══════════════════════════════════════════════════
// 核心C: 噪声雕塑 — 从噪声中通过滤波器雕塑声音
//
// 白噪声/粉噪声/棕噪声 → 并联滤波器阵列
// ═══════════════════════════════════════════════════

SynthDef(\coreC_noise, {
    arg outBus = 0,
        noiseType = 0,      // 噪声类型 (0=白, 1=粉, 2=棕)
        filterFreq = 1000,  // 滤波器截止频率 (20-20000Hz)
        filterQ = 1,        // 共振 (0.1-100)
        filterType = 0,     // 滤波器类型 (0=低通, 1=高通, 2=带通, 3=陷波)
        numFilters = 1,     // 并联滤波器数量 (1-20, 梳状效果)
        amp = 0;            // 振幅

    var noise, sig, rq;

    // 噪声源选择
    noise = Select.ar(noiseType.round.clip(0, 2), [
        WhiteNoise.ar,      // 0: 白噪声
        PinkNoise.ar,       // 1: 粉噪声
        BrownNoise.ar       // 2: 棕噪声
    ]);

    // 共振参数（SuperCollider用rq = 1/Q）
    rq = (1 / filterQ.clip(0.1, 100)).clip(0.005, 2);

    // 并联滤波器阵列（产生梳状滤波效果）
    sig = Mix.fill(20, { |i|
        var freq, filtered, isActive, combFreq;

        isActive = (i < numFilters.clip(1, 20)).lag(0.3);

        // 各滤波器的频率偏移（产生梳状效果）
        combFreq = filterFreq * (1 + (i * 0.07));
        combFreq = combFreq.clip(20, 20000);

        // 滤波器类型选择
        filtered = Select.ar(filterType.round.clip(0, 3), [
            RLPF.ar(noise, combFreq, rq),    // 0: 低通
            RHPF.ar(noise, combFreq, rq),    // 1: 高通
            BPF.ar(noise, combFreq, rq),     // 2: 带通
            BRF.ar(noise, combFreq, rq)      // 3: 陷波（带阻）
        ]);

        filtered * isActive
    }) / numFilters.clip(1, 20); // 按活跃滤波器数量归一化

    // 立体声
    sig = Pan2.ar(sig, LFNoise1.kr(0.05).range(-0.3, 0.3));

    // 安全限幅（高Q值时增益可能爆炸）
    sig = LeakDC.ar(sig);
    sig = Limiter.ar(sig, 0.95);

    Out.ar(outBus, sig * amp);
}).add;

// ═══════════════════════════════════════════════════
// 核心D: 反馈网络 — 多条延迟线互相反馈
//
// 产生不可预测的混沌边缘声音
// 安全措施：feedbackCoeff硬限制 + LeakDC + Limiter
// ═══════════════════════════════════════════════════

SynthDef(\coreD_feedback, {
    arg outBus = 0,
        inBus = 0,           // 输入信号总线（从混合总线取信号）
        feedbackCoeff = 0.5, // 反馈系数 (0-0.99, 绝对不能>=1!)
        delayDrift = 0.1,    // 延迟时间变化速率
        amp = 0;             // 振幅

    var input, feedback, sig;
    var delays, coeffSafe;

    // 硬限制反馈系数！
    coeffSafe = feedbackCoeff.clip(0, 0.99);

    // 从混合总线获取输入信号 + 微弱噪声（防止完全无输入时反馈网络死掉）
    input = In.ar(inBus, 2) + (PinkNoise.ar(0.001) ! 2);

    // 反馈路径
    feedback = LocalIn.ar(2);

    // 8条延迟线（延迟时间缓慢漂移，避免完全重复）
    sig = Mix.new([
        CombC.ar(input + (feedback * coeffSafe), 2.0,
            LFNoise1.kr(delayDrift * 0.3).range(0.01, 0.15), 3),
        CombC.ar(input + (feedback * coeffSafe), 2.0,
            LFNoise1.kr(delayDrift * 0.4).range(0.02, 0.23), 3),
        CombC.ar(input + (feedback * coeffSafe), 2.0,
            LFNoise1.kr(delayDrift * 0.5).range(0.03, 0.37), 3),
        CombC.ar(input + (feedback * coeffSafe), 2.0,
            LFNoise1.kr(delayDrift * 0.6).range(0.05, 0.53), 3),
        CombC.ar(input + (feedback * coeffSafe), 2.0,
            LFNoise1.kr(delayDrift * 0.7).range(0.07, 0.71), 3),
        CombC.ar(input + (feedback * coeffSafe), 2.0,
            LFNoise1.kr(delayDrift * 0.8).range(0.11, 0.97), 3),
        CombC.ar(input + (feedback * coeffSafe), 2.0,
            LFNoise1.kr(delayDrift * 0.9).range(0.13, 1.23), 3),
        CombC.ar(input + (feedback * coeffSafe), 2.0,
            LFNoise1.kr(delayDrift * 1.0).range(0.17, 1.57), 3)
    ]) / 8;

    // 反馈输出
    LocalOut.ar(sig * coeffSafe);

    // 安全措施：去除直流偏移 + 硬限幅
    sig = LeakDC.ar(sig);
    sig = Limiter.ar(sig, 0.95);

    Out.ar(outBus, sig * amp);
}).add;

// ═══════════════════════════════════════════════════
// 核心E: 数字降解 — 对混合总线信号进行破坏性数字处理
//
// 降采样 + 比特深度降低 + 频谱冻结 + Buffer时间打乱
// ═══════════════════════════════════════════════════

SynthDef(\coreE_glitch, {
    arg inBus = 0,
        outBus = 0,
        downsampleRate = 44100, // 降采样率 (100-44100Hz)
        bitDepth = 16,          // 比特深度 (1-16)
        freezeProb = 0,         // 频谱冻结概率 (0-1)
        shuffleAmount = 0,      // Buffer时间打乱 (0-1)
        intensity = 0;          // 整体降解强度/干湿比 (0-1)

    var dry, wet, sig;
    var downsampled, crushed, frozen;

    // 读取输入信号
    dry = In.ar(inBus, 2);

    // 降采样：使用Latch在低频率采样点捕获信号
    downsampled = Latch.ar(dry, Impulse.ar(downsampleRate.clip(100, 44100)));

    // 比特深度降低：量化信号到指定位深度
    crushed = (downsampled * 2.pow(bitDepth.clip(1, 16) - 1)).round / 2.pow(bitDepth.clip(1, 16) - 1);

    // 频谱冻结：使用PV_MagFreeze
    // (在FFT域中冻结频谱)
    frozen = Array.fill(2, { |ch|
        var chain;
        chain = FFT(LocalBuf(2048), crushed[ch]);
        chain = PV_MagFreeze(chain, Dust.kr(freezeProb.clip(0, 1) * 2) > 0.5);
        IFFT(chain)
    });

    // Buffer时间打乱：使用延迟线随机读取
    wet = Array.fill(2, { |ch|
        var shuffled, readPos;
        readPos = LFNoise0.kr(
            shuffleAmount.clip(0, 1) * 20 + 0.1
        ).range(0, shuffleAmount.clip(0, 1) * 0.5);
        DelayC.ar(frozen[ch], 0.5, readPos)
    });

    // 干湿混合
    sig = (dry * (1 - intensity.clip(0, 1))) + (wet * intensity.clip(0, 1));

    // 安全措施
    sig = LeakDC.ar(sig);
    sig = Limiter.ar(sig, 0.95);

    Out.ar(outBus, sig);
}).add;

// ═══════════════════════════════════════════════════
// 混合器 — 将四个核心的输出混合到一个总线
// ═══════════════════════════════════════════════════

SynthDef(\mixer, {
    arg inBusA = 0, inBusB = 2, inBusC = 4, inBusD = 6, outBus = 8;

    var a, b, c, d, mix;

    a = In.ar(inBusA, 2);
    b = In.ar(inBusB, 2);
    c = In.ar(inBusC, 2);
    d = In.ar(inBusD, 2);

    mix = a + b + c + d;

    // 防止混合后过载
    mix = Limiter.ar(mix, 0.98);

    Out.ar(outBus, mix);
}).add;

"所有 SynthDef 已加载".postln;
)
