#!/bin/bash
# ═══════════════════════════════════════════════════
# AV3RY-布依 — 安全停止脚本
#
# 按反序安全关闭所有进程:
#   1. 向Node.js发送停止信号（触发优雅关闭）
#   2. Node.js向SuperCollider发送 /control/shutdown
#   3. 等待SuperCollider退出
#   4. 停止Blender进程
#   5. 停止Node.js进程
# ═══════════════════════════════════════════════════

RED='\033[0;31m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
NC='\033[0m'

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PID_FILE="$PROJECT_ROOT/.pids"

echo ""
echo "╔══════════════════════════════════════╗"
echo "║  AV3RY-布依 | 安全停止               ║"
echo "╚══════════════════════════════════════╝"
echo ""

# ═══════════════════════════════════════════════════
# 1. 通过HTTP触发Node.js的优雅关闭
# ═══════════════════════════════════════════════════

echo -e "${CYAN}[1/4] 通知 Node.js 优雅关闭...${NC}"
curl -s -X POST http://localhost:3000/terminate/domestication > /dev/null 2>&1 || true
sleep 2

# ═══════════════════════════════════════════════════
# 2. 读取PID文件并逐个停止
# ═══════════════════════════════════════════════════

stop_process() {
    local name=$1
    local pid=$2

    if [ -z "$pid" ]; then
        echo -e "${YELLOW}○${NC} $name: 无PID"
        return
    fi

    if kill -0 "$pid" 2>/dev/null; then
        echo -e "${CYAN}  停止 $name (PID: $pid)...${NC}"
        kill "$pid" 2>/dev/null || true

        # 等待最多10秒
        for i in $(seq 1 10); do
            if ! kill -0 "$pid" 2>/dev/null; then
                echo -e "${GREEN}  ✓${NC} $name 已停止"
                return
            fi
            sleep 1
        done

        # 仍在运行，强制终止
        echo -e "${RED}  强制终止 $name...${NC}"
        kill -9 "$pid" 2>/dev/null || true
        echo -e "${GREEN}  ✓${NC} $name 已强制停止"
    else
        echo -e "${GREEN}✓${NC} $name (PID: $pid) 已不在运行"
    fi
}

# 3. 停止 Blender（先停视觉）
echo -e "${CYAN}[2/4] 停止 Blender...${NC}"
if [ -f "$PID_FILE" ]; then
    BLENDER_PID=$(grep "^blender:" "$PID_FILE" | cut -d: -f2)
    stop_process "Blender" "$BLENDER_PID"
fi
# 也尝试通过进程名查找
pkill -f "Blender.*main.py" 2>/dev/null || true

# 4. 停止 Node.js
echo -e "${CYAN}[3/4] 停止 Node.js...${NC}"
if [ -f "$PID_FILE" ]; then
    NODE_PID=$(grep "^node:" "$PID_FILE" | cut -d: -f2)
    stop_process "Node.js" "$NODE_PID"
fi
pkill -f "node.*server.js" 2>/dev/null || true

# 5. 停止 SuperCollider
echo -e "${CYAN}[4/4] 停止 SuperCollider...${NC}"
if [ -f "$PID_FILE" ]; then
    SC_PID=$(grep "^sc:" "$PID_FILE" | cut -d: -f2)
    stop_process "SuperCollider" "$SC_PID"
fi
pkill -f "sclang" 2>/dev/null || true
pkill -f "scsynth" 2>/dev/null || true

# 清理PID文件
rm -f "$PID_FILE"

echo ""
echo "╔══════════════════════════════════════╗"
echo "║  === AV3RY-布依 系统已停止 ===        ║"
echo "╚══════════════════════════════════════╝"
echo ""
