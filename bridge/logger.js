/**
 * AV3RY-布依 — 日志系统
 *
 * 记录所有状态变化、错误、终止事件到日志文件。
 * 日志文件也是作品的"记忆"——记录了这个数字存在的"一生"。
 *
 * 格式: [ISO时间戳] [模块] [事件] [详情]
 * 路径: logs/YYYY-MM-DD.log
 */

const fs = require('fs');
const path = require('path');

const LOGS_DIR = path.join(__dirname, '..', 'logs');

// 确保日志目录存在
if (!fs.existsSync(LOGS_DIR)) {
  fs.mkdirSync(LOGS_DIR, { recursive: true });
}

/**
 * 获取当前日期的日志文件路径
 */
function getLogFilePath() {
  const now = new Date();
  const dateStr = now.toISOString().slice(0, 10); // YYYY-MM-DD
  return path.join(LOGS_DIR, `${dateStr}.log`);
}

/**
 * 格式化日志消息
 * @param {string} module - 模块名称 (如 'scheduler', 'termination', 'osc')
 * @param {string} event - 事件类型 (如 'state_change', 'error', 'heartbeat')
 * @param {string} detail - 详细信息
 */
function formatMessage(module, event, detail) {
  const timestamp = new Date().toISOString();
  return `[${timestamp}] [${module}] [${event}] ${detail}`;
}

/**
 * 写入日志文件并输出到控制台
 */
function writeLog(level, module, event, detail) {
  const message = formatMessage(module, event, detail);
  const logPath = getLogFilePath();

  // 控制台输出（带颜色）
  switch (level) {
    case 'error':
      console.error(`\x1b[31m${message}\x1b[0m`);
      break;
    case 'warn':
      console.warn(`\x1b[33m${message}\x1b[0m`);
      break;
    case 'info':
      console.log(`\x1b[36m${message}\x1b[0m`);
      break;
    case 'debug':
      console.log(`\x1b[90m${message}\x1b[0m`);
      break;
    default:
      console.log(message);
  }

  // 异步写入文件（不阻塞主循环）
  fs.appendFile(logPath, message + '\n', (err) => {
    if (err) {
      console.error(`[logger] 写入日志失败: ${err.message}`);
    }
  });
}

// 导出不同级别的日志方法
module.exports = {
  /**
   * 信息级别日志 — 正常运行状态
   */
  info(module, event, detail = '') {
    writeLog('info', module, event, detail);
  },

  /**
   * 警告级别日志 — 需要注意但不影响运行
   */
  warn(module, event, detail = '') {
    writeLog('warn', module, event, detail);
  },

  /**
   * 错误级别日志 — 出现错误
   */
  error(module, event, detail = '') {
    writeLog('error', module, event, detail);
  },

  /**
   * 调试级别日志 — 详细的调试信息
   */
  debug(module, event, detail = '') {
    writeLog('debug', module, event, detail);
  },

  /**
   * 记录状态变化（专用方法）
   */
  stateChange(fromState, toState, reason = '') {
    writeLog('info', 'scheduler', 'state_change',
      `${fromState} → ${toState}${reason ? ' (' + reason + ')' : ''}`);
  },

  /**
   * 记录终止事件（专用方法）
   */
  termination(mechanism, detail = '') {
    writeLog('error', 'termination', mechanism, detail);
  }
};
