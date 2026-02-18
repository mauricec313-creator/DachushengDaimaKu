/**
 * AV3RY-布依 — 系统资源监控
 *
 * 使用 systeminformation 库获取系统资源数据:
 *   - CPU温度（macOS上可能需要额外工具，有fallback）
 *   - CPU负载百分比
 *   - 内存使用率
 *   - 磁盘剩余空间
 *
 * 数据用途:
 *   1. 终止机制IV（设备故障）的判断依据
 *   2. 概念映射（CPU负载 → 声音参数）
 *   3. 日志记录
 */

const si = require('systeminformation');
const logger = require('./logger');

class Monitor {
  constructor() {
    // 当前系统资源数据
    this.data = {
      cpuTemp: 0,         // CPU温度 (°C)，0表示获取失败
      cpuLoad: 0,         // CPU负载 (0-100%)
      memoryUsedPercent: 0, // 内存使用率 (0-100%)
      diskFreeGB: 0,      // 磁盘剩余空间 (GB)
      uptime: 0           // 系统运行时间 (秒)
    };

    // 是否能获取CPU温度（macOS上可能失败）
    this.canReadTemp = true;

    // 监控计时器
    this.timer = null;

    // 采集间隔
    this.interval = 10000; // 10秒
  }

  /**
   * 启动监控
   */
  start() {
    // 立即采集一次
    this._collect();

    // 定期采集
    this.timer = setInterval(() => {
      this._collect();
    }, this.interval);

    logger.info('monitor', 'started', `采集间隔: ${this.interval / 1000}s`);
  }

  /**
   * 停止监控
   */
  stop() {
    if (this.timer) {
      clearInterval(this.timer);
      this.timer = null;
    }
    logger.info('monitor', 'stopped', '');
  }

  /**
   * 采集系统资源数据
   */
  async _collect() {
    try {
      // 并行获取各项数据
      const [cpuTempData, cpuLoadData, memData, diskData, timeData] = await Promise.all([
        this._getCpuTemp(),
        si.currentLoad(),
        si.mem(),
        si.fsSize(),
        si.time()
      ]);

      // CPU温度
      this.data.cpuTemp = cpuTempData;

      // CPU负载
      this.data.cpuLoad = cpuLoadData.currentLoad || 0;

      // 内存使用率
      if (memData.total > 0) {
        this.data.memoryUsedPercent = ((memData.total - memData.available) / memData.total) * 100;
      }

      // 磁盘剩余（取第一个文件系统）
      if (diskData && diskData.length > 0) {
        this.data.diskFreeGB = (diskData[0].available || 0) / (1024 * 1024 * 1024);
      }

      // 运行时间
      this.data.uptime = timeData.uptime || 0;

    } catch (err) {
      logger.error('monitor', 'collect_error', err.message);
    }
  }

  /**
   * 获取CPU温度（macOS兼容处理）
   */
  async _getCpuTemp() {
    if (!this.canReadTemp) return 0;

    try {
      const tempData = await si.cpuTemperature();
      if (tempData.main === null || tempData.main === undefined || tempData.main === -1) {
        // macOS上获取温度可能失败
        this.canReadTemp = false;
        logger.warn('monitor', 'temp_unavailable',
          'CPU温度获取失败（macOS常见），将仅依赖CPU负载和内存监控');
        return 0;
      }
      return tempData.main;
    } catch (err) {
      this.canReadTemp = false;
      return 0;
    }
  }

  /**
   * 获取当前系统资源数据
   * @returns {object} 系统资源数据
   */
  getData() {
    return { ...this.data };
  }

  /**
   * 检查是否达到设备故障阈值
   * @param {number} tempThreshold - CPU温度阈值 (°C)
   * @param {number} memThreshold - 内存使用率阈值 (%)
   * @returns {object} { isDying: boolean, reason: string }
   */
  checkThresholds(tempThreshold, memThreshold) {
    // CPU温度检查（如果能获取到的话）
    if (this.canReadTemp && this.data.cpuTemp > tempThreshold) {
      return {
        isDying: true,
        reason: `CPU温度过高: ${this.data.cpuTemp.toFixed(1)}°C > ${tempThreshold}°C`
      };
    }

    // 内存使用率检查
    if (this.data.memoryUsedPercent > memThreshold) {
      return {
        isDying: true,
        reason: `内存使用率过高: ${this.data.memoryUsedPercent.toFixed(1)}% > ${memThreshold}%`
      };
    }

    // 如果无法获取温度，用CPU负载作为替代指标
    // 持续高负载（>95%）也可能表示系统濒临崩溃
    if (!this.canReadTemp && this.data.cpuLoad > 95) {
      return {
        isDying: true,
        reason: `CPU负载极高: ${this.data.cpuLoad.toFixed(1)}% (温度监控不可用，使用负载替代)`
      };
    }

    return { isDying: false, reason: '' };
  }
}

module.exports = Monitor;
