"""
AV3RY-布依 — 实时面部变形逻辑

音频-视觉参数映射:
  RMS振幅          → 面部顶点位移幅度
  频谱质心         → 变形方向（低频=向下融化, 高频=向上尖锐化）
  频谱平坦度       → 蜡染纹理显现程度
  频谱通量         → 粒子发射率
  过零率           → 颜色饱和度偏移
  当前状态(0-6)    → 整体色调
  核心E强度        → Glitch shader强度
"""

import bpy
import math
from mathutils import Vector, noise


# 状态对应的色调映射 (Hue偏移值，0.5=无偏移)
# 色相范围 0-1 在Blender中对应色轮
STATE_COLORS = {
    0: {'hue': 0.62, 'sat': 0.6, 'val': 0.3},   # Void: 深靛蓝
    1: {'hue': 0.08, 'sat': 0.5, 'val': 0.5},   # Emergence: 暗青铜
    2: {'hue': 0.10, 'sat': 0.7, 'val': 0.8},   # Texture: 温暖金色
    3: {'hue': 0.03, 'sat': 0.9, 'val': 0.9},   # Intensify: 热烈红橙
    4: {'hue': 0.85, 'sat': 1.0, 'val': 1.0},   # Eruption: 刺目品红/白色过曝
    5: {'hue': 0.50, 'sat': 0.3, 'val': 0.6},   # Collapse: 数据马赛克色彩（中性灰）
    6: {'hue': 0.55, 'sat': 0.2, 'val': 0.15},  # Residue: 近黑色微光
}

# 缓存：原始顶点位置
_original_positions = None


def cache_original_positions(face_obj):
    """
    缓存面部原始顶点位置（首次调用时执行）

    Args:
        face_obj: 面部对象
    """
    global _original_positions

    if _original_positions is not None:
        return

    mesh = face_obj.data
    _original_positions = []
    for vert in mesh.vertices:
        _original_positions.append(vert.co.copy())

    print(f"[AV3RY-Deformer] 缓存了 {len(_original_positions)} 个原始顶点位置")


def apply_deformation(face_obj, params, frame):
    """
    根据音频参数对面部网格进行实时变形

    Args:
        face_obj: 面部对象
        params: 音频参数字典 (来自osc_receiver.get_params())
        frame: 当前帧号（用于时间变化）
    """
    global _original_positions

    if _original_positions is None:
        cache_original_positions(face_obj)

    mesh = face_obj.data

    # 提取参数
    rms = params.get('rms', 0)
    centroid = params.get('spectral_centroid', 0)
    flatness = params.get('spectral_flatness', 0)
    flux = params.get('spectral_flux', 0)
    zcr = params.get('zero_crossing_rate', 0)
    state = params.get('current_state', 0)

    # ═══════════════════════════════════════════════════
    # 1. 顶点位移（RMS → 位移幅度, 频谱质心 → 方向）
    # ═══════════════════════════════════════════════════

    # 位移强度（RMS越大，变形越剧烈）
    displacement_strength = rms * 0.15  # 最大位移0.15个单位

    # 变形方向因子：低频=向下融化(-1), 高频=向上尖锐化(+1)
    # 频谱质心范围大约 0-10000Hz，映射到 -1 到 1
    direction_factor = max(-1, min(1, (centroid - 2000) / 5000))

    # 时间因子（缓慢变化，防止闪烁）
    time = frame * 0.03

    if displacement_strength > 0.001 and len(mesh.vertices) == len(_original_positions):
        for i, vert in enumerate(mesh.vertices):
            orig = _original_positions[i]

            # 基于噪声的位移（每个顶点不同）
            noise_input = Vector((
                orig.x * 3 + time * 0.5,
                orig.y * 3 + time * 0.3,
                orig.z * 3 + time * 0.2
            ))
            noise_val = noise.noise(noise_input)

            # 计算位移
            # 向上/向下的方向偏移
            z_offset = direction_factor * displacement_strength * 0.5 * (orig.z - 0.5)

            # 径向位移（噪声驱动）
            dx = noise_val * displacement_strength * orig.x * 0.3
            dy = noise_val * displacement_strength * orig.y * 0.3
            dz = noise_val * displacement_strength * (orig.z - 0.5) * 0.3 + z_offset

            vert.co.x = orig.x + dx
            vert.co.y = orig.y + dy
            vert.co.z = orig.z + dz

        # 标记mesh需要更新
        mesh.update()


def update_materials(params):
    """
    根据音频参数更新材质

    Args:
        params: 音频参数字典
    """
    flatness = params.get('spectral_flatness', 0)
    zcr = params.get('zero_crossing_rate', 0)
    state = params.get('current_state', 0)

    # 获取材质
    mat_name = getattr(bpy.context.scene, 'av3ry_material', None)
    if not mat_name or mat_name not in bpy.data.materials:
        return

    mat = bpy.data.materials[mat_name]
    nodes = mat.node_tree.nodes

    # ═══════════════════════════════════════════════════
    # 蜡染强度（频谱平坦度 → 蜡染显现程度）
    # 纯音(flatness≈0)=无蜡染, 噪声(flatness≈1)=完全显现
    # ═══════════════════════════════════════════════════

    batik_node = nodes.get("batik_intensity")
    if batik_node:
        batik_node.outputs[0].default_value = flatness

    # ═══════════════════════════════════════════════════
    # 色相/饱和度偏移
    #   状态 → 整体色调
    #   过零率 → 饱和度微调
    # ═══════════════════════════════════════════════════

    hue_sat_node = nodes.get("hue_saturation")
    if hue_sat_node:
        state_color = STATE_COLORS.get(state, STATE_COLORS[2])

        # 色相（状态色调）
        hue_sat_node.inputs['Hue'].default_value = state_color['hue']

        # 饱和度（状态基础 + 过零率微调）
        zcr_normalized = min(1, zcr / 10000) if zcr > 0 else 0
        hue_sat_node.inputs['Saturation'].default_value = state_color['sat'] + zcr_normalized * 0.3

        # 明度（状态基础值）
        hue_sat_node.inputs['Value'].default_value = state_color['val']


def update_particles(params):
    """
    根据音频参数更新粒子系统

    Args:
        params: 音频参数字典
    """
    flux = params.get('spectral_flux', 0)
    rms = params.get('rms', 0)

    # 获取粒子发射器
    emitter_name = getattr(bpy.context.scene, 'av3ry_emitter', None)
    if not emitter_name or emitter_name not in bpy.data.objects:
        return

    emitter = bpy.data.objects[emitter_name]

    # 获取粒子设置
    if len(emitter.particle_systems) == 0:
        return

    ps_settings = emitter.particle_systems[0].settings

    # 频谱通量 → 粒子发射率
    # flux范围约0-1，映射到粒子数量50-500
    target_count = int(50 + flux * 450)
    target_count = max(50, min(500, target_count))

    # 注意: 直接修改count可能导致粒子重置
    # 改用速度来控制活跃度
    ps_settings.normal_factor = 0.1 + flux * 1.5      # 更多flux = 更快发射
    ps_settings.factor_random = 0.1 + rms * 0.8        # 更大RMS = 更随机

    # 更新涡旋力场强度
    vortex_name = getattr(bpy.context.scene, 'av3ry_vortex', None)
    if vortex_name and vortex_name in bpy.data.objects:
        vortex = bpy.data.objects[vortex_name]
        # 安静时缓慢旋转，活跃时快速
        vortex.field.strength = 1.0 + rms * 8.0
