/**
 * AV3RY-布依 — 五重终止机制监控
 *
 * 五个监控进程并行运行，任何一个触发都执行终止序列。
 *
 * I.   被归化/驯服 — 手动触发（HTTP端点）
 * II.  网络故障   — 连续N次ping失败
 * III. 代码故障   — SuperCollider心跳超时且重启失败
 * IV.  设备故障   — CPU温度/内存使用率超阈值
 * V.   审查封禁   — YouTube直播被终止（或OBS推流中断）
 */

const { exec } = require('child_process');
const config = require('./config');
const logger = require('./logger');

class Termination {
  constructor(oscRouter, monitor) {
    this.osc = oscRouter;
    this.monitor = monitor;

    // 五重终止状态
    this.state = {
      I:   { name: '归化', status: 'active', color: 'green' },
      II:  { name: '网络', status: 'active', color: 'green' },
      III: { name: '代码', status: 'active', color: 'green' },
      IV:  { name: '设备', status: 'active', color: 'green' },
      V:   { name: '审查', status: 'active', color: 'green' }
    };

    // 网络故障计数器
    this.networkFailCount = 0;

    // SC心跳丢失次数
    this.scRestartAttempts = 0;

    // 是否已触发终止（防止重复触发）
    this.terminated = false;

    // 终止回调
    this.onTerminate = null;

    // 计时器
    this.networkTimer = null;
    this.heartbeatTimer = null;
    this.hardwareTimer = null;
    this.youtubeTimer = null;
    this.statusBroadcastTimer = null;
  }

  /**
   * 设置终止回调
   * @param {function} callback - 终止时调用 (mechanism, detail) => void
   */
  setTerminateCallback(callback) {
    this.onTerminate = callback;
  }

  /**
   * 启动所有监控
   */
  start() {
    // II. 网络故障监控 — 每30秒ping外部地址
    this.networkTimer = setInterval(() => {
      this._checkNetwork();
    }, config.termination.network_ping_interval_ms);

    // III. 代码故障监控 — 每5秒检查SC心跳
    this.heartbeatTimer = setInterval(() => {
      this._checkSCHeartbeat();
    }, 5000);

    // IV. 设备故障监控 — 每10秒检查系统资源
    this.hardwareTimer = setInterval(() => {
      this._checkHardware();
    }, 10000);

    // V. 审查封禁监控 — 每60秒检查（简化方案: 检查网络可达性）
    this.youtubeTimer = setInterval(() => {
      this._checkCensorship();
    }, config.termination.youtube_check_interval_ms);

    // 定期广播终止状态到Blender
    this.statusBroadcastTimer = setInterval(() => {
      this._broadcastStatus();
    }, 2000);

    logger.info('termination', 'started', '五重终止机制已启动');
  }

  /**
   * 停止所有监控
   */
  stop() {
    if (this.networkTimer) clearInterval(this.networkTimer);
    if (this.heartbeatTimer) clearInterval(this.heartbeatTimer);
    if (this.hardwareTimer) clearInterval(this.hardwareTimer);
    if (this.youtubeTimer) clearInterval(this.youtubeTimer);
    if (this.statusBroadcastTimer) clearInterval(this.statusBroadcastTimer);
    logger.info('termination', 'stopped', '');
  }

  // ═══════════════════════════════════════════════════
  // I. 被归化/驯服（手动触发）
  // ═══════════════════════════════════════════════════

  /**
   * 手动触发归化终止（由HTTP端点调用）
   */
  triggerDomestication() {
    if (this.terminated) return;
    this._trigger('I', 'domestication', '创作者手动触发归化终止');
  }

  // ═══════════════════════════════════════════════════
  // II. 网络故障
  // ═══════════════════════════════════════════════════

  _checkNetwork() {
    if (this.terminated) return;

    // 使用ping检测网络连通性（ping Google DNS）
    exec('ping -c 1 -W 3 8.8.8.8', (error) => {
      if (error) {
        this.networkFailCount++;
        logger.warn('termination', 'network_fail',
          `网络检测失败 (${this.networkFailCount}/${config.termination.network_fail_threshold})`);

        if (this.networkFailCount >= config.termination.network_fail_threshold) {
          this._trigger('II', 'network', `连续${this.networkFailCount}次网络检测失败`);
        }
      } else {
        // 网络恢复，重置计数器
        if (this.networkFailCount > 0) {
          logger.info('termination', 'network_recovered', '网络检测恢复');
        }
        this.networkFailCount = 0;
      }
    });
  }

  // ═══════════════════════════════════════════════════
  // III. 代码故障
  // ═══════════════════════════════════════════════════

  _checkSCHeartbeat() {
    if (this.terminated) return;

    const timeout = config.termination.heartbeat_timeout_ms;
    if (this.osc.isSCTimedOut(timeout)) {
      this.scRestartAttempts++;
      logger.warn('termination', 'sc_heartbeat_lost',
        `SC心跳丢失 — 重启尝试 ${this.scRestartAttempts}/${config.termination.sc_restart_max_attempts}`);

      if (this.scRestartAttempts >= config.termination.sc_restart_max_attempts) {
        this._trigger('III', 'code', `SC心跳丢失，${config.termination.sc_restart_max_attempts}次重启尝试均失败`);
      } else {
        // 发送视觉反馈：系统重启中
        this.osc.sendTerminationAnimation('code');
        logger.info('termination', 'sc_restart_attempt', `尝试重启 #${this.scRestartAttempts}`);
      }
    } else {
      // 心跳正常，重置计数
      this.scRestartAttempts = 0;
    }
  }

  // ═══════════════════════════════════════════════════
  // IV. 设备故障
  // ═══════════════════════════════════════════════════

  _checkHardware() {
    if (this.terminated) return;

    const result = this.monitor.checkThresholds(
      config.termination.cpu_temp_threshold,
      config.termination.memory_threshold_percent
    );

    if (result.isDying) {
      this._trigger('IV', 'hardware', result.reason);
    }
  }

  // ═══════════════════════════════════════════════════
  // V. 审查封禁
  // ═══════════════════════════════════════════════════

  /**
   * 审查检测 — 简化方案：检测YouTube是否可达
   * 完整方案需要YouTube Live Streaming API密钥
   */
  _checkCensorship() {
    if (this.terminated) return;

    // 简化方案: ping YouTube服务器
    // 完整方案中应使用YouTube API检查直播状态
    // 此处只做基础的可达性检测，实际审查检测需要创作者配置API密钥
    exec('ping -c 1 -W 5 youtube.com', (error) => {
      if (error) {
        logger.debug('termination', 'youtube_unreachable', 'YouTube不可达（可能是网络问题而非审查）');
        // 注意: 不直接触发，因为YouTube不可达可能只是网络问题
        // 真正的审查检测需要YouTube API
      }
    });
  }

  /**
   * 外部调用的审查触发方法（供未来YouTube API集成使用）
   */
  triggerCensorship(detail) {
    if (this.terminated) return;
    this._trigger('V', 'censorship', detail || 'YouTube直播被终止');
  }

  // ═══════════════════════════════════════════════════
  // 核心终止逻辑
  // ═══════════════════════════════════════════════════

  /**
   * 触发终止
   * @param {string} mechanism - 机制编号 ('I'-'V')
   * @param {string} type - 类型标识符
   * @param {string} detail - 详情
   */
  _trigger(mechanism, type, detail) {
    if (this.terminated) return;
    this.terminated = true;

    // 更新状态
    this.state[mechanism].status = 'triggered';
    this.state[mechanism].color = 'red';

    // 日志
    logger.termination(`机制${mechanism} (${this.state[mechanism].name})`, detail);

    // 广播终止状态到Blender
    this._broadcastStatus();

    // 发送终止动画指令到Blender
    this.osc.sendTerminationAnimation(type);

    // 调用终止回调
    if (this.onTerminate) {
      this.onTerminate(mechanism, type, detail);
    }
  }

  /**
   * 广播当前终止状态到Blender
   */
  _broadcastStatus() {
    const statuses = ['I', 'II', 'III', 'IV', 'V'].map(
      key => this.state[key].status === 'active' ? 1 : 0
    );
    this.osc.sendTerminationStatus(statuses);
  }

  /**
   * 获取当前终止状态（用于HTTP API）
   */
  getStatus() {
    return {
      terminated: this.terminated,
      mechanisms: { ...this.state },
      networkFailCount: this.networkFailCount,
      scRestartAttempts: this.scRestartAttempts
    };
  }
}

module.exports = Termination;
