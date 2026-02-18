#!/bin/bash
# ═══════════════════════════════════════════════════
# AV3RY-布依 — 一键启动脚本
#
# 启动顺序:
#   1. 检查所有依赖
#   2. 启动SuperCollider (sclang)
#   3. 等待SuperCollider就绪
#   4. 启动Node.js中枢控制层
#   5. 等待Node.js就绪
#   6. 启动Blender视觉引擎
#   7. 等待Blender就绪
#   8. 输出就绪信息
# ═══════════════════════════════════════════════════

set -e

# 颜色
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo ""
echo "╔══════════════════════════════════════╗"
echo "║  AV3RY-布依 | 自主电声实体            ║"
echo "║  系统启动中...                        ║"
echo "╚══════════════════════════════════════╝"
echo ""

# PID文件（用于stop.sh安全关闭）
PID_FILE="$PROJECT_ROOT/.pids"
> "$PID_FILE"

# ═══════════════════════════════════════════════════
# 1. 检查依赖
# ═══════════════════════════════════════════════════

echo -e "${CYAN}[1/7] 检查依赖...${NC}"

# 查找 sclang
SCLANG=""
if command -v sclang &> /dev/null; then
    SCLANG="sclang"
elif [ -f "/Applications/SuperCollider.app/Contents/MacOS/sclang" ]; then
    SCLANG="/Applications/SuperCollider.app/Contents/MacOS/sclang"
else
    echo -e "${RED}✗ SuperCollider (sclang) 未找到！请先运行 scripts/install.sh${NC}"
    exit 1
fi
echo -e "${GREEN}✓${NC} sclang: $SCLANG"

# 查找 Node.js
if ! command -v node &> /dev/null; then
    echo -e "${RED}✗ Node.js 未找到！${NC}"
    exit 1
fi
echo -e "${GREEN}✓${NC} node: $(node --version)"

# 查找 Blender
BLENDER=""
if command -v blender &> /dev/null; then
    BLENDER="blender"
elif [ -f "/Applications/Blender.app/Contents/MacOS/Blender" ]; then
    BLENDER="/Applications/Blender.app/Contents/MacOS/Blender"
else
    echo -e "${RED}✗ Blender 未找到！请先运行 scripts/install.sh${NC}"
    exit 1
fi
echo -e "${GREEN}✓${NC} blender: $BLENDER"

# 检查npm依赖
if [ ! -d "$PROJECT_ROOT/node_modules" ]; then
    echo -e "${YELLOW}⚠ npm依赖未安装，正在安装...${NC}"
    cd "$PROJECT_ROOT" && npm install
fi
echo -e "${GREEN}✓${NC} npm依赖已就绪"

# ═══════════════════════════════════════════════════
# 2. 启动 SuperCollider
# ═══════════════════════════════════════════════════

echo ""
echo -e "${CYAN}[2/7] 启动 SuperCollider...${NC}"

$SCLANG "$PROJECT_ROOT/audio/main.scd" &
SC_PID=$!
echo "sc:$SC_PID" >> "$PID_FILE"
echo "  PID: $SC_PID"

# ═══════════════════════════════════════════════════
# 3. 等待 SuperCollider 就绪 (最多30秒)
# ═══════════════════════════════════════════════════

echo -e "${CYAN}[3/7] 等待 SuperCollider 就绪...${NC}"

SC_READY=false
for i in $(seq 1 30); do
    sleep 1
    # 检查进程是否仍在运行
    if ! kill -0 $SC_PID 2>/dev/null; then
        echo -e "${RED}✗ SuperCollider 进程已退出！${NC}"
        cat "$PROJECT_ROOT/logs/"*.log 2>/dev/null | tail -20
        exit 1
    fi
    echo -n "."
done
echo ""
# 不管是否收到就绪信号，30秒后继续（Node.js会处理连接）
echo -e "${GREEN}✓${NC} SuperCollider 启动完成（等待OSC连接）"

# ═══════════════════════════════════════════════════
# 4. 启动 Node.js 中枢控制层
# ═══════════════════════════════════════════════════

echo ""
echo -e "${CYAN}[4/7] 启动 Node.js 中枢控制层...${NC}"

cd "$PROJECT_ROOT"
node bridge/server.js &
NODE_PID=$!
echo "node:$NODE_PID" >> "$PID_FILE"
echo "  PID: $NODE_PID"

# ═══════════════════════════════════════════════════
# 5. 等待 Node.js 就绪 (最多10秒)
# ═══════════════════════════════════════════════════

echo -e "${CYAN}[5/7] 等待 Node.js 就绪...${NC}"

NODE_READY=false
for i in $(seq 1 10); do
    sleep 1
    # 检查HTTP端口是否响应
    if curl -s http://localhost:3000/status > /dev/null 2>&1; then
        NODE_READY=true
        break
    fi
    echo -n "."
done
echo ""

if [ "$NODE_READY" = true ]; then
    echo -e "${GREEN}✓${NC} Node.js 中枢控制层已就绪"
else
    echo -e "${YELLOW}⚠ Node.js 未响应HTTP，但进程在运行，继续...${NC}"
fi

# ═══════════════════════════════════════════════════
# 6. 启动 Blender 视觉引擎
# ═══════════════════════════════════════════════════

echo ""
echo -e "${CYAN}[6/7] 启动 Blender 视觉引擎...${NC}"

$BLENDER --python "$PROJECT_ROOT/visual/main.py" &
BLENDER_PID=$!
echo "blender:$BLENDER_PID" >> "$PID_FILE"
echo "  PID: $BLENDER_PID"

# ═══════════════════════════════════════════════════
# 7. 等待就绪
# ═══════════════════════════════════════════════════

echo -e "${CYAN}[7/7] 等待 Blender 就绪...${NC}"
sleep 10  # Blender需要更多时间启动
echo -e "${GREEN}✓${NC} Blender 启动完成"

# ═══════════════════════════════════════════════════
# 就绪
# ═══════════════════════════════════════════════════

echo ""
echo "╔══════════════════════════════════════╗"
echo "║                                      ║"
echo "║  === AV3RY-布依 系统就绪 ===          ║"
echo "║                                      ║"
echo "║  控制面板: http://localhost:3000      ║"
echo "║                                      ║"
echo "║  下一步: 打开OBS开始推流              ║"
echo "║                                      ║"
echo "║  停止: 运行 scripts/stop.sh          ║"
echo "║  或按 Ctrl+C                         ║"
echo "║                                      ║"
echo "╚══════════════════════════════════════╝"
echo ""

# 记录PID信息
echo "进程PID: SC=$SC_PID, Node=$NODE_PID, Blender=$BLENDER_PID"

# 等待所有后台进程（按Ctrl+C时会到达这里）
trap "echo ''; echo '收到中断信号，运行 stop.sh...'; $PROJECT_ROOT/scripts/stop.sh; exit 0" INT TERM

wait
