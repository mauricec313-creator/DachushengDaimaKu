"""
AV3RY-布依 — OSC接收 + 实时参数更新

在单独线程中运行OSC服务器，接收来自Node.js的参数。
不阻塞Blender主线程。

端口:
  接收: 9001 (来自Node.js的视觉参数和终止状态)
  发送: 9002 (心跳和就绪消息到Node.js)
"""

import threading
import time
import struct
import socket

# ═══════════════════════════════════════════════════
# 纯socket实现的OSC收发（不依赖python-osc库，增强兼容性）
# 如果python-osc可用则使用它，否则用内置socket
# ═══════════════════════════════════════════════════

# 当前接收到的参数（线程安全访问）
_params_lock = threading.Lock()
_current_params = {
    'rms': 0.0,
    'spectral_centroid': 0.0,
    'spectral_flatness': 0.0,
    'spectral_flux': 0.0,
    'zero_crossing_rate': 0.0,
    'current_state': 0,
    'core_e_intensity': 0.0,
}

# 终止机制状态
_termination_status = [1, 1, 1, 1, 1]  # 1=active, 0=triggered
_termination_trigger = 0  # 0=无, 1-5=对应终止类型

# OSC线程引用
_osc_thread = None
_running = False

# Node.js地址
_node_addr = ('127.0.0.1', 9002)
_send_socket = None


def get_params():
    """获取当前音频/视觉参数（线程安全）"""
    with _params_lock:
        return dict(_current_params)


def get_termination_status():
    """获取终止机制状态"""
    with _params_lock:
        return list(_termination_status)


def get_termination_trigger():
    """获取终止触发类型（0=无）"""
    with _params_lock:
        return _termination_trigger


# ═══════════════════════════════════════════════════
# OSC消息解析（最小化实现）
# ═══════════════════════════════════════════════════

def _pad4(n):
    """对齐到4字节边界"""
    return n + (4 - n % 4) % 4


def _parse_osc_message(data):
    """
    解析OSC消息
    Returns: (address, args) 或 None
    """
    try:
        # 读取地址
        end = data.index(b'\x00')
        address = data[:end].decode('utf-8')
        pos = _pad4(end + 1)

        # 读取类型标签
        if pos >= len(data) or data[pos:pos + 1] != b',':
            return (address, [])

        type_end = data.index(b'\x00', pos)
        type_tags = data[pos + 1:type_end].decode('utf-8')
        pos = _pad4(type_end + 1)

        # 解析参数
        args = []
        for tag in type_tags:
            if tag == 'f':
                val = struct.unpack('>f', data[pos:pos + 4])[0]
                args.append(val)
                pos += 4
            elif tag == 'i':
                val = struct.unpack('>i', data[pos:pos + 4])[0]
                args.append(val)
                pos += 4
            elif tag == 's':
                str_end = data.index(b'\x00', pos)
                args.append(data[pos:str_end].decode('utf-8'))
                pos = _pad4(str_end + 1)

        return (address, args)
    except Exception:
        return None


def _build_osc_message(address, args=None):
    """构建OSC消息"""
    # 地址
    addr_bytes = address.encode('utf-8') + b'\x00'
    addr_bytes += b'\x00' * ((4 - len(addr_bytes) % 4) % 4)

    if not args:
        # 无参数
        type_tag = b',\x00\x00\x00'
        return addr_bytes + type_tag

    # 类型标签
    type_str = ','
    arg_data = b''
    for arg in args:
        if isinstance(arg, float):
            type_str += 'f'
            arg_data += struct.pack('>f', arg)
        elif isinstance(arg, int):
            type_str += 'i'
            arg_data += struct.pack('>i', arg)

    type_bytes = type_str.encode('utf-8') + b'\x00'
    type_bytes += b'\x00' * ((4 - len(type_bytes) % 4) % 4)

    return addr_bytes + type_bytes + arg_data


# ═══════════════════════════════════════════════════
# OSC接收线程
# ═══════════════════════════════════════════════════

def _osc_listener():
    """OSC监听线程（后台运行）"""
    global _running, _termination_trigger

    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    sock.settimeout(1.0)  # 1秒超时，允许检查_running标志

    try:
        sock.bind(('127.0.0.1', 9001))
        print("[AV3RY-OSC] 监听端口 9001")
    except OSError as e:
        print(f"[AV3RY-OSC] 绑定端口9001失败: {e}")
        return

    while _running:
        try:
            data, addr = sock.recvfrom(4096)
            result = _parse_osc_message(data)
            if result is None:
                continue

            address, args = result

            with _params_lock:
                if address == '/visual/params' and len(args) >= 7:
                    # 音频特征 + 状态
                    _current_params['rms'] = float(args[0])
                    _current_params['spectral_centroid'] = float(args[1])
                    _current_params['spectral_flatness'] = float(args[2])
                    _current_params['spectral_flux'] = float(args[3])
                    _current_params['zero_crossing_rate'] = float(args[4])
                    _current_params['current_state'] = int(args[5])
                    _current_params['core_e_intensity'] = float(args[6])

                elif address == '/termination/status' and len(args) >= 5:
                    # 终止机制状态
                    for i in range(5):
                        _termination_status[i] = int(args[i])

                elif address == '/termination/trigger' and len(args) >= 1:
                    # 终止触发
                    _termination_trigger = int(args[0])

        except socket.timeout:
            continue
        except Exception as e:
            if _running:
                print(f"[AV3RY-OSC] 接收错误: {e}")

    sock.close()
    print("[AV3RY-OSC] 监听线程已停止")


# ═══════════════════════════════════════════════════
# 公共API
# ═══════════════════════════════════════════════════

def start_osc():
    """启动OSC接收线程"""
    global _osc_thread, _running, _send_socket

    _running = True

    # 创建发送socket
    _send_socket = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)

    # 启动接收线程
    _osc_thread = threading.Thread(target=_osc_listener, daemon=True)
    _osc_thread.start()

    # 启动心跳线程
    heartbeat_thread = threading.Thread(target=_heartbeat_loop, daemon=True)
    heartbeat_thread.start()

    print("[AV3RY-OSC] OSC通信已启动")


def stop_osc():
    """停止OSC"""
    global _running
    _running = False


def send_ready():
    """发送就绪消息到Node.js"""
    _send_osc('/blender/ready', [1])
    print("[AV3RY-OSC] 已发送就绪消息")


def _send_osc(address, args=None):
    """发送OSC消息到Node.js"""
    global _send_socket
    if _send_socket is None:
        return
    try:
        msg = _build_osc_message(address, args)
        _send_socket.sendto(msg, _node_addr)
    except Exception as e:
        print(f"[AV3RY-OSC] 发送失败: {e}")


def _heartbeat_loop():
    """心跳发送循环"""
    while _running:
        _send_osc('/blender/heartbeat', [1])
        time.sleep(10)
