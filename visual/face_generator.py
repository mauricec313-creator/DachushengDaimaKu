"""
AV3RY-布依 — 程序化数字人面部生成

从UV Sphere开始，通过程序化顶点位移生成
"接近人脸但不是人脸"的超现实形态。

使用数学函数（正弦波、噪声、分形）位移顶点，
大致形成眼窝、鼻梁、嘴唇的暗示，但比例和位置有意偏离真实人脸。
"""

import bpy
import bmesh
import math
import random
from mathutils import Vector, noise


def create_face():
    """
    创建程序化数字人面部网格

    Returns:
        bpy.types.Object: 面部对象
    """

    # ═══════════════════════════════════════════════════
    # 1. 创建基础球体
    # ═══════════════════════════════════════════════════

    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=64,
        ring_count=64,
        radius=1.0,
        location=(0, 0, 0.5)  # 略微抬高，让颈部在下方
    )

    face_obj = bpy.context.active_object
    face_obj.name = "AV3RY_Face"

    # ═══════════════════════════════════════════════════
    # 2. 程序化顶点位移 — 雕塑超现实面部
    # ═══════════════════════════════════════════════════

    bm = bmesh.new()
    bm.from_mesh(face_obj.data)

    for vert in bm.verts:
        pos = vert.co.copy()
        x, y, z = pos.x, pos.y, pos.z

        # 原始球面坐标（相对于中心(0,0,0.5)）
        rel_z = z - 0.5
        r = math.sqrt(x * x + y * y + rel_z * rel_z) + 0.001
        theta = math.acos(max(-1, min(1, rel_z / r)))  # 极角
        phi = math.atan2(y, x)  # 方位角

        # ─────────────────────────────────────────
        # 基础面部形状：椭球化
        # 让球体变成略扁的椭球（宽脸）
        # ─────────────────────────────────────────
        scale_x = 0.85  # 水平方向略窄
        scale_y = 0.7   # 前后方向更窄（扁脸）
        scale_z = 1.1   # 垂直方向略高

        # ─────────────────────────────────────────
        # 眼窝：两个对称的凹陷
        # 位置在正面偏上，左右各一个
        # ─────────────────────────────────────────
        eye_depth = 0
        for eye_x in [-0.32, 0.35]:  # 有意不对称
            eye_z = 0.62  # 眼睛高度
            # 到眼窝中心的距离
            dist_to_eye = math.sqrt((x - eye_x) ** 2 + (y + 0.7) ** 2 + (z - eye_z) ** 2)
            if dist_to_eye < 0.25:
                # 越靠近中心，凹陷越深
                eye_factor = 1 - (dist_to_eye / 0.25)
                eye_depth -= 0.12 * eye_factor ** 2

        # ─────────────────────────────────────────
        # 鼻梁暗示：正面中央的突出
        # ─────────────────────────────────────────
        nose_prominence = 0
        nose_dist = math.sqrt(x ** 2 + (z - 0.45) ** 2)
        if y < -0.5 and nose_dist < 0.15:
            nose_factor = 1 - (nose_dist / 0.15)
            nose_prominence = 0.08 * nose_factor ** 1.5

        # ─────────────────────────────────────────
        # 嘴唇暗示：正面下方的水平裂隙
        # ─────────────────────────────────────────
        mouth_depth = 0
        if y < -0.6 and abs(x) < 0.2 and abs(z - 0.3) < 0.05:
            mouth_factor = 1 - (abs(z - 0.3) / 0.05)
            mouth_depth = -0.03 * mouth_factor

        # ─────────────────────────────────────────
        # 噪声扰动：让表面不完全规则
        # 使用Blender内置的噪声函数
        # ─────────────────────────────────────────
        noise_scale = 3.0
        noise_val = noise.noise(Vector((x * noise_scale, y * noise_scale, z * noise_scale)))
        noise_displacement = noise_val * 0.04

        # ─────────────────────────────────────────
        # 颧骨暗示：两侧的轻微突出
        # ─────────────────────────────────────────
        cheek = 0
        for cheek_x in [-0.5, 0.48]:
            cheek_dist = math.sqrt((x - cheek_x) ** 2 + (y + 0.5) ** 2 + (z - 0.48) ** 2)
            if cheek_dist < 0.2:
                cheek_factor = 1 - (cheek_dist / 0.2)
                cheek += 0.05 * cheek_factor ** 2

        # ─────────────────────────────────────────
        # 下巴：底部的延伸
        # ─────────────────────────────────────────
        chin = 0
        if z < 0.2 and y < -0.3:
            chin_dist = math.sqrt(x ** 2 + (z - 0.1) ** 2)
            if chin_dist < 0.3:
                chin_factor = 1 - (chin_dist / 0.3)
                chin = -0.1 * chin_factor  # 向下延伸

        # ─────────────────────────────────────────
        # 组合所有位移
        # ─────────────────────────────────────────
        # 法线方向（简化为径向方向）
        nx = x / r if r > 0 else 0
        ny = y / r if r > 0 else 0
        nz = (z - 0.5) / r if r > 0 else 0

        total_displacement = eye_depth + nose_prominence + mouth_depth + noise_displacement + cheek + chin

        vert.co.x = x * scale_x + nx * total_displacement
        vert.co.y = y * scale_y + ny * total_displacement - nose_prominence * 0.5
        vert.co.z = z * scale_z + nz * total_displacement + chin

    bm.to_mesh(face_obj.data)
    bm.free()

    # ═══════════════════════════════════════════════════
    # 3. 添加眼球
    # ═══════════════════════════════════════════════════

    for i, eye_x in enumerate([-0.28, 0.30]):
        bpy.ops.mesh.primitive_uv_sphere_add(
            segments=16,
            ring_count=16,
            radius=0.08,
            location=(eye_x, -0.65, 0.62)
        )
        eye = bpy.context.active_object
        eye.name = f"AV3RY_Eye_{i}"

        # 黑色高反射率材质
        eye_mat = bpy.data.materials.new(f"Eye_Material_{i}")
        eye_mat.use_nodes = True
        nodes = eye_mat.node_tree.nodes
        nodes.clear()

        output = nodes.new('ShaderNodeOutputMaterial')
        principled = nodes.new('ShaderNodeBsdfPrincipled')

        principled.inputs['Base Color'].default_value = (0.01, 0.01, 0.01, 1)  # 近黑色
        principled.inputs['Metallic'].default_value = 0.9
        principled.inputs['Roughness'].default_value = 0.05  # 高反射

        eye_mat.node_tree.links.new(principled.outputs['BSDF'], output.inputs['Surface'])
        eye.data.materials.append(eye_mat)

        # 设为面部的子物体
        eye.parent = face_obj

    # ═══════════════════════════════════════════════════
    # 4. 添加颈部/肩部（抽象几何体）
    # ═══════════════════════════════════════════════════

    # 颈部：一个略细的圆柱
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=32,
        radius=0.25,
        depth=0.8,
        location=(0, 0, -0.2)
    )
    neck = bpy.context.active_object
    neck.name = "AV3RY_Neck"
    neck.parent = face_obj

    # 肩部暗示：一个扁平的椭球
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=32,
        ring_count=16,
        radius=0.5,
        location=(0, 0, -0.6)
    )
    shoulders = bpy.context.active_object
    shoulders.name = "AV3RY_Shoulders"
    shoulders.scale = (1.8, 0.6, 0.3)  # 宽扁的肩部形状
    shoulders.parent = face_obj

    # ═══════════════════════════════════════════════════
    # 5. 平滑着色
    # ═══════════════════════════════════════════════════

    for obj in [face_obj, neck, shoulders]:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.shade_smooth()
        obj.select_set(False)

    # 添加Subdivision Surface修改器到面部（增加平滑度）
    subsurf = face_obj.modifiers.new("Subdivision", 'SUBSURF')
    subsurf.levels = 2          # 视口细分级别
    subsurf.render_levels = 2   # 渲染细分级别

    # 存储面部对象到全局（供其他模块访问）
    bpy.types.Scene.av3ry_face = bpy.props.StringProperty()
    bpy.context.scene.av3ry_face = face_obj.name

    print(f"[AV3RY] 面部生成完成 — 顶点数: {len(face_obj.data.vertices)}")

    return face_obj
