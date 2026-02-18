# AV3RY-布依 / AV3RY-Buyei

**自主电声实体 — Autonomous Electroacoustic Entity**

一个受Alexander Schubert "Av3ry"启发的自主当代电子声音艺术系统。系统运行一个数字人形象（超现实主义化的、带有布依族抽象视觉特征的3D面部），在YouTube上进行24/7不间断直播，自主生成先锋电子音乐即兴。系统持续运行直到五种"终止机制"之一被触发。

---

## 系统架构

```
┌─────────────────────────────────────────────────────┐
│                    OBS Studio                        │
│           (捕获Blender窗口 + BlackHole音频)           │
│              → YouTube RTMP 推流                     │
└─────────────┬───────────────────────────┬───────────┘
              │ 捕获屏幕                    │ 捕获音频
┌─────────────▼───────────────┐ ┌─────────▼───────────┐
│     Blender (EEVEE实时)      │ │   SuperCollider      │
│     Python bpy API驱动       │ │   (scsynth音频服务)    │
│     OSC接收音频参数           │ │   OSC发送音频特征      │
└──────────────▲──────────────┘ └──────────▲───────────┘
               │ OSC                        │ OSC
┌──────────────┴────────────────────────────┴───────────┐
│                 Node.js 中枢控制层                      │
│   OSC路由 | ML决策引擎 | 七状态调度器 | 五重终止监控     │
└────────────────────────────────────────────────────────┘
```

## 运行环境

- **机器**: Mac mini, Apple M4, 24GB统一内存
- **系统**: macOS Sequoia+
- **依赖**: SuperCollider, Node.js 18+, Blender 4+, OBS Studio, BlackHole 2ch

## 快速开始

### 1. 安装依赖

```bash
bash scripts/install.sh
```

### 2. 启动系统

```bash
bash scripts/start.sh
```

### 3. 配置推流

1. 打开OBS Studio
2. 添加视频源: Window Capture → 选择Blender窗口
3. 添加音频源: Audio Input Capture → BlackHole 2ch
4. 配置YouTube RTMP推流并开始

### 4. 监控

- 控制面板: http://localhost:3000
- 日志: `logs/` 目录

### 5. 停止

```bash
bash scripts/stop.sh
```

## 项目结构

```
av3ry-buyi/
├── audio/                  ← SuperCollider 音频引擎
│   ├── main.scd            ← 主启动文件
│   ├── synth_defs.scd      ← 六个合成核心 SynthDef
│   ├── patterns.scd        ← 微观层面 Pattern 调度
│   ├── fx_chain.scd        ← 效果链 (混响+压缩+限幅)
│   ├── analysis.scd        ← 音频特征分析 + OSC发送
│   └── osc_control.scd     ← OSC接收控制参数
│
├── bridge/                 ← Node.js 中枢控制层
│   ├── server.js           ← 主入口
│   ├── osc_router.js       ← OSC通信管理
│   ├── scheduler.js        ← 七状态宏观结构调度器
│   ├── ml_engine.js        ← 马尔可夫链 ML 决策引擎
│   ├── termination.js      ← 五重终止机制
│   ├── monitor.js          ← 系统资源监控
│   ├── logger.js           ← 日志系统
│   └── config.js           ← 配置加载器
│
├── visual/                 ← Blender 视觉引擎
│   ├── main.py             ← 主启动脚本
│   ├── face_generator.py   ← 程序化面部生成
│   ├── materials.py        ← 材质/着色器节点
│   ├── particles.py        ← 银饰粒子系统
│   ├── osc_receiver.py     ← OSC接收
│   ├── deformer.py         ← 音频驱动面部变形
│   ├── glitch_shader.py    ← Compositor Glitch效果
│   ├── overlay.py          ← 五重终止状态显示
│   └── animation_loop.py   ← 帧更新回调
│
├── ml/                     ← ML 持久化状态
├── logs/                   ← 运行日志
├── scripts/                ← 启动/停止/安装脚本
├── docs/                   ← 概念陈述和技术文档
├── config.json             ← 全局配置
└── package.json            ← Node.js 依赖
```

## 五重终止机制

| 编号 | 名称 | 触发条件 | 终止效果 |
|------|------|----------|----------|
| I | 归化 | 创作者手动触发 | 60秒渐变至沉默，数字人变灰 |
| II | 网络 | 连续3次ping失败 | 信号丢失效果，马赛克冻结 |
| III | 代码 | SC心跳丢失且3次重启失败 | 红色错误画面 |
| IV | 设备 | CPU>95°C 或 内存>90% | 2分钟渐进衰减 |
| V | 审查 | YouTube直播被终止 | CENSORED覆盖，5分钟后关闭 |

## 七种宏观状态

```
Void(虚空) → Emergence(涌现) → Texture(织体) → Intensify(密集化)
    ↑                                                    ↓
Residue(残响) ← Collapse(崩溃) ← Eruption(爆发) ←──────┘
```

状态转移由马尔可夫矩阵控制，ML引擎根据声音发展动态调整矩阵。

## 声音风格

- **Ryoji Ikeda**: 精密微声脉冲、数据驱动
- **Alexander Schubert**: Glitch/noise质感、数字降解
- **Johannes Kreidler**: 概念化声音处理、系统数据映射

不是techno，不是EDM，是学院派前卫电子音乐即兴。

## 音频路由 (BlackHole)

```
SuperCollider → Multi-Output Device
                 ├→ BlackHole 2ch → OBS
                 └→ 监听设备
```

详见 `docs/technical_rider.md`。

## 许可

MIT

## 致谢

灵感来源: Alexander Schubert — *Av3ry* (2017)
