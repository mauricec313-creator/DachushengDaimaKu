/**
 * AV3RY-布依 — 宏观结构调度器
 *
 * 七状态状态机，控制作品的宏观结构发展。
 *
 * 状态:
 *   0: Void（虚空）     — 近乎沉默
 *   1: Emergence（涌现） — 声音逐渐凝聚
 *   2: Texture（织体）   — 丰富复杂的正常运行态
 *   3: Intensify（密集化）— 参数推向极端
 *   4: Eruption（爆发）  — 最暴力的noise wall
 *   5: Collapse（崩溃）  — 系统性断裂
 *   6: Residue（残响）   — 崩溃后的余烬
 *
 * 状态转移由马尔可夫转移矩阵控制，ML引擎可以动态调整矩阵。
 */

const logger = require('./logger');

// 状态名称（用于日志和显示）
const STATE_NAMES = [
  'Void',       // 0
  'Emergence',  // 1
  'Texture',    // 2
  'Intensify',  // 3
  'Eruption',   // 4
  'Collapse',   // 5
  'Residue'     // 6
];

// 初始状态转移矩阵（行=当前状态，列=下一状态）
const INITIAL_TRANSITION_MATRIX = [
  //  Void  Emerge Texture Intens Erupt  Collap Residue
  [  0.05,  0.60,  0.20,   0.05,  0.00,  0.00,  0.10 ], // From Void
  [  0.05,  0.10,  0.65,   0.10,  0.00,  0.00,  0.10 ], // From Emergence
  [  0.05,  0.05,  0.30,   0.40,  0.05,  0.05,  0.10 ], // From Texture
  [  0.00,  0.00,  0.10,   0.20,  0.50,  0.10,  0.10 ], // From Intensify
  [  0.00,  0.00,  0.00,   0.05,  0.10,  0.70,  0.15 ], // From Eruption
  [  0.15,  0.10,  0.05,   0.00,  0.00,  0.10,  0.60 ], // From Collapse
  [  0.40,  0.30,  0.15,   0.05,  0.00,  0.00,  0.10 ]  // From Residue
];

// 各状态的持续时间范围（毫秒）
const STATE_DURATIONS = [
  [30000, 300000],    // Void: 30s - 5min
  [60000, 240000],    // Emergence: 1 - 4min
  [120000, 600000],   // Texture: 2 - 10min
  [60000, 300000],    // Intensify: 1 - 5min
  [15000, 120000],    // Eruption: 15s - 2min
  [10000, 60000],     // Collapse: 10s - 1min
  [30000, 180000]     // Residue: 30s - 3min
];

// 每种状态的目标参数范围
const STATE_PARAMS = {
  0: { // Void — 近乎沉默
    coreA: { density: [1, 3], pulseFreq: [40, 200], pulseDur: [0.001, 0.01], waveform: [0, 0], pan: [0, 0], amp: [0.0, 0.1] },
    coreB: { numOscs: [0, 0], freqBase: [40, 80], freqSpread: [0, 0], freqDrift: [0, 0], amp: [0, 0] },
    coreC: { noiseType: [2, 2], filterFreq: [50, 200], filterQ: [0.5, 2], filterType: [0, 0], numFilters: [1, 1], amp: [0, 0] },
    coreD: { numDelays: [2, 2], feedbackCoeff: [0, 0], delayDrift: [0, 0], amp: [0, 0] },
    coreE: { downsampleRate: [44100, 44100], bitDepth: [16, 16], freezeProb: [0, 0], shuffleAmount: [0, 0], intensity: [0, 0] },
    lfo: { rate: [0.01, 0.05], depth: [0.1, 0.3] }
  },
  1: { // Emergence — 声音从虚无中凝聚
    coreA: { density: [3, 50], pulseFreq: [100, 1000], pulseDur: [0.005, 0.03], waveform: [0, 1], pan: [-0.5, 0.5], amp: [0.05, 0.2] },
    coreB: { numOscs: [2, 10], freqBase: [60, 400], freqSpread: [0, 0.3], freqDrift: [0.01, 0.1], amp: [0.02, 0.1] },
    coreC: { noiseType: [1, 2], filterFreq: [100, 500], filterQ: [1, 10], filterType: [0, 2], numFilters: [1, 3], amp: [0.02, 0.1] },
    coreD: { numDelays: [2, 3], feedbackCoeff: [0, 0], delayDrift: [0, 0], amp: [0, 0] },
    coreE: { downsampleRate: [44100, 44100], bitDepth: [16, 16], freezeProb: [0, 0], shuffleAmount: [0, 0], intensity: [0, 0] },
    lfo: { rate: [0.03, 0.1], depth: [0.2, 0.5] }
  },
  2: { // Texture — 丰富复杂
    coreA: { density: [50, 500], pulseFreq: [200, 5000], pulseDur: [0.001, 0.02], waveform: [0, 3], pan: [-1, 1], amp: [0.1, 0.4] },
    coreB: { numOscs: [10, 50], freqBase: [80, 1000], freqSpread: [0.1, 0.6], freqDrift: [0.05, 0.3], amp: [0.1, 0.3] },
    coreC: { noiseType: [0, 2], filterFreq: [500, 4000], filterQ: [2, 30], filterType: [0, 3], numFilters: [2, 8], amp: [0.1, 0.3] },
    coreD: { numDelays: [2, 5], feedbackCoeff: [0.1, 0.4], delayDrift: [0.01, 0.1], amp: [0.05, 0.2] },
    coreE: { downsampleRate: [20000, 44100], bitDepth: [10, 16], freezeProb: [0, 0.05], shuffleAmount: [0, 0.1], intensity: [0, 0.15] },
    lfo: { rate: [0.05, 0.3], depth: [0.3, 0.6] }
  },
  3: { // Intensify — 推向极端
    coreA: { density: [500, 5000], pulseFreq: [1000, 12000], pulseDur: [0.0001, 0.01], waveform: [0, 3], pan: [-1, 1], amp: [0.3, 0.6] },
    coreB: { numOscs: [50, 200], freqBase: [200, 2000], freqSpread: [0.3, 0.8], freqDrift: [0.1, 0.5], amp: [0.2, 0.5] },
    coreC: { noiseType: [0, 1], filterFreq: [2000, 12000], filterQ: [10, 60], filterType: [0, 3], numFilters: [5, 15], amp: [0.2, 0.5] },
    coreD: { numDelays: [3, 6], feedbackCoeff: [0.5, 0.8], delayDrift: [0.05, 0.3], amp: [0.1, 0.4] },
    coreE: { downsampleRate: [8000, 30000], bitDepth: [6, 14], freezeProb: [0.02, 0.15], shuffleAmount: [0.05, 0.3], intensity: [0.1, 0.4] },
    lfo: { rate: [0.2, 1.0], depth: [0.5, 0.8] }
  },
  4: { // Eruption — 最暴力
    coreA: { density: [5000, 10000], pulseFreq: [5000, 20000], pulseDur: [0.00001, 0.005], waveform: [0, 3], pan: [-1, 1], amp: [0.6, 0.9] },
    coreB: { numOscs: [100, 200], freqBase: [500, 2000], freqSpread: [0.6, 1.0], freqDrift: [0.3, 1.0], amp: [0.5, 0.8] },
    coreC: { noiseType: [0, 0], filterFreq: [8000, 20000], filterQ: [30, 100], filterType: [0, 3], numFilters: [10, 20], amp: [0.5, 0.8] },
    coreD: { numDelays: [4, 8], feedbackCoeff: [0.85, 0.95], delayDrift: [0.1, 0.5], amp: [0.4, 0.8] },
    coreE: { downsampleRate: [1000, 10000], bitDepth: [2, 8], freezeProb: [0.1, 0.5], shuffleAmount: [0.3, 0.8], intensity: [0.5, 0.9] },
    lfo: { rate: [1.0, 5.0], depth: [0.8, 1.0] }
  },
  5: { // Collapse — 系统性断裂（特殊处理：随机跳跃）
    coreA: { density: [1, 10000], pulseFreq: [20, 20000], pulseDur: [0.00001, 0.05], waveform: [0, 3], pan: [-1, 1], amp: [0, 0.9] },
    coreB: { numOscs: [0, 200], freqBase: [20, 2000], freqSpread: [0, 1], freqDrift: [0, 1], amp: [0, 0.8] },
    coreC: { noiseType: [0, 2], filterFreq: [20, 20000], filterQ: [0.1, 100], filterType: [0, 3], numFilters: [1, 20], amp: [0, 0.8] },
    coreD: { numDelays: [2, 8], feedbackCoeff: [0.3, 0.6], delayDrift: [0.1, 1.0], amp: [0, 0.5] },
    coreE: { downsampleRate: [100, 44100], bitDepth: [1, 16], freezeProb: [0.3, 0.9], shuffleAmount: [0.5, 1.0], intensity: [0.8, 1.0] },
    lfo: { rate: [0.5, 10.0], depth: [0, 1.0] }
  },
  6: { // Residue — 崩溃后的余烬
    coreA: { density: [0, 1], pulseFreq: [40, 100], pulseDur: [0.01, 0.05], waveform: [0, 0], pan: [0, 0], amp: [0, 0.02] },
    coreB: { numOscs: [0, 2], freqBase: [30, 60], freqSpread: [0, 0.1], freqDrift: [0.001, 0.01], amp: [0, 0.02] },
    coreC: { noiseType: [2, 2], filterFreq: [20, 80], filterQ: [0.5, 3], filterType: [0, 0], numFilters: [1, 1], amp: [0.01, 0.05] },
    coreD: { numDelays: [2, 2], feedbackCoeff: [0, 0], delayDrift: [0, 0], amp: [0, 0] },
    coreE: { downsampleRate: [44100, 44100], bitDepth: [16, 16], freezeProb: [0, 0], shuffleAmount: [0, 0], intensity: [0, 0] },
    lfo: { rate: [0.01, 0.03], depth: [0.1, 0.2] }
  }
};

class Scheduler {
  constructor(oscRouter) {
    this.osc = oscRouter;

    // 当前状态
    this.currentState = 0; // 从Void开始
    this.stateStartTime = Date.now();
    this.stateDuration = 0; // 当前状态应持续多久（ms）

    // 转移矩阵（可被ML引擎修改）
    this.transitionMatrix = INITIAL_TRANSITION_MATRIX.map(row => [...row]);

    // 当前目标参数和当前实际参数（用于插值）
    this.targetParams = {};
    this.currentParams = {};

    // 插值进度 (0-1)
    this.interpolationProgress = 0;
    this.interpolationDuration = 5000; // 默认5秒过渡

    // 崩溃状态的特殊计时器
    this.collapseJumpInterval = null;

    // 是否已启动
    this.running = false;
    this.updateTimer = null;
  }

  /**
   * 启动调度器
   */
  start() {
    this.running = true;
    this.stateStartTime = Date.now();

    // 初始化第一个状态
    this._enterState(0);

    // 主循环：每500ms检查一次是否需要状态转移，并更新参数插值
    this.updateTimer = setInterval(() => {
      if (!this.running) return;
      this._update();
    }, 500);

    logger.info('scheduler', 'started', `初始状态: ${STATE_NAMES[0]}`);
  }

  /**
   * 停止调度器
   */
  stop() {
    this.running = false;
    if (this.updateTimer) {
      clearInterval(this.updateTimer);
      this.updateTimer = null;
    }
    if (this.collapseJumpInterval) {
      clearInterval(this.collapseJumpInterval);
      this.collapseJumpInterval = null;
    }
    logger.info('scheduler', 'stopped', '');
  }

  /**
   * 主更新循环
   */
  _update() {
    const now = Date.now();
    const elapsed = now - this.stateStartTime;

    // 检查是否到了转移时间
    if (elapsed >= this.stateDuration) {
      this._transitionToNextState();
      return;
    }

    // 更新参数插值（非崩溃状态）
    if (this.currentState !== 5) {
      this._updateInterpolation(elapsed);
    }
  }

  /**
   * 进入新状态
   */
  _enterState(stateIndex) {
    const prevState = this.currentState;
    this.currentState = stateIndex;
    this.stateStartTime = Date.now();

    // 随机确定持续时间
    const [minDur, maxDur] = STATE_DURATIONS[stateIndex];
    this.stateDuration = minDur + Math.random() * (maxDur - minDur);

    // 清理崩溃状态的计时器
    if (this.collapseJumpInterval) {
      clearInterval(this.collapseJumpInterval);
      this.collapseJumpInterval = null;
    }

    // 生成目标参数
    if (stateIndex === 5) {
      // 崩溃状态：特殊处理，参数随机跳跃
      this._startCollapseMode();
    } else {
      // 普通状态：生成目标参数并开始插值
      this.targetParams = this._generateTargetParams(stateIndex);
      this.interpolationProgress = 0;

      // 过渡时间：状态持续时间的20%，最少2秒，最多10秒
      this.interpolationDuration = Math.max(2000, Math.min(10000, this.stateDuration * 0.2));

      // 保存当前参数作为插值起点
      if (Object.keys(this.currentParams).length === 0) {
        // 首次启动，直接使用目标参数
        this.currentParams = JSON.parse(JSON.stringify(this.targetParams));
        this._sendAllParams(this.currentParams);
      }
    }

    // 发送状态到SC
    this.osc.sendStateToSC(stateIndex);

    // 日志
    logger.stateChange(STATE_NAMES[prevState], STATE_NAMES[stateIndex],
      `持续 ${(this.stateDuration / 1000).toFixed(0)}s`);
  }

  /**
   * 根据转移矩阵选择下一个状态并转移
   */
  _transitionToNextState() {
    const probabilities = this.transitionMatrix[this.currentState];
    const nextState = this._weightedRandom(probabilities);
    this._enterState(nextState);
  }

  /**
   * 根据权重概率随机选择
   * @param {Array<number>} weights - 概率权重数组
   * @returns {number} 选中的索引
   */
  _weightedRandom(weights) {
    const total = weights.reduce((sum, w) => sum + w, 0);
    let r = Math.random() * total;
    for (let i = 0; i < weights.length; i++) {
      r -= weights[i];
      if (r <= 0) return i;
    }
    return weights.length - 1;
  }

  /**
   * 为指定状态生成随机目标参数
   */
  _generateTargetParams(stateIndex) {
    const ranges = STATE_PARAMS[stateIndex];
    const params = {};

    for (const core of Object.keys(ranges)) {
      params[core] = {};
      for (const param of Object.keys(ranges[core])) {
        const [min, max] = ranges[core][param];
        params[core][param] = min + Math.random() * (max - min);
      }
    }

    return params;
  }

  /**
   * 更新参数插值并发送到SC
   */
  _updateInterpolation(elapsed) {
    if (!this.targetParams || Object.keys(this.targetParams).length === 0) return;

    // 计算插值进度
    this.interpolationProgress = Math.min(1, elapsed / this.interpolationDuration);

    // 对每个参数进行线性插值
    const interpolated = {};
    for (const core of Object.keys(this.targetParams)) {
      interpolated[core] = {};
      for (const param of Object.keys(this.targetParams[core])) {
        const from = (this.currentParams[core] && this.currentParams[core][param] !== undefined)
          ? this.currentParams[core][param]
          : this.targetParams[core][param];
        const to = this.targetParams[core][param];
        interpolated[core][param] = from + (to - from) * this._easeInOut(this.interpolationProgress);
      }
    }

    // 发送插值后的参数
    this._sendAllParams(interpolated);

    // 插值完成后，更新当前参数
    if (this.interpolationProgress >= 1) {
      this.currentParams = JSON.parse(JSON.stringify(this.targetParams));
    }
  }

  /**
   * 缓动函数（平滑过渡）
   */
  _easeInOut(t) {
    return t < 0.5 ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2;
  }

  /**
   * 崩溃模式：参数在极端值之间随机跳跃
   */
  _startCollapseMode() {
    // 每200-2000ms随机跳跃一次参数
    const jumpAndDecay = () => {
      const elapsed = Date.now() - this.stateStartTime;
      const progress = elapsed / this.stateDuration; // 0-1, 崩溃进度

      // 生成随机极端参数
      const params = this._generateTargetParams(5);

      // 随着崩溃进行，振幅逐渐衰减（但带卡顿）
      const decayFactor = Math.max(0, 1 - progress * 0.8);
      const stutter = Math.random() > 0.7 ? 0 : 1; // 30%概率完全静音（卡顿效果）

      for (const core of Object.keys(params)) {
        if (params[core].amp !== undefined) {
          params[core].amp *= decayFactor * stutter;
        }
      }

      this._sendAllParams(params);
      this.currentParams = params;
    };

    // 立即执行一次
    jumpAndDecay();

    // 设置随机间隔的跳跃
    const scheduleNextJump = () => {
      if (!this.running || this.currentState !== 5) return;
      const delay = 200 + Math.random() * 1800; // 200-2000ms
      this.collapseJumpInterval = setTimeout(() => {
        jumpAndDecay();
        scheduleNextJump();
      }, delay);
    };
    scheduleNextJump();
  }

  /**
   * 发送所有核心参数到SC
   */
  _sendAllParams(params) {
    if (!params) return;

    // 核心A
    if (params.coreA) {
      const a = params.coreA;
      this.osc.sendCoreA(
        a.density || 1,
        a.pulseFreq || 440,
        a.pulseDur || 0.01,
        Math.round(a.waveform || 0),
        a.pan || 0,
        a.amp || 0
      );
    }

    // 核心B
    if (params.coreB) {
      const b = params.coreB;
      this.osc.sendCoreB(
        Math.round(b.numOscs || 0),
        b.freqBase || 100,
        b.freqSpread || 0,
        b.freqDrift || 0,
        b.amp || 0
      );
    }

    // 核心C
    if (params.coreC) {
      const c = params.coreC;
      this.osc.sendCoreC(
        Math.round(c.noiseType || 0),
        c.filterFreq || 1000,
        c.filterQ || 1,
        Math.round(c.filterType || 0),
        Math.round(c.numFilters || 1),
        c.amp || 0
      );
    }

    // 核心D
    if (params.coreD) {
      const d = params.coreD;
      this.osc.sendCoreD(
        Math.round(d.numDelays || 2),
        Math.min(0.99, d.feedbackCoeff || 0), // 硬限制反馈系数
        d.delayDrift || 0,
        d.amp || 0
      );
    }

    // 核心E
    if (params.coreE) {
      const e = params.coreE;
      this.osc.sendCoreE(
        e.downsampleRate || 44100,
        e.bitDepth || 16,
        e.freezeProb || 0,
        e.shuffleAmount || 0,
        e.intensity || 0
      );
    }

    // LFO
    if (params.lfo) {
      for (let i = 0; i < 5; i++) {
        this.osc.sendLFO(i, params.lfo.rate || 0.1, params.lfo.depth || 0.5);
      }
    }
  }

  /**
   * 获取当前状态信息（用于HTTP API和ML引擎）
   */
  getStatus() {
    return {
      currentState: this.currentState,
      stateName: STATE_NAMES[this.currentState],
      stateStartTime: this.stateStartTime,
      stateDuration: this.stateDuration,
      elapsedInState: Date.now() - this.stateStartTime,
      interpolationProgress: this.interpolationProgress,
      currentParams: this.currentParams,
      transitionMatrix: this.transitionMatrix
    };
  }

  /**
   * 更新转移矩阵（由ML引擎调用）
   * @param {Array<Array<number>>} newMatrix - 新的转移矩阵
   */
  updateTransitionMatrix(newMatrix) {
    // 验证矩阵有效性
    if (!Array.isArray(newMatrix) || newMatrix.length !== 7) return;
    for (const row of newMatrix) {
      if (!Array.isArray(row) || row.length !== 7) return;
      const sum = row.reduce((s, v) => s + v, 0);
      if (Math.abs(sum - 1.0) > 0.01) return; // 每行概率之和必须约等于1
    }
    this.transitionMatrix = newMatrix;
    logger.info('scheduler', 'matrix_updated', '转移矩阵已被ML引擎更新');
  }

  /**
   * 获取当前核心E的强度（用于传递给Blender）
   */
  getCoreEIntensity() {
    if (this.currentParams && this.currentParams.coreE) {
      return this.currentParams.coreE.intensity || 0;
    }
    return 0;
  }
}

// 导出类和常量
module.exports = Scheduler;
module.exports.STATE_NAMES = STATE_NAMES;
module.exports.INITIAL_TRANSITION_MATRIX = INITIAL_TRANSITION_MATRIX;
