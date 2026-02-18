/**
 * AV3RY-布依 — 配置加载器
 *
 * 从config.json加载全局配置，提供默认值fallback。
 * 所有其他模块通过 require('./config') 获取配置。
 */

const fs = require('fs');
const path = require('path');

// 配置文件路径
const CONFIG_PATH = path.join(__dirname, '..', 'config.json');

// 默认配置（当config.json缺失或某些字段缺失时使用）
const DEFAULTS = {
  osc: {
    sc_receive_port: 57120,      // SuperCollider 接收端口
    sc_send_port: 57121,         // SuperCollider 发送到 Node 的端口
    blender_receive_port: 9001,  // Blender 接收端口
    blender_send_port: 9002,     // Blender 发送到 Node 的端口
    node_listen_port: 57121      // Node.js 主监听端口
  },
  http_port: 3000,
  audio: {
    sample_rate: 44100,
    feature_send_interval_ms: 100,
    heartbeat_interval_ms: 10000
  },
  scheduler: {
    state_check_interval_ms: 5000,
    min_state_duration_ms: 10000,
    transition_matrix_update_interval_ms: 30000
  },
  termination: {
    network_ping_interval_ms: 30000,
    network_fail_threshold: 3,
    heartbeat_timeout_ms: 10000,
    sc_restart_max_attempts: 3,
    cpu_temp_threshold: 95,
    memory_threshold_percent: 90,
    youtube_check_interval_ms: 60000
  },
  ml: {
    feature_buffer_duration_ms: 600000,   // 10分钟特征缓冲
    evaluation_interval_ms: 30000,         // 30秒评估一次
    matrix_adjustment_rate: 0.02,          // 矩阵调整步长
    save_interval_ms: 3600000              // 1小时保存一次
  },
  visual: {
    resolution: [1920, 1080],
    target_fps: 30,
    max_particles: 500,
    face_subdivisions: 64
  }
};

/**
 * 深度合并两个对象，source中的值覆盖target中的值
 */
function deepMerge(target, source) {
  const result = { ...target };
  for (const key of Object.keys(source)) {
    if (source[key] && typeof source[key] === 'object' && !Array.isArray(source[key])) {
      result[key] = deepMerge(target[key] || {}, source[key]);
    } else {
      result[key] = source[key];
    }
  }
  return result;
}

/**
 * 加载配置
 */
function loadConfig() {
  let fileConfig = {};
  try {
    const raw = fs.readFileSync(CONFIG_PATH, 'utf-8');
    fileConfig = JSON.parse(raw);
  } catch (err) {
    console.warn(`[config] 无法加载 ${CONFIG_PATH}，使用默认配置: ${err.message}`);
  }
  return deepMerge(DEFAULTS, fileConfig);
}

module.exports = loadConfig();
