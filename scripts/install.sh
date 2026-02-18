#!/bin/bash
# ═══════════════════════════════════════════════════
# AV3RY-布依 — 一键安装脚本
#
# 检查并安装所有依赖:
#   1. Homebrew
#   2. Node.js
#   3. SuperCollider
#   4. Blender
#   5. BlackHole 2ch虚拟声卡
#   6. npm依赖
#   7. Python依赖 (python-osc)
#   8. 创建必要的目录和文件
# ═══════════════════════════════════════════════════

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # 无颜色

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo ""
echo "╔══════════════════════════════════════╗"
echo "║  AV3RY-布依 | 安装脚本               ║"
echo "╚══════════════════════════════════════╝"
echo ""

# ═══════════════════════════════════════════════════
# 辅助函数
# ═══════════════════════════════════════════════════

check_command() {
    if command -v "$1" &> /dev/null; then
        echo -e "${GREEN}✓${NC} $2 已安装"
        return 0
    else
        echo -e "${YELLOW}○${NC} $2 未找到"
        return 1
    fi
}

# ═══════════════════════════════════════════════════
# 1. Homebrew
# ═══════════════════════════════════════════════════

echo -e "${CYAN}[1/8] 检查 Homebrew...${NC}"
if ! check_command "brew" "Homebrew"; then
    echo "正在安装 Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi

# ═══════════════════════════════════════════════════
# 2. Node.js
# ═══════════════════════════════════════════════════

echo ""
echo -e "${CYAN}[2/8] 检查 Node.js...${NC}"
if ! check_command "node" "Node.js"; then
    echo "正在安装 Node.js..."
    brew install node
fi
echo "  版本: $(node --version)"

# ═══════════════════════════════════════════════════
# 3. SuperCollider
# ═══════════════════════════════════════════════════

echo ""
echo -e "${CYAN}[3/8] 检查 SuperCollider...${NC}"
if ! check_command "sclang" "SuperCollider (sclang)"; then
    # 尝试查找 .app 内的 sclang
    if [ -f "/Applications/SuperCollider.app/Contents/MacOS/sclang" ]; then
        echo -e "${GREEN}✓${NC} SuperCollider 已安装 (在 Applications 中)"
    else
        echo "正在安装 SuperCollider..."
        brew install --cask supercollider
    fi
fi

# ═══════════════════════════════════════════════════
# 4. Blender
# ═══════════════════════════════════════════════════

echo ""
echo -e "${CYAN}[4/8] 检查 Blender...${NC}"
if ! check_command "blender" "Blender"; then
    if [ -f "/Applications/Blender.app/Contents/MacOS/Blender" ]; then
        echo -e "${GREEN}✓${NC} Blender 已安装 (在 Applications 中)"
    else
        echo "正在安装 Blender..."
        brew install --cask blender
    fi
fi

# ═══════════════════════════════════════════════════
# 5. BlackHole 2ch虚拟声卡
# ═══════════════════════════════════════════════════

echo ""
echo -e "${CYAN}[5/8] 检查 BlackHole 虚拟声卡...${NC}"
if system_profiler SPAudioDataType 2>/dev/null | grep -q "BlackHole"; then
    echo -e "${GREEN}✓${NC} BlackHole 已安装"
else
    echo "正在安装 BlackHole 2ch..."
    brew install --cask blackhole-2ch || {
        echo -e "${YELLOW}⚠ BlackHole 安装失败 — 请手动从 https://existential.audio/blackhole/ 下载安装${NC}"
    }
fi

# ═══════════════════════════════════════════════════
# 6. npm依赖
# ═══════════════════════════════════════════════════

echo ""
echo -e "${CYAN}[6/8] 安装 npm 依赖...${NC}"
cd "$PROJECT_ROOT"
npm install
echo -e "${GREEN}✓${NC} npm 依赖已安装"

# ═══════════════════════════════════════════════════
# 7. Python依赖 (python-osc)
# ═══════════════════════════════════════════════════

echo ""
echo -e "${CYAN}[7/8] 安装 Python 依赖...${NC}"
# 注意: Blender自带Python，这里安装python-osc到系统Python
# 实际上visual模块使用内置socket实现OSC，不强制依赖python-osc
pip3 install python-osc 2>/dev/null || {
    echo -e "${YELLOW}⚠ python-osc 安装失败 — 不影响运行（已使用内置socket实现）${NC}"
}

# ═══════════════════════════════════════════════════
# 8. 创建必要的目录和文件
# ═══════════════════════════════════════════════════

echo ""
echo -e "${CYAN}[8/8] 创建目录结构...${NC}"

mkdir -p "$PROJECT_ROOT/logs"
mkdir -p "$PROJECT_ROOT/ml"

# 创建初始ML状态文件（如果不存在）
if [ ! -f "$PROJECT_ROOT/ml/saved_state.json" ]; then
    echo '{"markov_transitions":{},"scheduler_matrix":null,"last_saved":null,"session_count":0}' > "$PROJECT_ROOT/ml/saved_state.json"
fi

echo -e "${GREEN}✓${NC} 目录结构已就绪"

# ═══════════════════════════════════════════════════
# 完成
# ═══════════════════════════════════════════════════

echo ""
echo "╔══════════════════════════════════════╗"
echo "║  安装完成!                            ║"
echo "╠══════════════════════════════════════╣"
echo "║                                      ║"
echo "║  下一步:                              ║"
echo "║  1. 配置BlackHole音频路由             ║"
echo "║     (在Audio MIDI Setup中创建         ║"
echo "║      Multi-Output Device)             ║"
echo "║  2. 运行 scripts/start.sh 启动系统    ║"
echo "║  3. 打开OBS开始推流                   ║"
echo "║                                      ║"
echo "╚══════════════════════════════════════╝"
echo ""
