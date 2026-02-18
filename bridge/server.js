/**
 * AV3RY-布依 — Node.js 中枢控制层 主入口
 *
 * 启动所有子模块，建立组件间通信，提供HTTP控制面板。
 *
 * 架构:
 *   OSCRouter  ← → SuperCollider (音频引擎)
 *   OSCRouter  ← → Blender (视觉引擎)
 *   Scheduler       调度器 (七状态状态机)
 *   MLEngine         机器学习决策引擎
 *   Monitor          系统资源监控
 *   Termination      五重终止机制
 *   HTTP Server      控制面板 (端口3000)
 */

const http = require('http');
const config = require('./config');
const logger = require('./logger');
const OSCRouter = require('./osc_router');
const Scheduler = require('./scheduler');
const MLEngine = require('./ml_engine');
const Monitor = require('./monitor');
const Termination = require('./termination');

// ═══════════════════════════════════════════════════
// 初始化所有模块
// ═══════════════════════════════════════════════════

const oscRouter = new OSCRouter();
const monitor = new Monitor();
const scheduler = new Scheduler(oscRouter);
const mlEngine = new MLEngine(scheduler);
const termination = new Termination(oscRouter, monitor);

// 系统启动时间
const systemStartTime = Date.now();

// ═══════════════════════════════════════════════════
// 数据流连接
// ═══════════════════════════════════════════════════

// 音频特征数据 → ML引擎 + Blender
oscRouter.on('audio:features', (features) => {
  // 传递给ML引擎学习
  mlEngine.onAudioFeatures(features);

  // 传递给Blender驱动视觉
  oscRouter.sendVisualsToBlender(
    features,
    scheduler.currentState,
    scheduler.getCoreEIntensity()
  );
});

// ═══════════════════════════════════════════════════
// 终止处理
// ═══════════════════════════════════════════════════

termination.setTerminateCallback(async (mechanism, type, detail) => {
  logger.termination(`机制${mechanism}`, detail);
  logger.info('server', 'termination_sequence', `开始终止序列: ${type}`);

  // 根据终止类型执行不同的终止序列
  switch (type) {
    case 'domestication':
      // I. 归化: 60秒渐变至沉默
      await terminationSequenceDomestication();
      break;
    case 'network':
      // II. 网络: 30秒信号丢失效果后冻结
      await terminationSequenceNetwork();
      break;
    case 'code':
      // III. 代码: 红色错误画面，30秒后关闭
      await terminationSequenceCode();
      break;
    case 'hardware':
      // IV. 设备: 2分钟渐进衰减
      await terminationSequenceHardware();
      break;
    case 'censorship':
      // V. 审查: 继续运行5分钟
      await terminationSequenceCensorship();
      break;
  }
});

/**
 * 终止序列 I: 归化 — 60秒渐变至沉默
 */
async function terminationSequenceDomestication() {
  const duration = 60000;
  const steps = 60;
  const interval = duration / steps;

  for (let i = 0; i < steps; i++) {
    const factor = 1 - (i / steps);
    // 逐渐降低所有核心的振幅
    oscRouter.sendCoreA(1, 440, 0.01, 0, 0, 0.1 * factor);
    oscRouter.sendCoreB(0, 100, 0, 0, 0.1 * factor);
    oscRouter.sendCoreC(2, 200, 1, 0, 1, 0.05 * factor);
    oscRouter.sendCoreD(2, 0, 0, 0);
    oscRouter.sendCoreE(44100, 16, 0, 0, 0);
    await sleep(interval);
  }

  await shutdownAll();
}

/**
 * 终止序列 II: 网络 — 30秒信号丢失效果
 */
async function terminationSequenceNetwork() {
  // 发送"信号丢失"效果参数
  oscRouter.sendCoreE(2000, 4, 0.8, 0.9, 1.0);
  oscRouter.sendCoreA(100, 440, 0.01, 0, 0, 0.3);

  await sleep(30000);
  await shutdownAll();
}

/**
 * 终止序列 III: 代码 — 红色错误画面
 */
async function terminationSequenceCode() {
  await sleep(30000);
  await shutdownAll();
}

/**
 * 终止序列 IV: 设备 — 2分钟渐进衰减
 */
async function terminationSequenceHardware() {
  const duration = 120000;
  const steps = 120;
  const interval = duration / steps;

  for (let i = 0; i < steps; i++) {
    const factor = 1 - (i / steps);
    // 所有核心的密度和速率逐渐降低
    oscRouter.sendCoreA(
      Math.max(1, 500 * factor),
      440 * factor + 40,
      0.01,
      0,
      0,
      0.3 * factor
    );
    oscRouter.sendCoreB(Math.round(20 * factor), 100, 0, 0, 0.2 * factor);
    oscRouter.sendCoreC(2, 1000 * factor + 50, 5, 0, 3, 0.2 * factor);
    oscRouter.sendCoreD(2, 0.3 * factor, 0, 0.1 * factor);
    oscRouter.sendCoreE(44100 * factor + 100, 16 * factor + 1, 0, 0, 0.5 * (1 - factor));
    await sleep(interval);
  }

  await shutdownAll();
}

/**
 * 终止序列 V: 审查 — 继续运行5分钟
 */
async function terminationSequenceCensorship() {
  logger.info('server', 'censored', '已被审查 — 系统继续运行但无人可见');
  await sleep(300000); // 5分钟
  await shutdownAll();
}

/**
 * 安全关闭所有组件
 */
async function shutdownAll() {
  logger.info('server', 'shutdown', '开始安全关闭所有组件...');

  // 发送关闭指令到SC
  oscRouter.sendShutdownToSC();
  await sleep(2000);

  // 停止所有模块
  scheduler.stop();
  mlEngine.stop();
  termination.stop();
  monitor.stop();
  oscRouter.stop();

  // 关闭HTTP服务器
  if (httpServer) {
    httpServer.close();
  }

  logger.info('server', 'shutdown_complete', '=== AV3RY-布依 系统已关闭 ===');

  // 延迟退出，让日志写入完成
  setTimeout(() => {
    process.exit(0);
  }, 1000);
}

function sleep(ms) {
  return new Promise(resolve => setTimeout(resolve, ms));
}

// ═══════════════════════════════════════════════════
// HTTP控制面板
// ═══════════════════════════════════════════════════

// 极简HTML状态页面
function generateStatusPage() {
  const uptime = Math.floor((Date.now() - systemStartTime) / 1000);
  const hours = Math.floor(uptime / 3600);
  const minutes = Math.floor((uptime % 3600) / 60);
  const seconds = uptime % 60;

  const schedStatus = scheduler.getStatus();
  const termStatus = termination.getStatus();
  const monData = monitor.getData();

  return `<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<title>AV3RY-布依 控制面板</title>
<meta http-equiv="refresh" content="5">
<style>
  body { background: #0a0a0a; color: #e0e0e0; font-family: 'Courier New', monospace; padding: 20px; }
  h1 { color: #4a9eff; border-bottom: 1px solid #333; padding-bottom: 10px; }
  .status-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 20px; margin-top: 20px; }
  .panel { background: #111; border: 1px solid #333; padding: 15px; border-radius: 4px; }
  .panel h2 { color: #888; font-size: 14px; margin-top: 0; }
  .value { color: #4a9eff; font-size: 18px; }
  .termination { display: flex; gap: 15px; margin-top: 20px; }
  .term-item { text-align: center; padding: 10px; border: 1px solid #333; border-radius: 4px; flex: 1; }
  .term-active { border-color: #0f0; }
  .term-active .dot { color: #0f0; }
  .term-triggered { border-color: #f00; background: #200; }
  .term-triggered .dot { color: #f00; }
  .dot { font-size: 24px; }
  .danger-btn { background: #800; color: white; border: 2px solid #f00; padding: 15px 30px;
                font-size: 16px; cursor: pointer; margin-top: 20px; font-family: monospace; }
  .danger-btn:hover { background: #a00; }
</style>
</head>
<body>
<h1>AV3RY-布依 | 自主电声实体</h1>
<div class="status-grid">
  <div class="panel">
    <h2>当前状态</h2>
    <div class="value">${schedStatus.stateName} (${schedStatus.currentState})</div>
    <div>持续: ${Math.floor(schedStatus.elapsedInState / 1000)}s / ${Math.floor(schedStatus.stateDuration / 1000)}s</div>
  </div>
  <div class="panel">
    <h2>运行时长</h2>
    <div class="value">${hours}h ${minutes}m ${seconds}s</div>
  </div>
  <div class="panel">
    <h2>系统资源</h2>
    <div>CPU负载: ${monData.cpuLoad.toFixed(1)}%</div>
    <div>内存使用: ${monData.memoryUsedPercent.toFixed(1)}%</div>
    <div>CPU温度: ${monData.cpuTemp > 0 ? monData.cpuTemp.toFixed(1) + '°C' : 'N/A'}</div>
    <div>磁盘剩余: ${monData.diskFreeGB.toFixed(1)} GB</div>
  </div>
  <div class="panel">
    <h2>连接状态</h2>
    <div>SuperCollider: ${oscRouter.scConnected ? '🟢 已连接' : '🔴 未连接'}</div>
    <div>Blender: ${oscRouter.blenderConnected ? '🟢 已连接' : '🔴 未连接'}</div>
  </div>
</div>

<h2 style="color: #888; margin-top: 30px;">五重终止机制</h2>
<div class="termination">
  ${['I', 'II', 'III', 'IV', 'V'].map(key => {
    const t = termStatus.mechanisms[key];
    const cls = t.status === 'active' ? 'term-active' : 'term-triggered';
    return `<div class="term-item ${cls}">
      <div class="dot">●</div>
      <div>${key}. ${t.name}</div>
      <div style="font-size:12px">${t.status}</div>
    </div>`;
  }).join('')}
</div>

<button class="danger-btn" onclick="if(confirm('确定触发归化终止？这将永久终止AV3RY-布依的存在。')){fetch('/terminate/domestication',{method:'POST'}).then(()=>location.reload())}">
  触发归化终止 (I)
</button>
</body>
</html>`;
}

let httpServer = null;

function startHTTP() {
  httpServer = http.createServer((req, res) => {
    // CORS
    res.setHeader('Access-Control-Allow-Origin', '*');

    if (req.method === 'GET' && req.url === '/') {
      // HTML状态页面
      res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
      res.end(generateStatusPage());

    } else if (req.method === 'GET' && req.url === '/status') {
      // JSON状态API
      const status = {
        uptime: Date.now() - systemStartTime,
        scheduler: scheduler.getStatus(),
        termination: termination.getStatus(),
        system: monitor.getData(),
        osc: {
          scConnected: oscRouter.scConnected,
          blenderConnected: oscRouter.blenderConnected,
          lastSCHeartbeat: oscRouter.lastSCHeartbeat,
          lastBlenderHeartbeat: oscRouter.lastBlenderHeartbeat
        }
      };
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(status, null, 2));

    } else if (req.method === 'POST' && req.url === '/terminate/domestication') {
      // 触发归化终止
      termination.triggerDomestication();
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ status: 'triggered', mechanism: 'I', name: '归化' }));

    } else {
      res.writeHead(404);
      res.end('Not Found');
    }
  });

  httpServer.listen(config.http_port, '0.0.0.0', () => {
    logger.info('server', 'http_started', `HTTP控制面板: http://localhost:${config.http_port}`);
  });
}

// ═══════════════════════════════════════════════════
// 主启动流程
// ═══════════════════════════════════════════════════

async function main() {
  console.log('\n╔══════════════════════════════════════╗');
  console.log('║    AV3RY-布依 | 自主电声实体          ║');
  console.log('║    Node.js 中枢控制层                 ║');
  console.log('╚══════════════════════════════════════╝\n');

  try {
    // 1. 启动OSC通信
    logger.info('server', 'starting', '正在初始化OSC通信...');
    await oscRouter.start();

    // 2. 启动系统监控
    logger.info('server', 'starting', '正在启动系统监控...');
    monitor.start();

    // 3. 启动调度器
    logger.info('server', 'starting', '正在启动宏观结构调度器...');
    scheduler.start();

    // 4. 启动ML引擎
    logger.info('server', 'starting', '正在启动ML决策引擎...');
    mlEngine.start();

    // 5. 启动终止监控
    logger.info('server', 'starting', '正在启动五重终止机制...');
    termination.start();

    // 6. 启动HTTP控制面板
    startHTTP();

    logger.info('server', 'ready', '=== Node.js 中枢控制层已就绪 ===');
    console.log(`\n控制面板: http://localhost:${config.http_port}`);
    console.log('等待 SuperCollider 和 Blender 连接...\n');

  } catch (err) {
    logger.error('server', 'startup_error', err.message);
    console.error('启动失败:', err);
    process.exit(1);
  }
}

// 处理进程信号
process.on('SIGINT', async () => {
  logger.info('server', 'sigint', '收到SIGINT信号');
  await shutdownAll();
});

process.on('SIGTERM', async () => {
  logger.info('server', 'sigterm', '收到SIGTERM信号');
  await shutdownAll();
});

process.on('uncaughtException', (err) => {
  logger.error('server', 'uncaught_exception', err.message);
  // 不立即退出，让终止机制III捕获此情况
});

// 启动
main();
