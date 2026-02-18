"""
AV3RY-布依 — Blender 主启动脚本

加载所有视觉子模块，初始化场景，设置渲染引擎，
启动OSC接收线程，注册帧更新回调。

运行方式: blender --python visual/main.py
"""

import bpy
import sys
import os

# 将项目根目录添加到Python路径
project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if project_root not in sys.path:
    sys.path.insert(0, project_root)

visual_dir = os.path.dirname(os.path.abspath(__file__))
if visual_dir not in sys.path:
    sys.path.insert(0, visual_dir)

# ═══════════════════════════════════════════════════
# 导入子模块
# ═══════════════════════════════════════════════════

import importlib

# 逐个导入子模块（确保顺序正确）
import face_generator
import materials
import particles
import osc_receiver
import deformer
import overlay
import glitch_shader
import animation_loop


def setup_scene():
    """
    初始化Blender场景:
    1. 清除默认场景
    2. 设置渲染引擎和分辨率
    3. 设置摄像机
    4. 设置光照
    5. 设置世界背景
    """

    # ═══════════════════════════════════════════════════
    # 1. 清除默认场景
    # ═══════════════════════════════════════════════════

    bpy.ops.wm.read_homefile(use_empty=True)

    # 删除所有默认对象
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)

    # ═══════════════════════════════════════════════════
    # 2. 设置渲染引擎 — EEVEE
    # ═══════════════════════════════════════════════════

    scene = bpy.context.scene

    # Blender 4.x 使用 'BLENDER_EEVEE_NEXT'，3.x 使用 'BLENDER_EEVEE'
    try:
        scene.render.engine = 'BLENDER_EEVEE_NEXT'
    except TypeError:
        scene.render.engine = 'BLENDER_EEVEE'

    # 分辨率
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100

    # 帧率
    scene.render.fps = 30

    # EEVEE 设置
    eevee = scene.eevee if hasattr(scene, 'eevee') else None
    if eevee:
        # 启用屏幕空间反射（增加金属质感）
        if hasattr(eevee, 'use_ssr'):
            eevee.use_ssr = True
        # 启用bloom效果（发光元素会泛光）
        if hasattr(eevee, 'use_bloom'):
            eevee.use_bloom = True
            eevee.bloom_threshold = 0.8
            eevee.bloom_intensity = 0.3

    # ═══════════════════════════════════════════════════
    # 3. 设置世界背景 — 深黑色
    # ═══════════════════════════════════════════════════

    world = bpy.data.worlds.new("AV3RY_World")
    scene.world = world
    world.use_nodes = True
    bg_node = world.node_tree.nodes.get("Background")
    if bg_node:
        bg_node.inputs['Color'].default_value = (0.01, 0.01, 0.015, 1.0)  # 近黑色，略偏蓝
        bg_node.inputs['Strength'].default_value = 1.0

    # ═══════════════════════════════════════════════════
    # 4. 设置摄像机 — 固定正面特写
    # ═══════════════════════════════════════════════════

    cam_data = bpy.data.cameras.new("AV3RY_Camera")
    cam_data.lens = 85  # 85mm镜头，适合人像特写
    cam_data.clip_start = 0.1
    cam_data.clip_end = 100

    cam_obj = bpy.data.objects.new("AV3RY_Camera", cam_data)
    scene.collection.objects.link(cam_obj)

    # 摄像机位置：正面特写
    cam_obj.location = (0, -3.0, 0.3)
    cam_obj.rotation_euler = (1.5708, 0, 0)  # 90度看向前方

    scene.camera = cam_obj

    # ═══════════════════════════════════════════════════
    # 5. 设置光照
    # ═══════════════════════════════════════════════════

    # 主光源 — 从上方偏前照射
    key_light_data = bpy.data.lights.new("Key_Light", 'AREA')
    key_light_data.energy = 50
    key_light_data.color = (0.95, 0.9, 0.85)  # 暖白色
    key_light_data.size = 2
    key_light = bpy.data.objects.new("Key_Light", key_light_data)
    scene.collection.objects.link(key_light)
    key_light.location = (1.5, -2, 2.5)
    key_light.rotation_euler = (0.8, 0.2, -0.3)

    # 补光 — 从侧面，冷色
    fill_light_data = bpy.data.lights.new("Fill_Light", 'AREA')
    fill_light_data.energy = 20
    fill_light_data.color = (0.7, 0.8, 1.0)  # 冷蓝色
    fill_light_data.size = 3
    fill_light = bpy.data.objects.new("Fill_Light", fill_light_data)
    scene.collection.objects.link(fill_light)
    fill_light.location = (-2, -1.5, 1)
    fill_light.rotation_euler = (0.5, -0.3, 0.2)

    # 轮廓光 — 从后方
    rim_light_data = bpy.data.lights.new("Rim_Light", 'POINT')
    rim_light_data.energy = 30
    rim_light_data.color = (0.6, 0.7, 1.0)  # 蓝色
    rim_light = bpy.data.objects.new("Rim_Light", rim_light_data)
    scene.collection.objects.link(rim_light)
    rim_light.location = (0, 2, 1.5)

    print("[AV3RY] 场景设置完成")


def main():
    """主启动流程"""

    print("\n╔══════════════════════════════════════╗")
    print("║    AV3RY-布依 | Blender 视觉引擎     ║")
    print("╚══════════════════════════════════════╝\n")

    # 1. 初始化场景
    print("[AV3RY] 正在初始化场景...")
    setup_scene()

    # 2. 生成数字人面部
    print("[AV3RY] 正在生成数字人面部...")
    face_obj = face_generator.create_face()

    # 3. 设置材质
    print("[AV3RY] 正在设置材质...")
    materials.setup_materials(face_obj)

    # 4. 创建粒子系统
    print("[AV3RY] 正在创建粒子系统...")
    particles.create_particle_system(face_obj)

    # 5. 设置glitch着色器（compositor）
    print("[AV3RY] 正在设置Glitch着色器...")
    glitch_shader.setup_compositor()

    # 6. 创建五重终止状态显示
    print("[AV3RY] 正在创建终止状态覆盖层...")
    overlay.create_overlay()

    # 7. 启动OSC接收线程
    print("[AV3RY] 正在启动OSC通信...")
    osc_receiver.start_osc()

    # 8. 注册帧更新回调
    print("[AV3RY] 正在注册动画回调...")
    animation_loop.register_callback()

    # 9. 进入渲染预览模式
    print("[AV3RY] 正在进入渲染预览模式...")
    for area in bpy.context.screen.areas:
        if area.type == 'VIEW_3D':
            for space in area.spaces:
                if space.type == 'VIEW_3D':
                    space.shading.type = 'MATERIAL'
            break

    # 10. 发送就绪消息
    osc_receiver.send_ready()

    print("\n=== AV3RY-布依 Blender 视觉引擎已就绪 ===\n")


# 启动
if __name__ == "__main__":
    main()
