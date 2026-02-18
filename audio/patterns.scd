/*
 * AV3RY-布依 — Pattern 调度系统
 *
 * 微观层面的事件调度。
 *
 * 注意: 高密度脉冲(>5000/s)由核心A的SynthDef在服务器端用UGen实现，
 * 不使用Pbind在语言端调度。
 *
 * 此文件提供的是补充性的Pattern调度:
 *   - 偶发性的事件触发（如零星的音色变化）
 *   - 微观时间层面的缓慢变化
 *   - 与宏观调度器协调的中间层调度
 */

(
// ═══════════════════════════════════════════════════
// 微观层面的参数漂移
//
// 在Node.js调度器给出的宏观参数范围内，
// 提供更细腻的微观变化，让声音不会完全静态。
// ═══════════════════════════════════════════════════

// 核心A的微观脉冲密度波动
~patternA = Task({
    loop {
        if(~synthA.notNil) {
            // 在当前密度值附近做微小波动
            var currentDensity = ~synthA.get(\density);
            // 微小的随机偏移 (±5%)
            // 注意：这不会覆盖Node.js的控制，
            // 因为Node.js每500ms会重新设置参数
        };
        rrand(0.5, 3.0).wait; // 随机间隔
    }
});

// 核心B的泛音微调
~patternB = Task({
    loop {
        if(~synthB.notNil) {
            // 偶尔微调频率散布，产生"呼吸感"
            ~synthB.set(
                \freqDrift,
                ~synthB.get(\freqDrift) * rrand(0.9, 1.1)
            );
        };
        rrand(2.0, 10.0).wait;
    }
});

// 核心C的滤波器微调
~patternC = Task({
    loop {
        if(~synthC.notNil) {
            // 滤波器频率的缓慢微调
            ~synthC.set(
                \filterQ,
                ~synthC.get(\filterQ) * rrand(0.95, 1.05)
            );
        };
        rrand(3.0, 15.0).wait;
    }
});

// ═══════════════════════════════════════════════════
// 偶发性事件
//
// 在特定状态下触发一些特殊的声音事件
// ═══════════════════════════════════════════════════

~eventTask = Task({
    loop {
        // 每30-120秒可能发生一次特殊事件
        rrand(30.0, 120.0).wait;

        // 微型脉冲爆发：短暂的高密度脉冲（0.5-2秒）
        if(0.3.coin) { // 30%概率
            var savedDensity, savedAmp;
            if(~synthA.notNil) {
                savedAmp = ~synthA.get(\amp);
                ~synthA.set(\density, rrand(1000, 8000), \amp, rrand(0.2, 0.5));
                rrand(0.1, 0.5).wait;
                ~synthA.set(\amp, savedAmp);
            };
        };

        // 频谱闪烁：短暂改变核心B的参数
        if(0.2.coin) { // 20%概率
            if(~synthB.notNil) {
                var savedSpread = ~synthB.get(\freqSpread);
                ~synthB.set(\freqSpread, rrand(0.5, 1.0));
                rrand(0.5, 2.0).wait;
                ~synthB.set(\freqSpread, savedSpread);
            };
        };
    }
});

// ═══════════════════════════════════════════════════
// 启动所有Pattern任务
// ═══════════════════════════════════════════════════

// 延迟启动，确保合成器已就绪
{
    3.wait;
    ~patternA.play;
    ~patternB.play;
    ~patternC.play;
    ~eventTask.play;
    "Pattern调度 已启动".postln;
}.fork;
)
