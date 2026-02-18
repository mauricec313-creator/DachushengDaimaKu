"""
AV3RY-布依 — 粒子系统

抽象银饰元素：小型几何体（八面体/十二面体）环绕头部漂浮。
粒子行为由音频参数控制。

性能控制: M4 Mac mini上粒子数量限制在500以内。
"""

import bpy
import math


def create_particle_system(face_obj):
    """
    创建环绕头部的银色金属粒子系统

    Args:
        face_obj: 面部对象（粒子发射源在其周围）
    """

    # ═══════════════════════════════════════════════════
    # 1. 创建粒子发射源（不可见的球体）
    # ═══════════════════════════════════════════════════

    bpy.ops.mesh.primitive_ico_sphere_add(
        subdivisions=2,
        radius=1.5,  # 比头部略大
        location=(0, 0, 0.5)  # 与头部同心
    )
    emitter = bpy.context.active_object
    emitter.name = "AV3RY_Particle_Emitter"

    # 隐藏发射源（不渲染）
    emitter.hide_render = True
    emitter.display_type = 'WIRE'

    # ═══════════════════════════════════════════════════
    # 2. 创建粒子实例对象（小型八面体）
    # ═══════════════════════════════════════════════════

    # 创建粒子形状集合
    particle_collection = bpy.data.collections.new("ParticleShapes")
    bpy.context.scene.collection.children.link(particle_collection)

    # 八面体粒子
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=4,
        ring_count=3,
        radius=0.03,
        location=(100, 0, 0)  # 放到很远的位置（不可见）
    )
    particle_shape = bpy.context.active_object
    particle_shape.name = "AV3RY_Particle_Shape"

    # 银色金属材质
    silver_mat = bpy.data.materials.new("Silver_Metal")
    silver_mat.use_nodes = True
    nodes = silver_mat.node_tree.nodes
    nodes.clear()

    output = nodes.new('ShaderNodeOutputMaterial')
    principled = nodes.new('ShaderNodeBsdfPrincipled')
    output.location = (400, 0)
    principled.location = (0, 0)

    principled.inputs['Base Color'].default_value = (0.85, 0.87, 0.9, 1.0)  # 银白色
    principled.inputs['Metallic'].default_value = 1.0      # 完全金属
    principled.inputs['Roughness'].default_value = 0.15     # 高反射
    # 添加微弱自发光（确保在暗处可见）
    if 'Emission Color' in principled.inputs:
        principled.inputs['Emission Color'].default_value = (0.3, 0.35, 0.5, 1.0)
        if 'Emission Strength' in principled.inputs:
            principled.inputs['Emission Strength'].default_value = 0.1

    silver_mat.node_tree.links.new(principled.outputs['BSDF'], output.inputs['Surface'])
    particle_shape.data.materials.append(silver_mat)

    # 将粒子形状移入集合
    bpy.context.scene.collection.objects.unlink(particle_shape)
    particle_collection.objects.link(particle_shape)

    # 隐藏集合中的对象（不直接渲染，只作为粒子实例）
    particle_shape.hide_render = True

    # ═══════════════════════════════════════════════════
    # 3. 设置粒子系统
    # ═══════════════════════════════════════════════════

    # 添加粒子系统到发射器
    emitter.modifiers.new("AV3RY_Particles", 'PARTICLE_SYSTEM')
    ps = emitter.particle_systems[0]
    settings = ps.settings

    settings.name = "AV3RY_ParticleSettings"

    # 基础参数
    settings.count = 200          # 初始粒子数（500以内，由OSC动态控制）
    settings.frame_start = 1
    settings.frame_end = 250000   # 很大的值，持续发射
    settings.lifetime = 300       # 粒子存活帧数（10秒@30fps）

    # 发射参数
    settings.emit_from = 'FACE'
    settings.use_emit_random = True
    settings.normal_factor = 0.2     # 沿法线发射（向外扩散）
    settings.tangent_factor = 0.5    # 沿切线发射（环绕运动）
    settings.factor_random = 0.3     # 随机速度

    # 物理参数
    settings.physics_type = 'NEWTON'
    settings.mass = 0.1
    settings.use_multiply_size_mass = True

    # 重力影响（低重力，让粒子悬浮）
    settings.effector_weights.gravity = 0.05

    # 大小
    settings.particle_size = 1.0
    settings.size_random = 0.5  # 大小随机性

    # 渲染方式：使用集合中的对象作为实例
    settings.render_type = 'COLLECTION'
    settings.instance_collection = particle_collection
    settings.use_collection_pick_random = True
    settings.use_rotation_instance = True

    # 显示方式
    settings.display_method = 'RENDER'
    settings.display_size = 0.03

    # ═══════════════════════════════════════════════════
    # 4. 添加力场（让粒子环绕头部）
    # ═══════════════════════════════════════════════════

    # 涡旋力场（产生环绕运动）
    bpy.ops.object.effector_add(type='VORTEX', location=(0, 0, 0.5))
    vortex = bpy.context.active_object
    vortex.name = "AV3RY_Vortex"
    vortex.field.strength = 2.0
    vortex.field.flow = 0.5

    # 吸引力场（防止粒子飞太远）
    bpy.ops.object.effector_add(type='FORCE', location=(0, 0, 0.5))
    attractor = bpy.context.active_object
    attractor.name = "AV3RY_Attractor"
    attractor.field.strength = -3.0  # 负值 = 吸引
    attractor.field.falloff_type = 'SPHERE'
    attractor.field.distance_min = 0.5
    attractor.field.distance_max = 3.0

    # ═══════════════════════════════════════════════════
    # 5. 存储引用供其他模块访问
    # ═══════════════════════════════════════════════════

    bpy.types.Scene.av3ry_emitter = bpy.props.StringProperty()
    bpy.context.scene.av3ry_emitter = emitter.name

    bpy.types.Scene.av3ry_vortex = bpy.props.StringProperty()
    bpy.context.scene.av3ry_vortex = vortex.name

    print("[AV3RY] 粒子系统创建完成 — 最大粒子数: 500")
