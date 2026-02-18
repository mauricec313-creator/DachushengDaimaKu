"""
AV3RY-布依 — 材质和着色器节点设置

所有材质使用 Shader Nodes 程序化构建，不使用外部图像纹理。

皮肤: 温暖青铜/暗金色，高Specular光泽塑料感，轻微SSS
蜡染纹理层: Voronoi + Noise 裂纹状图案，深靛蓝色
颜色偏移: 由OSC参数实时调制
"""

import bpy


def setup_materials(face_obj):
    """
    为面部对象设置程序化材质

    Args:
        face_obj: Blender面部对象
    """

    # ═══════════════════════════════════════════════════
    # 创建主材质
    # ═══════════════════════════════════════════════════

    mat = bpy.data.materials.new("AV3RY_Skin")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links

    # 清除默认节点
    nodes.clear()

    # ═══════════════════════════════════════════════════
    # 节点布局
    # ═══════════════════════════════════════════════════

    # --- 输出节点 ---
    output = nodes.new('ShaderNodeOutputMaterial')
    output.location = (1200, 0)

    # --- 主Principled BSDF ---
    principled = nodes.new('ShaderNodeBsdfPrincipled')
    principled.location = (900, 0)
    principled.inputs['Metallic'].default_value = 0.15
    principled.inputs['Roughness'].default_value = 0.35   # 光泽塑料感
    # SSS（皮肤通透感）
    if 'Subsurface Weight' in principled.inputs:
        # Blender 4.x
        principled.inputs['Subsurface Weight'].default_value = 0.15
    elif 'Subsurface' in principled.inputs:
        # Blender 3.x
        principled.inputs['Subsurface'].default_value = 0.15

    links.new(principled.outputs['BSDF'], output.inputs['Surface'])

    # --- 基础皮肤色 (温暖青铜/暗金色) ---
    skin_color = nodes.new('ShaderNodeRGB')
    skin_color.location = (0, 200)
    skin_color.outputs[0].default_value = (0.55, 0.38, 0.22, 1.0)  # 温暖青铜色
    skin_color.label = "皮肤基础色"

    # --- 蜡染纹理色 (深靛蓝) ---
    batik_color = nodes.new('ShaderNodeRGB')
    batik_color.location = (0, 0)
    batik_color.outputs[0].default_value = (0.05, 0.08, 0.25, 1.0)  # 深靛蓝
    batik_color.label = "蜡染色"

    # ═══════════════════════════════════════════════════
    # 蜡染裂纹图案生成
    # ═══════════════════════════════════════════════════

    # --- 纹理坐标 ---
    tex_coord = nodes.new('ShaderNodeTexCoord')
    tex_coord.location = (-800, 100)

    # --- Voronoi Texture (裂纹骨架) ---
    voronoi = nodes.new('ShaderNodeTexVoronoi')
    voronoi.location = (-500, 200)
    voronoi.inputs['Scale'].default_value = 8.0
    if hasattr(voronoi, 'feature'):
        voronoi.feature = 'DISTANCE_TO_EDGE'  # 裂纹边缘
    elif 'Feature' in voronoi.inputs:
        pass  # 版本兼容

    links.new(tex_coord.outputs['Object'], voronoi.inputs['Vector'])

    # --- Noise Texture (有机扰动) ---
    noise_tex = nodes.new('ShaderNodeTexNoise')
    noise_tex.location = (-500, -50)
    noise_tex.inputs['Scale'].default_value = 12.0
    noise_tex.inputs['Detail'].default_value = 8.0
    noise_tex.inputs['Roughness'].default_value = 0.7

    links.new(tex_coord.outputs['Object'], noise_tex.inputs['Vector'])

    # --- 混合Voronoi和Noise产生裂纹图案 ---
    mix_pattern = nodes.new('ShaderNodeMath')
    mix_pattern.location = (-200, 100)
    mix_pattern.operation = 'MULTIPLY'

    links.new(voronoi.outputs['Distance'], mix_pattern.inputs[0])
    links.new(noise_tex.outputs['Fac'], mix_pattern.inputs[1])

    # --- 阈值化（让裂纹更清晰）---
    threshold = nodes.new('ShaderNodeMath')
    threshold.location = (-50, 100)
    threshold.operation = 'LESS_THAN'
    threshold.inputs[1].default_value = 0.15  # 阈值

    links.new(mix_pattern.outputs[0], threshold.inputs[0])

    # ═══════════════════════════════════════════════════
    # 蜡染混合因子（由OSC参数控制）
    #
    # 使用Value节点作为OSC控制点
    # 频谱平坦度 → 蜡染显现程度
    # ═══════════════════════════════════════════════════

    # 蜡染混合强度（OSC控制点）
    batik_mix_value = nodes.new('ShaderNodeValue')
    batik_mix_value.location = (100, -100)
    batik_mix_value.outputs[0].default_value = 0.3  # 默认30%显现
    batik_mix_value.label = "蜡染强度_OSC"
    batik_mix_value.name = "batik_intensity"  # 用于OSC查找

    # 蜡染图案 × 混合强度
    batik_factor = nodes.new('ShaderNodeMath')
    batik_factor.location = (250, 50)
    batik_factor.operation = 'MULTIPLY'

    links.new(threshold.outputs[0], batik_factor.inputs[0])
    links.new(batik_mix_value.outputs[0], batik_factor.inputs[1])

    # --- Mix皮肤色和蜡染色 ---
    color_mix = nodes.new('ShaderNodeMix')
    color_mix.location = (450, 150)
    color_mix.data_type = 'RGBA'

    links.new(batik_factor.outputs[0], color_mix.inputs['Factor'])
    links.new(skin_color.outputs[0], color_mix.inputs[6])   # Color A (皮肤)
    links.new(batik_color.outputs[0], color_mix.inputs[7])   # Color B (蜡染)

    # ═══════════════════════════════════════════════════
    # 色相/饱和度偏移（由OSC参数实时调制）
    # ═══════════════════════════════════════════════════

    hue_sat = nodes.new('ShaderNodeHueSaturation')
    hue_sat.location = (650, 150)
    hue_sat.inputs['Hue'].default_value = 0.5        # 中性（0.5=不偏移）
    hue_sat.inputs['Saturation'].default_value = 1.0
    hue_sat.inputs['Value'].default_value = 1.0
    hue_sat.name = "hue_saturation"  # 用于OSC查找

    links.new(color_mix.outputs[2], hue_sat.inputs['Color'])

    # --- 连接到Principled BSDF ---
    links.new(hue_sat.outputs['Color'], principled.inputs['Base Color'])

    # ═══════════════════════════════════════════════════
    # 法线贴图增加表面细节
    # ═══════════════════════════════════════════════════

    bump = nodes.new('ShaderNodeBump')
    bump.location = (650, -150)
    bump.inputs['Strength'].default_value = 0.3

    # 用噪声纹理作为bump
    bump_noise = nodes.new('ShaderNodeTexNoise')
    bump_noise.location = (400, -200)
    bump_noise.inputs['Scale'].default_value = 20.0
    bump_noise.inputs['Detail'].default_value = 10.0

    links.new(tex_coord.outputs['Object'], bump_noise.inputs['Vector'])
    links.new(bump_noise.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], principled.inputs['Normal'])

    # ═══════════════════════════════════════════════════
    # 应用材质到面部和颈肩
    # ═══════════════════════════════════════════════════

    face_obj.data.materials.append(mat)

    # 为颈部和肩部也应用相同材质
    for child in face_obj.children:
        if child.name.startswith("AV3RY_Neck") or child.name.startswith("AV3RY_Shoulders"):
            child.data.materials.append(mat)

    # 存储材质名称（供其他模块访问）
    bpy.types.Scene.av3ry_material = bpy.props.StringProperty()
    bpy.context.scene.av3ry_material = mat.name

    print(f"[AV3RY] 材质设置完成 — 材质: {mat.name}")
