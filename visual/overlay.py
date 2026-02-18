"""
AV3RY-布依 — 五重终止状态覆盖层

在3D场景中创建终止机制状态指示器。
使用发光材质(Emission shader)在暗色背景上清晰可见。

布局:
┌──────────────────────────────────────────────────┐
│ [I 归化 ●]                          [II 网络 ●] │
│                                                  │
│               [数字人面部占据中央]                 │
│                                                  │
│ [III 代码 ●]    [IV 设备 ●]     [V 审查 ●]      │
└──────────────────────────────────────────────────┘
"""

import bpy
import math

# 五重终止机制的定义
MECHANISMS = [
    {'id': 'I',   'name': '归化', 'pos': (-1.1, -2.5, 1.5)},    # 左上
    {'id': 'II',  'name': '网络', 'pos': (1.1, -2.5, 1.5)},     # 右上
    {'id': 'III', 'name': '代码', 'pos': (-1.1, -2.5, -0.5)},   # 左下
    {'id': 'IV',  'name': '设备', 'pos': (0.0, -2.5, -0.5)},    # 中下
    {'id': 'V',   'name': '审查', 'pos': (1.1, -2.5, -0.5)},    # 右下
]

# 存储指示器对象引用
_indicators = {}


def create_overlay():
    """
    创建五重终止状态的覆盖层指示器
    """
    global _indicators

    for mech in MECHANISMS:
        # ─────────────────────────────────────────
        # 创建状态指示器（小球体）
        # ─────────────────────────────────────────

        bpy.ops.mesh.primitive_uv_sphere_add(
            segments=16,
            ring_count=8,
            radius=0.04,
            location=mech['pos']
        )
        indicator = bpy.context.active_object
        indicator.name = f"AV3RY_Term_{mech['id']}_Dot"

        # 绿色发光材质
        mat = bpy.data.materials.new(f"Term_{mech['id']}_Material")
        mat.use_nodes = True
        nodes = mat.node_tree.nodes
        links = mat.node_tree.links
        nodes.clear()

        output = nodes.new('ShaderNodeOutputMaterial')
        emission = nodes.new('ShaderNodeEmission')

        output.location = (300, 0)
        emission.location = (0, 0)

        # 默认绿色
        emission.inputs['Color'].default_value = (0.0, 1.0, 0.0, 1.0)
        emission.inputs['Strength'].default_value = 5.0  # 强发光

        links.new(emission.outputs['Emission'], output.inputs['Surface'])

        indicator.data.materials.append(mat)
        indicator.name = f"AV3RY_Term_{mech['id']}_Dot"

        # ─────────────────────────────────────────
        # 创建标签文字
        # ─────────────────────────────────────────

        bpy.ops.object.text_add(
            location=(
                mech['pos'][0] + 0.08,
                mech['pos'][1],
                mech['pos'][2]
            )
        )
        text_obj = bpy.context.active_object
        text_obj.name = f"AV3RY_Term_{mech['id']}_Label"
        text_obj.data.body = f"{mech['id']} {mech['name']}"
        text_obj.data.size = 0.06
        text_obj.data.align_x = 'LEFT'

        # 让文字面向摄像机
        text_obj.rotation_euler = (math.radians(90), 0, 0)

        # 白色发光材质
        text_mat = bpy.data.materials.new(f"Term_{mech['id']}_TextMat")
        text_mat.use_nodes = True
        text_nodes = text_mat.node_tree.nodes
        text_links = text_mat.node_tree.links
        text_nodes.clear()

        text_output = text_nodes.new('ShaderNodeOutputMaterial')
        text_emission = text_nodes.new('ShaderNodeEmission')
        text_output.location = (300, 0)
        text_emission.location = (0, 0)
        text_emission.inputs['Color'].default_value = (0.8, 0.8, 0.8, 1.0)
        text_emission.inputs['Strength'].default_value = 2.0
        text_links.new(text_emission.outputs['Emission'], text_output.inputs['Surface'])

        text_obj.data.materials.append(text_mat)

        # 存储引用
        _indicators[mech['id']] = {
            'dot': indicator,
            'label': text_obj,
            'material': mat,
            'emission_node': emission,
        }

    # ─────────────────────────────────────────
    # 创建"CENSORED"覆盖文字（默认隐藏）
    # ─────────────────────────────────────────

    bpy.ops.object.text_add(location=(0, -2.0, 0.5))
    censored_text = bpy.context.active_object
    censored_text.name = "AV3RY_Censored_Text"
    censored_text.data.body = "CENSORED / 已审查"
    censored_text.data.size = 0.3
    censored_text.data.align_x = 'CENTER'
    censored_text.data.align_y = 'CENTER'
    censored_text.rotation_euler = (math.radians(90), 0, 0)
    censored_text.hide_render = True
    censored_text.hide_viewport = True

    # 红色发光材质
    censor_mat = bpy.data.materials.new("Censored_Material")
    censor_mat.use_nodes = True
    cn = censor_mat.node_tree.nodes
    cl = censor_mat.node_tree.links
    cn.clear()
    c_out = cn.new('ShaderNodeOutputMaterial')
    c_emit = cn.new('ShaderNodeEmission')
    c_out.location = (300, 0)
    c_emit.inputs['Color'].default_value = (1.0, 0.0, 0.0, 1.0)
    c_emit.inputs['Strength'].default_value = 10.0
    cl.new(c_emit.outputs['Emission'], c_out.inputs['Surface'])
    censored_text.data.materials.append(censor_mat)

    print("[AV3RY] 终止状态覆盖层创建完成")


def update_overlay(termination_status, termination_trigger):
    """
    更新终止状态指示器

    Args:
        termination_status: [1,1,1,1,1] (1=active/green, 0=triggered/red)
        termination_trigger: 0=无, 1-5=终止类型
    """
    mechanism_ids = ['I', 'II', 'III', 'IV', 'V']

    for i, mech_id in enumerate(mechanism_ids):
        if mech_id not in _indicators:
            continue

        indicator = _indicators[mech_id]
        is_active = termination_status[i] == 1

        emission_node = indicator['emission_node']

        if is_active:
            # 绿色 = 正常运行
            emission_node.inputs['Color'].default_value = (0.0, 1.0, 0.0, 1.0)
            emission_node.inputs['Strength'].default_value = 5.0
            indicator['dot'].scale = (1.0, 1.0, 1.0)
        else:
            # 红色 = 已触发
            emission_node.inputs['Color'].default_value = (1.0, 0.0, 0.0, 1.0)
            emission_node.inputs['Strength'].default_value = 15.0
            indicator['dot'].scale = (2.0, 2.0, 2.0)  # 放大

    # ─────────────────────────────────────────
    # 终止触发的特殊视觉效果
    # ─────────────────────────────────────────

    # V. 审查 — 显示CENSORED文字
    censored_obj = bpy.data.objects.get("AV3RY_Censored_Text")
    if censored_obj:
        if termination_trigger == 5:  # 审查
            censored_obj.hide_render = False
            censored_obj.hide_viewport = False
        else:
            censored_obj.hide_render = True
            censored_obj.hide_viewport = True
