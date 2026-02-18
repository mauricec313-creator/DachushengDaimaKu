/**
 * AV3RY-布依 — 机器学习决策引擎
 *
 * 纯JavaScript实现的多层马尔可夫链，不依赖TensorFlow。
 *
 * 功能:
 *   1. 将音频特征离散化为100种"感知状态"
 *   2. 学习感知状态之间的转移概率
 *   3. 评估声音发展是否"有趣"
 *   4. 据此微调宏观调度器的状态转移矩阵
 *   5. 定期保存学习状态到磁盘（跨会话记忆）
 */

const fs = require('fs');
const path = require('path');
const config = require('./config');
const logger = require('./logger');
const { INITIAL_TRANSITION_MATRIX } = require('./scheduler');

// 感知状态的离散化等级
const BRIGHTNESS_LEVELS = ['dark', 'mid', 'bright', 'harsh'];     // 4级 - 基于频谱质心
const DENSITY_LEVELS = ['silent', 'sparse', 'medium', 'dense', 'saturated']; // 5级 - 基于RMS+频谱平坦度
const ACTIVITY_LEVELS = ['static', 'slow', 'moderate', 'active', 'chaotic']; // 5级 - 基于频谱通量+过零率

// 频谱质心的阈值（Hz）— 将连续值映射到4个离散等级
const BRIGHTNESS_THRESHOLDS = [500, 2000, 8000]; // <500=dark, 500-2000=mid, 2000-8000=bright, >8000=harsh
// RMS + 频谱平坦度的组合阈值
const DENSITY_THRESHOLDS = [0.02, 0.1, 0.3, 0.6]; // 基于RMS
// 频谱通量 + 过零率的组合阈值
const ACTIVITY_THRESHOLDS = [0.05, 0.15, 0.35, 0.6]; // 基于频谱通量

// 持久化保存路径
const SAVE_PATH = path.join(__dirname, '..', 'ml', 'saved_state.json');

class MLEngine {
  constructor(scheduler) {
    this.scheduler = scheduler;

    // 特征历史缓冲区（最近10分钟，每100ms一个 = 6000个）
    this.featureBuffer = [];
    this.maxBufferSize = config.ml.feature_buffer_duration_ms / config.audio.feature_send_interval_ms;

    // 感知状态历史
    this.perceptualStateHistory = [];
    this.maxPerceptualHistory = 36000; // 1小时的记录（每100ms一个）

    // 马尔可夫转移计数矩阵 (100x100)
    // 键格式: "brightness_density_activity" -> { "brightness_density_activity": count, ... }
    this.transitionCounts = {};

    // 上一个感知状态
    this.lastPerceptualState = null;

    // 长期统计
    this.hourlySpectralCentroidMean = []; // 每小时的频谱质心均值
    this.rmsHistory30min = [];            // 30分钟的RMS历史

    // 计时器
    this.evaluationTimer = null;
    this.saveTimer = null;

    // 会话计数
    this.sessionCount = 0;

    // 加载已保存的状态
    this._loadState();
  }

  /**
   * 启动ML引擎
   */
  start() {
    // 定期评估（每30秒）
    this.evaluationTimer = setInterval(() => {
      this._evaluate();
    }, config.ml.evaluation_interval_ms);

    // 定期保存状态（每1小时）
    this.saveTimer = setInterval(() => {
      this._saveState();
    }, config.ml.save_interval_ms);

    // 每小时记录频谱质心均值
    this.hourlyTimer = setInterval(() => {
      this._recordHourlyStat();
    }, 3600000);

    this.sessionCount++;
    logger.info('ml_engine', 'started', `会话 #${this.sessionCount}`);
  }

  /**
   * 停止ML引擎并保存状态
   */
  stop() {
    if (this.evaluationTimer) clearInterval(this.evaluationTimer);
    if (this.saveTimer) clearInterval(this.saveTimer);
    if (this.hourlyTimer) clearInterval(this.hourlyTimer);
    this._saveState();
    logger.info('ml_engine', 'stopped', '状态已保存');
  }

  /**
   * 接收音频特征数据（由OSC路由器调用，每100ms一次）
   */
  onAudioFeatures(features) {
    // 存入缓冲区
    this.featureBuffer.push({
      ...features,
      timestamp: Date.now()
    });

    // 保持缓冲区大小
    while (this.featureBuffer.length > this.maxBufferSize) {
      this.featureBuffer.shift();
    }

    // 存入RMS历史（30分钟）
    this.rmsHistory30min.push(features.rms || 0);
    while (this.rmsHistory30min.length > 18000) { // 30分钟 = 18000个样本
      this.rmsHistory30min.shift();
    }

    // 离散化为感知状态
    const perceptualState = this._discretize(features);

    // 记录感知状态转移
    if (this.lastPerceptualState) {
      this._recordTransition(this.lastPerceptualState, perceptualState);
    }

    // 更新历史
    this.perceptualStateHistory.push({
      state: perceptualState,
      timestamp: Date.now()
    });
    while (this.perceptualStateHistory.length > this.maxPerceptualHistory) {
      this.perceptualStateHistory.shift();
    }

    this.lastPerceptualState = perceptualState;
  }

  /**
   * 将连续音频特征离散化为感知状态字符串
   */
  _discretize(features) {
    // 亮度（基于频谱质心）
    const centroid = features.spectralCentroid || 0;
    let brightness;
    if (centroid < BRIGHTNESS_THRESHOLDS[0]) brightness = BRIGHTNESS_LEVELS[0];
    else if (centroid < BRIGHTNESS_THRESHOLDS[1]) brightness = BRIGHTNESS_LEVELS[1];
    else if (centroid < BRIGHTNESS_THRESHOLDS[2]) brightness = BRIGHTNESS_LEVELS[2];
    else brightness = BRIGHTNESS_LEVELS[3];

    // 密度（基于RMS，频谱平坦度作为辅助）
    const rms = features.rms || 0;
    let density;
    if (rms < DENSITY_THRESHOLDS[0]) density = DENSITY_LEVELS[0];
    else if (rms < DENSITY_THRESHOLDS[1]) density = DENSITY_LEVELS[1];
    else if (rms < DENSITY_THRESHOLDS[2]) density = DENSITY_LEVELS[2];
    else if (rms < DENSITY_THRESHOLDS[3]) density = DENSITY_LEVELS[3];
    else density = DENSITY_LEVELS[4];

    // 活跃度（基于频谱通量）
    const flux = features.spectralFlux || 0;
    let activity;
    if (flux < ACTIVITY_THRESHOLDS[0]) activity = ACTIVITY_LEVELS[0];
    else if (flux < ACTIVITY_THRESHOLDS[1]) activity = ACTIVITY_LEVELS[1];
    else if (flux < ACTIVITY_THRESHOLDS[2]) activity = ACTIVITY_LEVELS[2];
    else if (flux < ACTIVITY_THRESHOLDS[3]) activity = ACTIVITY_LEVELS[3];
    else activity = ACTIVITY_LEVELS[4];

    return `${brightness}_${density}_${activity}`;
  }

  /**
   * 记录感知状态转移
   */
  _recordTransition(fromState, toState) {
    if (!this.transitionCounts[fromState]) {
      this.transitionCounts[fromState] = {};
    }
    if (!this.transitionCounts[fromState][toState]) {
      this.transitionCounts[fromState][toState] = 0;
    }
    this.transitionCounts[fromState][toState]++;
  }

  /**
   * 评估当前声音发展是否"有趣"
   */
  _evaluate() {
    if (this.perceptualStateHistory.length < 300) return; // 至少需要30秒数据

    const now = Date.now();
    const isInteresting = this._assessInterestingness(now);

    // 根据评估结果微调调度器的状态转移矩阵
    const currentMatrix = this.scheduler.transitionMatrix;
    const adjusted = currentMatrix.map(row => [...row]);
    const rate = config.ml.matrix_adjustment_rate; // 0.02

    if (isInteresting) {
      // 有趣：加强当前状态倾向——增加留在当前类型路径的概率
      const currentState = this.scheduler.currentState;
      this._reinforceCurrentPath(adjusted, currentState, rate);
      logger.debug('ml_engine', 'evaluation', '判定: 有趣 — 加强当前倾向');
    } else {
      // 无聊：引入随机扰动——增加意外跳跃的概率
      this._introduceRandomness(adjusted, rate * 2);
      logger.debug('ml_engine', 'evaluation', '判定: 无聊 — 引入随机扰动');
    }

    // 确保矩阵有效（每行概率和为1，无负值）
    this._normalizeMatrix(adjusted);

    // 更新调度器
    this.scheduler.updateTransitionMatrix(adjusted);
  }

  /**
   * 判断当前声音发展是否有趣
   */
  _assessInterestingness(now) {
    let score = 0;
    let checks = 0;

    // 检查1: 变化率适中（过去5分钟）
    const recent5min = this.perceptualStateHistory.filter(
      h => now - h.timestamp < 300000
    );
    if (recent5min.length > 10) {
      let transitions = 0;
      for (let i = 1; i < recent5min.length; i++) {
        if (recent5min[i].state !== recent5min[i - 1].state) transitions++;
      }
      // 理想范围: 10-50次转移
      if (transitions > 10 && transitions < 50) score++;
      checks++;
    }

    // 检查2: 不陷入循环（过去5分钟无任何状态频率>40%）
    if (recent5min.length > 50) {
      const stateCounts = {};
      for (const h of recent5min) {
        stateCounts[h.state] = (stateCounts[h.state] || 0) + 1;
      }
      const maxFreq = Math.max(...Object.values(stateCounts)) / recent5min.length;
      if (maxFreq < 0.4) score++;
      checks++;
    }

    // 检查3: 动态范围充足（过去30分钟RMS的max-min > 0.3）
    if (this.rmsHistory30min.length > 1000) {
      const rmsMax = Math.max(...this.rmsHistory30min);
      const rmsMin = Math.min(...this.rmsHistory30min);
      if (rmsMax - rmsMin > 0.3) score++;
      checks++;
    }

    // 检查4: 长期演化（频谱质心均值有变化）
    if (this.hourlySpectralCentroidMean.length >= 2) {
      const last = this.hourlySpectralCentroidMean[this.hourlySpectralCentroidMean.length - 1];
      const prev = this.hourlySpectralCentroidMean[this.hourlySpectralCentroidMean.length - 2];
      if (Math.abs(last - prev) > 100) score++;
      checks++;
    }

    // 超过半数检查通过 = 有趣
    return checks > 0 && (score / checks) >= 0.5;
  }

  /**
   * 加强当前路径——让当前状态附近的转移更可能
   */
  _reinforceCurrentPath(matrix, currentState, rate) {
    // 增加当前状态的"自然后继"的概率
    // 自然后继: 状态0→1, 1→2, 2→3, 3→4, 4→5, 5→6, 6→0
    const naturalSuccessor = (currentState + 1) % 7;

    for (let i = 0; i < 7; i++) {
      // 微调：增加自然后继的概率，减少其他的
      if (i === naturalSuccessor) {
        matrix[currentState][i] = Math.min(0.95, matrix[currentState][i] + rate);
      } else if (matrix[currentState][i] > rate) {
        matrix[currentState][i] -= rate / 6;
      }
    }
  }

  /**
   * 引入随机扰动——增加意外跳跃的概率
   */
  _introduceRandomness(matrix, rate) {
    // 随机选择一个状态对，增加其转移概率
    const from = Math.floor(Math.random() * 7);
    const to = Math.floor(Math.random() * 7);

    // 避免不合理的跳跃（从Void直接到Eruption）
    if (from === 0 && to === 4) return;

    matrix[from][to] += rate;

    // 从同一行的最大概率中减去，保持平衡
    let maxIdx = 0;
    let maxVal = 0;
    for (let i = 0; i < 7; i++) {
      if (i !== to && matrix[from][i] > maxVal) {
        maxVal = matrix[from][i];
        maxIdx = i;
      }
    }
    matrix[from][maxIdx] = Math.max(0, matrix[from][maxIdx] - rate);
  }

  /**
   * 归一化矩阵——确保每行概率和为1
   */
  _normalizeMatrix(matrix) {
    for (let i = 0; i < matrix.length; i++) {
      // 确保无负值
      for (let j = 0; j < matrix[i].length; j++) {
        matrix[i][j] = Math.max(0, matrix[i][j]);
      }
      // 归一化
      const sum = matrix[i].reduce((s, v) => s + v, 0);
      if (sum > 0) {
        for (let j = 0; j < matrix[i].length; j++) {
          matrix[i][j] /= sum;
        }
      } else {
        // 如果所有概率为0（不应该发生），均匀分布
        for (let j = 0; j < matrix[i].length; j++) {
          matrix[i][j] = 1 / 7;
        }
      }
    }
  }

  /**
   * 记录每小时频谱质心均值
   */
  _recordHourlyStat() {
    if (this.featureBuffer.length === 0) return;

    const centroidSum = this.featureBuffer.reduce((s, f) => s + (f.spectralCentroid || 0), 0);
    const mean = centroidSum / this.featureBuffer.length;
    this.hourlySpectralCentroidMean.push(mean);

    // 只保留最近24小时
    while (this.hourlySpectralCentroidMean.length > 24) {
      this.hourlySpectralCentroidMean.shift();
    }

    logger.info('ml_engine', 'hourly_stat', `频谱质心均值: ${mean.toFixed(1)}Hz`);
  }

  /**
   * 保存学习状态到磁盘
   */
  _saveState() {
    const state = {
      markov_transitions: this.transitionCounts,
      scheduler_matrix: this.scheduler.transitionMatrix,
      hourly_centroid_means: this.hourlySpectralCentroidMean,
      last_saved: new Date().toISOString(),
      session_count: this.sessionCount
    };

    try {
      const dir = path.dirname(SAVE_PATH);
      if (!fs.existsSync(dir)) {
        fs.mkdirSync(dir, { recursive: true });
      }
      fs.writeFileSync(SAVE_PATH, JSON.stringify(state, null, 2));
      logger.info('ml_engine', 'state_saved', SAVE_PATH);
    } catch (err) {
      logger.error('ml_engine', 'save_error', err.message);
    }
  }

  /**
   * 从磁盘加载学习状态
   */
  _loadState() {
    try {
      if (!fs.existsSync(SAVE_PATH)) return;
      const raw = fs.readFileSync(SAVE_PATH, 'utf-8');
      const state = JSON.parse(raw);

      if (state.markov_transitions && typeof state.markov_transitions === 'object') {
        this.transitionCounts = state.markov_transitions;
      }

      if (state.scheduler_matrix && Array.isArray(state.scheduler_matrix) && state.scheduler_matrix.length === 7) {
        this.scheduler.updateTransitionMatrix(state.scheduler_matrix);
      }

      if (state.hourly_centroid_means) {
        this.hourlySpectralCentroidMean = state.hourly_centroid_means;
      }

      this.sessionCount = state.session_count || 0;

      logger.info('ml_engine', 'state_loaded', `会话 #${this.sessionCount}, 已有转移数据: ${Object.keys(this.transitionCounts).length}种状态`);
    } catch (err) {
      logger.warn('ml_engine', 'load_error', `加载保存状态失败: ${err.message}`);
    }
  }
}

module.exports = MLEngine;
