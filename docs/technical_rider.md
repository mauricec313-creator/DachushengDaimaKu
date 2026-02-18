# AV3RY-布依 — Technical Rider / 技术清单

## 硬件要求

| 设备 | 规格 | 备注 |
|------|------|------|
| 电脑 | Mac mini, Apple M4, 24GB统一内存, 512GB | 专用运行机 |
| 网络 | 稳定的宽带互联网连接 | 上行至少10Mbps |
| 监听 | 耳机或监听音箱 (可选) | 用于调试 |

## 软件要求

| 软件 | 版本 | 用途 |
|------|------|------|
| macOS | Sequoia 或更新 | 操作系统 |
| SuperCollider | 3.13+ | 音频合成引擎 |
| Node.js | 18+ | 控制中枢 |
| Blender | 4.0+ | 视觉渲染引擎 |
| OBS Studio | 30+ | 直播推流 |
| BlackHole 2ch | 最新版 | 虚拟声卡/音频路由 |

## 网络端口

| 端口 | 协议 | 用途 |
|------|------|------|
| 57120 | UDP/OSC | SuperCollider 接收 |
| 57121 | UDP/OSC | Node.js 接收 (来自SC) |
| 9001 | UDP/OSC | Blender 接收 |
| 9002 | UDP/OSC | Node.js 接收 (来自Blender) |
| 3000 | HTTP | 控制面板 |

所有通信均为本地 (127.0.0.1)，无需开放外部端口。

## 音频路由设置

```
SuperCollider → Multi-Output Device
                 ├→ BlackHole 2ch → OBS (音频输入)
                 └→ 内建扬声器/耳机 (监听)

OBS → YouTube RTMP (音频+视频)
```

在 macOS Audio MIDI Setup 中创建 Multi-Output Device:
1. 打开 "Audio MIDI Setup" (在 Applications/Utilities 中)
2. 点击左下角 "+" → "Create Multi-Output Device"
3. 勾选 "BlackHole 2ch" 和 "MacBook Pro Speakers" (或外接监听)
4. 将 SuperCollider 的输出设备设为此 Multi-Output Device

## OBS 设置

- **视频源**: Window Capture → Blender 窗口
- **音频源**: Audio Input Capture → BlackHole 2ch
- **输出**: YouTube RTMP
- **分辨率**: 1920×1080
- **帧率**: 30fps
- **码率**: 建议4500kbps (视频) + 160kbps (音频)

## 启动流程

```bash
# 1. 一次性安装依赖
bash scripts/install.sh

# 2. 启动系统
bash scripts/start.sh

# 3. 手动打开OBS，配置视频源和音频源，开始推流

# 4. 停止系统
bash scripts/stop.sh
```

## 系统监控

- 控制面板: http://localhost:3000
- 日志文件: logs/YYYY-MM-DD.log
- ML状态: ml/saved_state.json

## 功耗和散热

- 预计CPU使用率: 40-70%
- 预计内存使用: 8-14GB
- 确保Mac mini通风良好
- 长时间运行建议使用外接散热底座

## 故障排除

| 问题 | 解决方案 |
|------|----------|
| SuperCollider无声音 | 检查音频输出设备设置 |
| Blender黑屏 | 检查EEVEE引擎设置，确认GPU驱动 |
| OBS无音频 | 确认BlackHole音频路由配置 |
| 控制面板无法访问 | 检查Node.js进程是否运行，端口3000是否被占用 |
| CPU温度过高 | 系统会自动触发"设备故障"终止机制 |
