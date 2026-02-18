"""
AV3RY-布依 — Glitch视觉效果

使用Blender的Compositor节点实现后处理效果:
  - 扫描线偏移（水平位移像素行）
  - RGB通道分离（红绿蓝通道水平偏移）
  - 像素化（降低局部分辨率）

效果强度由核心E（Glitch层）的参数控制。
"""

import bpy


def setup_compositor():
    """
    设置Compositor节点链实现Glitch效果

    使用Translate节点实现通道分离，
    使用Pixelate节点实现像素化。
    """

    scene = bpy.context.scene
    scene.use_nodes = True

    tree = scene.node_tree
    nodes = tree.nodes
    links = tree.links

    # 清除默认节点
    nodes.clear()

    # ═══════════════════════════════════════════════════
    # 渲染层输入
    # ═══════════════════════════════════════════════════

    render_layers = nodes.new('CompositorNodeRLayers')
    render_layers.location = (-600, 0)

    # ═══════════════════════════════════════════════════
    # RGB通道分离
    # ═══════════════════════════════════════════════════

    # 分离RGB通道
    separate_rgba = nodes.new('CompositorNodeSepRGBA')
    separate_rgba.location = (-300, 100)
    links.new(render_layers.outputs['Image'], separate_rgba.inputs['Image'])

    # 红色通道水平偏移
    translate_r = nodes.new('CompositorNodeTranslate')
    translate_r.location = (-100, 200)
    translate_r.name = "glitch_translate_r"
    translate_r.inputs['X'].default_value = 0  # 由OSC控制
    translate_r.inputs['Y'].default_value = 0
    links.new(separate_rgba.outputs['R'], translate_r.inputs['Image'])

    # 蓝色通道水平偏移（反方向）
    translate_b = nodes.new('CompositorNodeTranslate')
    translate_b.location = (-100, -100)
    translate_b.name = "glitch_translate_b"
    translate_b.inputs['X'].default_value = 0  # 由OSC控制
    translate_b.inputs['Y'].default_value = 0
    links.new(separate_rgba.outputs['B'], translate_b.inputs['Image'])

    # 重新合并通道
    combine_rgba = nodes.new('CompositorNodeCombRGBA')
    combine_rgba.location = (100, 100)
    links.new(translate_r.outputs['Image'], combine_rgba.inputs['R'])
    links.new(separate_rgba.outputs['G'], combine_rgba.inputs['G'])  # 绿色不偏移
    links.new(translate_b.outputs['Image'], combine_rgba.inputs['B'])
    links.new(separate_rgba.outputs['A'], combine_rgba.inputs['A'])

    # ═══════════════════════════════════════════════════
    # 像素化效果（使用Scale缩小再放大）
    # ═══════════════════════════════════════════════════

    # 缩小
    scale_down = nodes.new('CompositorNodeScale')
    scale_down.location = (300, 100)
    scale_down.space = 'RELATIVE'
    scale_down.name = "glitch_scale_down"
    scale_down.inputs['X'].default_value = 1.0  # 1.0 = 无像素化, 0.1 = 强像素化
    scale_down.inputs['Y'].default_value = 1.0
    links.new(combine_rgba.outputs['Image'], scale_down.inputs['Image'])

    # 放大回原始尺寸
    scale_up = nodes.new('CompositorNodeScale')
    scale_up.location = (500, 100)
    scale_up.space = 'RELATIVE'
    scale_up.name = "glitch_scale_up"
    scale_up.inputs['X'].default_value = 1.0
    scale_up.inputs['Y'].default_value = 1.0
    links.new(scale_down.outputs['Image'], scale_up.inputs['Image'])

    # ═══════════════════════════════════════════════════
    # 混合（干湿混合）
    # ═══════════════════════════════════════════════════

    mix = nodes.new('CompositorNodeMixRGB')
    mix.location = (700, 0)
    mix.name = "glitch_mix"
    mix.inputs['Fac'].default_value = 0.0  # 0=完全干信号, 1=完全glitch
    links.new(render_layers.outputs['Image'], mix.inputs[1])  # 干信号
    links.new(scale_up.outputs['Image'], mix.inputs[2])       # 湿信号（glitch）

    # ═══════════════════════════════════════════════════
    # 输出
    # ═══════════════════════════════════════════════════

    composite = nodes.new('CompositorNodeComposite')
    composite.location = (900, 0)
    links.new(mix.outputs['Image'], composite.inputs['Image'])

    # Viewer节点（用于viewport预览）
    viewer = nodes.new('CompositorNodeViewer')
    viewer.location = (900, -200)
    links.new(mix.outputs['Image'], viewer.inputs['Image'])

    print("[AV3RY] Compositor Glitch效果设置完成")


def update_glitch(intensity):
    """
    更新Glitch效果强度

    Args:
        intensity: 效果强度 (0-1)
    """
    scene = bpy.context.scene
    if not scene.use_nodes:
        return

    tree = scene.node_tree
    nodes = tree.nodes

    # 获取各节点
    translate_r = nodes.get("glitch_translate_r")
    translate_b = nodes.get("glitch_translate_b")
    scale_down = nodes.get("glitch_scale_down")
    scale_up = nodes.get("glitch_scale_up")
    mix = nodes.get("glitch_mix")

    if not all([translate_r, translate_b, scale_down, scale_up, mix]):
        return

    # ═══════════════════════════════════════════════════
    # 根据强度调整各效果参数
    # ═══════════════════════════════════════════════════

    # RGB通道分离量（intensity=0时为0像素，intensity=1时为30像素）
    channel_offset = intensity * 30.0
    translate_r.inputs['X'].default_value = channel_offset
    translate_b.inputs['X'].default_value = -channel_offset

    # 像素化程度（intensity=0时scale=1.0即无像素化, intensity=1时scale=0.15即强像素化）
    pixel_scale = max(0.15, 1.0 - intensity * 0.85)
    scale_down.inputs['X'].default_value = pixel_scale
    scale_down.inputs['Y'].default_value = pixel_scale
    # 放大回原始尺寸
    if pixel_scale > 0:
        scale_up.inputs['X'].default_value = 1.0 / pixel_scale
        scale_up.inputs['Y'].default_value = 1.0 / pixel_scale

    # 干湿混合
    mix.inputs['Fac'].default_value = intensity
