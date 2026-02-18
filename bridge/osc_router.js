/**
 * AV3RY-布依 — OSC通信管理
 *
 * 管理与SuperCollider和Blender之间的双向OSC通信。
 *
 * 端口分配:
 *   Node.js 监听: 57121 (来自SC的音频特征和心跳)
 *                  9002  (来自Blender的心跳)
 *   Node.js 发送到 SC: 57120
 *   Node.js 发送到 Blender: 9001
 */

const osc = require('osc');
const EventEmitter = require('events');
const config = require('./config');
const logger = require('./logger');

class OSCRouter extends EventEmitter {
  constructor() {
    super();

    // SC通信端口（接收音频特征和心跳）
    this.scPort = null;
    // Blender通信端口（接收心跳确认）
    this.blenderPort = null;

    // 连接状态
    this.scConnected = false;
    this.blenderConnected = false;

    // 上次收到心跳的时间
    this.lastSCHeartbeat = 0;
    this.lastBlenderHeartbeat = 0;
  }

  /**
   * 初始化所有OSC端口并开始监听
   */
  async start() {
    return new Promise((resolve, reject) => {
      try {
        // 创建用于接收SC消息的UDP端口
        this.scPort = new osc.UDPPort({
          localAddress: '127.0.0.1',
          localPort: config.osc.sc_send_port,  // 57121 — Node监听SC发来的消息
          remoteAddress: '127.0.0.1',
          remotePort: config.osc.sc_receive_port, // 57120 — 发送到SC
          metadata: true
        });

        // 创建用于接收Blender消息的UDP端口
        this.blenderPort = new osc.UDPPort({
          localAddress: '127.0.0.1',
          localPort: config.osc.blender_send_port, // 9002 — Node监听Blender发来的消息
          remoteAddress: '127.0.0.1',
          remotePort: config.osc.blender_receive_port, // 9001 — 发送到Blender
          metadata: true
        });

        // 注册SC消息处理
        this.scPort.on('message', (oscMsg) => {
          this._handleSCMessage(oscMsg);
        });

        // 注册Blender消息处理
        this.blenderPort.on('message', (oscMsg) => {
          this._handleBlenderMessage(oscMsg);
        });

        // 错误处理
        this.scPort.on('error', (err) => {
          logger.error('osc', 'sc_port_error', err.message);
        });

        this.blenderPort.on('error', (err) => {
          logger.error('osc', 'blender_port_error', err.message);
        });

        // 打开端口
        let portsReady = 0;
        const checkReady = () => {
          portsReady++;
          if (portsReady === 2) {
            logger.info('osc', 'started', `SC端口: ${config.osc.sc_send_port}, Blender端口: ${config.osc.blender_send_port}`);
            resolve();
          }
        };

        this.scPort.on('ready', checkReady);
        this.blenderPort.on('ready', checkReady);

        this.scPort.open();
        this.blenderPort.open();

      } catch (err) {
        reject(err);
      }
    });
  }

  /**
   * 处理来自SuperCollider的OSC消息
   */
  _handleSCMessage(oscMsg) {
    const address = oscMsg.address;
    const args = oscMsg.args ? oscMsg.args.map(a => a.value !== undefined ? a.value : a) : [];

    switch (address) {
      case '/sc/heartbeat':
        this.lastSCHeartbeat = Date.now();
        this.scConnected = true;
        this.emit('sc:heartbeat');
        break;

      case '/sc/ready':
        this.scConnected = true;
        this.lastSCHeartbeat = Date.now();
        logger.info('osc', 'sc_ready', 'SuperCollider已就绪');
        this.emit('sc:ready');
        break;

      case '/audio/features':
        // 音频特征数据: [spectralCentroid, spectralFlatness, rms, zeroCrossingRate, spectralFlux]
        if (args.length >= 5) {
          const features = {
            spectralCentroid: args[0],
            spectralFlatness: args[1],
            rms: args[2],
            zeroCrossingRate: args[3],
            spectralFlux: args[4]
          };
          this.emit('audio:features', features);
        }
        break;

      default:
        logger.debug('osc', 'sc_unknown_msg', `${address} ${JSON.stringify(args)}`);
    }
  }

  /**
   * 处理来自Blender的OSC消息
   */
  _handleBlenderMessage(oscMsg) {
    const address = oscMsg.address;
    const args = oscMsg.args ? oscMsg.args.map(a => a.value !== undefined ? a.value : a) : [];

    switch (address) {
      case '/blender/heartbeat':
        this.lastBlenderHeartbeat = Date.now();
        this.blenderConnected = true;
        this.emit('blender:heartbeat');
        break;

      case '/blender/ready':
        this.blenderConnected = true;
        this.lastBlenderHeartbeat = Date.now();
        logger.info('osc', 'blender_ready', 'Blender已就绪');
        this.emit('blender:ready');
        break;

      default:
        logger.debug('osc', 'blender_unknown_msg', `${address} ${JSON.stringify(args)}`);
    }
  }

  // ═══════════════════════════════════════════════════
  // 发送到SuperCollider的方法
  // ═══════════════════════════════════════════════════

  /**
   * 发送状态切换指令到SC
   * @param {number} stateIndex - 状态索引 (0-6)
   */
  sendStateToSC(stateIndex) {
    this._sendToSC('/control/state', [{ type: 'i', value: stateIndex }]);
  }

  /**
   * 发送核心A（脉冲几何）参数到SC
   */
  sendCoreA(density, pulseFreq, pulseDur, waveform, pan, amp) {
    this._sendToSC('/control/coreA', [
      { type: 'f', value: density },
      { type: 'f', value: pulseFreq },
      { type: 'f', value: pulseDur },
      { type: 'f', value: waveform },
      { type: 'f', value: pan },
      { type: 'f', value: amp }
    ]);
  }

  /**
   * 发送核心B（频谱织体）参数到SC
   */
  sendCoreB(numOscs, freqBase, freqSpread, freqDrift, amp) {
    this._sendToSC('/control/coreB', [
      { type: 'f', value: numOscs },
      { type: 'f', value: freqBase },
      { type: 'f', value: freqSpread },
      { type: 'f', value: freqDrift },
      { type: 'f', value: amp }
    ]);
  }

  /**
   * 发送核心C（噪声雕塑）参数到SC
   */
  sendCoreC(noiseType, filterFreq, filterQ, filterType, numFilters, amp) {
    this._sendToSC('/control/coreC', [
      { type: 'f', value: noiseType },
      { type: 'f', value: filterFreq },
      { type: 'f', value: filterQ },
      { type: 'f', value: filterType },
      { type: 'f', value: numFilters },
      { type: 'f', value: amp }
    ]);
  }

  /**
   * 发送核心D（反馈网络）参数到SC
   */
  sendCoreD(numDelays, feedbackCoeff, delayDrift, amp) {
    this._sendToSC('/control/coreD', [
      { type: 'f', value: numDelays },
      { type: 'f', value: feedbackCoeff },
      { type: 'f', value: delayDrift },
      { type: 'f', value: amp }
    ]);
  }

  /**
   * 发送核心E（数字降解）参数到SC
   */
  sendCoreE(downsampleRate, bitDepth, freezeProb, shuffleAmount, intensity) {
    this._sendToSC('/control/coreE', [
      { type: 'f', value: downsampleRate },
      { type: 'f', value: bitDepth },
      { type: 'f', value: freezeProb },
      { type: 'f', value: shuffleAmount },
      { type: 'f', value: intensity }
    ]);
  }

  /**
   * 发送LFO调制参数到SC
   * @param {number} coreIndex - 目标核心 (0=A, 1=B, 2=C, 3=D, 4=E)
   * @param {number} rate - LFO频率 (Hz)
   * @param {number} depth - 调制深度 (0-1)
   */
  sendLFO(coreIndex, rate, depth) {
    this._sendToSC('/control/lfo', [
      { type: 'i', value: coreIndex },
      { type: 'f', value: rate },
      { type: 'f', value: depth }
    ]);
  }

  /**
   * 发送关闭指令到SC
   */
  sendShutdownToSC() {
    this._sendToSC('/control/shutdown', []);
  }

  /**
   * 底层发送方法 — 发送到SC
   */
  _sendToSC(address, args) {
    if (!this.scPort) return;
    try {
      this.scPort.send({ address, args });
    } catch (err) {
      logger.error('osc', 'sc_send_error', `${address}: ${err.message}`);
    }
  }

  // ═══════════════════════════════════════════════════
  // 发送到Blender的方法
  // ═══════════════════════════════════════════════════

  /**
   * 发送音频特征和状态到Blender（驱动视觉变化）
   * @param {object} features - 音频特征对象
   * @param {number} currentState - 当前状态 (0-6)
   * @param {number} coreEIntensity - 核心E的降解强度
   */
  sendVisualsToBlender(features, currentState, coreEIntensity) {
    this._sendToBlender('/visual/params', [
      { type: 'f', value: features.rms || 0 },
      { type: 'f', value: features.spectralCentroid || 0 },
      { type: 'f', value: features.spectralFlatness || 0 },
      { type: 'f', value: features.spectralFlux || 0 },
      { type: 'f', value: features.zeroCrossingRate || 0 },
      { type: 'i', value: currentState },
      { type: 'f', value: coreEIntensity }
    ]);
  }

  /**
   * 发送终止机制状态到Blender
   * @param {Array<number>} statuses - 5个终止机制状态 (1=active, 0=triggered)
   */
  sendTerminationStatus(statuses) {
    this._sendToBlender('/termination/status', statuses.map(s => ({ type: 'i', value: s })));
  }

  /**
   * 发送终止动画指令到Blender
   * @param {string} type - 终止类型: 'domestication'|'network'|'code'|'hardware'|'censorship'
   */
  sendTerminationAnimation(type) {
    const typeMap = {
      'domestication': 1,
      'network': 2,
      'code': 3,
      'hardware': 4,
      'censorship': 5
    };
    this._sendToBlender('/termination/trigger', [
      { type: 'i', value: typeMap[type] || 0 }
    ]);
  }

  /**
   * 底层发送方法 — 发送到Blender
   */
  _sendToBlender(address, args) {
    if (!this.blenderPort) return;
    try {
      this.blenderPort.send({ address, args });
    } catch (err) {
      logger.error('osc', 'blender_send_error', `${address}: ${err.message}`);
    }
  }

  /**
   * 检查SC心跳是否超时
   * @param {number} timeoutMs - 超时毫秒数
   * @returns {boolean} true=超时
   */
  isSCTimedOut(timeoutMs) {
    if (this.lastSCHeartbeat === 0) return false; // 还没收到过心跳，不算超时
    return (Date.now() - this.lastSCHeartbeat) > timeoutMs;
  }

  /**
   * 安全关闭所有OSC端口
   */
  stop() {
    if (this.scPort) {
      try { this.scPort.close(); } catch (e) { /* ignore */ }
    }
    if (this.blenderPort) {
      try { this.blenderPort.close(); } catch (e) { /* ignore */ }
    }
    logger.info('osc', 'stopped', 'OSC端口已关闭');
  }
}

module.exports = OSCRouter;
