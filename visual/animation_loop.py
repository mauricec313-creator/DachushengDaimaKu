"""
AV3RY-布依 — 主动画帧回调

使用 bpy.app.handlers.frame_change_post 注册帧更新回调。
每帧执行:
  1. 从OSC接收器获取最新参数
  2. 应用面部变形
  3. 更新材质
  4. 更新粒子系统
  5. 更新Glitch效果
  6. 更新终止状态覆盖层
"""

import bpy
import osc_receiver
import deformer
import glitch_shader
import overlay


# 帧计数器（用于降频处理）
_frame_count = 0


def _on_frame_change(scene, depsgraph=None):
    """
    帧更新回调函数

    在Blender的每一帧渲染时调用。
    对性能敏感的操作（如顶点变形）可能需要降频处理。
    """
    global _frame_count
    _frame_count += 1

    # 获取最新的音频参数
    params = osc_receiver.get_params()
    termination_status = osc_receiver.get_termination_status()
    termination_trigger = osc_receiver.get_termination_trigger()

    # 获取面部对象
    face_name = getattr(scene, 'av3ry_face', None)
    if not face_name or face_name not in bpy.data.objects:
        return

    face_obj = bpy.data.objects[face_name]

    # ═══════════════════════════════════════════════════
    # 1. 面部变形（每2帧执行一次，降低CPU开销）
    # ═══════════════════════════════════════════════════

    if _frame_count % 2 == 0:
        try:
            deformer.apply_deformation(face_obj, params, _frame_count)
        except Exception as e:
            # 变形失败不应该中断整个系统
            if _frame_count % 100 == 0:  # 每100帧报一次错
                print(f"[AV3RY-AnimLoop] 变形错误: {e}")

    # ═══════════════════════════════════════════════════
    # 2. 更新材质（每3帧一次）
    # ═══════════════════════════════════════════════════

    if _frame_count % 3 == 0:
        try:
            deformer.update_materials(params)
        except Exception as e:
            if _frame_count % 100 == 0:
                print(f"[AV3RY-AnimLoop] 材质更新错误: {e}")

    # ═══════════════════════════════════════════════════
    # 3. 更新粒子系统（每5帧一次）
    # ═══════════════════════════════════════════════════

    if _frame_count % 5 == 0:
        try:
            deformer.update_particles(params)
        except Exception as e:
            if _frame_count % 100 == 0:
                print(f"[AV3RY-AnimLoop] 粒子更新错误: {e}")

    # ═══════════════════════════════════════════════════
    # 4. 更新Glitch效果
    # ═══════════════════════════════════════════════════

    if _frame_count % 3 == 0:
        try:
            core_e_intensity = params.get('core_e_intensity', 0)
            glitch_shader.update_glitch(core_e_intensity)
        except Exception as e:
            if _frame_count % 100 == 0:
                print(f"[AV3RY-AnimLoop] Glitch更新错误: {e}")

    # ═══════════════════════════════════════════════════
    # 5. 更新终止状态覆盖层（每10帧一次）
    # ═══════════════════════════════════════════════════

    if _frame_count % 10 == 0:
        try:
            overlay.update_overlay(termination_status, termination_trigger)
        except Exception as e:
            if _frame_count % 100 == 0:
                print(f"[AV3RY-AnimLoop] 覆盖层更新错误: {e}")

    # ═══════════════════════════════════════════════════
    # 推进Blender内部帧（让粒子系统等动画持续运行）
    # ═══════════════════════════════════════════════════

    # 注意：在渲染预览模式下，Blender的帧会自动推进
    # 这里不需要手动推进，避免无限递归


def register_callback():
    """
    注册帧更新回调函数到Blender

    使用 frame_change_post handler，在每帧渲染完成后执行。
    """
    # 先清除可能存在的旧回调
    for handler in bpy.app.handlers.frame_change_post:
        if handler.__name__ == '_on_frame_change':
            bpy.app.handlers.frame_change_post.remove(handler)

    bpy.app.handlers.frame_change_post.append(_on_frame_change)

    # 同时设置Blender持续播放动画（让frame_change_post持续触发）
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = 250000  # 很大的值

    # 启动播放
    # 注意: 在viewport预览模式下，可能需要手动按空格开始播放
    # 或者使用定时器替代
    _setup_timer()

    print("[AV3RY] 动画回调已注册")


def _timer_callback():
    """
    备用方案: 使用Blender定时器来驱动更新
    （如果frame_change_post在viewport预览模式下不触发）
    """
    global _frame_count

    try:
        _frame_count += 1
        scene = bpy.context.scene

        params = osc_receiver.get_params()
        termination_status = osc_receiver.get_termination_status()
        termination_trigger = osc_receiver.get_termination_trigger()

        face_name = getattr(scene, 'av3ry_face', None)
        if face_name and face_name in bpy.data.objects:
            face_obj = bpy.data.objects[face_name]

            if _frame_count % 2 == 0:
                deformer.apply_deformation(face_obj, params, _frame_count)

            if _frame_count % 3 == 0:
                deformer.update_materials(params)
                glitch_shader.update_glitch(params.get('core_e_intensity', 0))

            if _frame_count % 5 == 0:
                deformer.update_particles(params)

            if _frame_count % 10 == 0:
                overlay.update_overlay(termination_status, termination_trigger)

        # 强制视口刷新
        for area in bpy.context.screen.areas:
            if area.type == 'VIEW_3D':
                area.tag_redraw()

    except Exception as e:
        if _frame_count % 100 == 0:
            print(f"[AV3RY-Timer] 错误: {e}")

    # 返回间隔（秒）。1/30 ≈ 30fps
    return 1.0 / 30.0


def _setup_timer():
    """设置Blender定时器"""
    bpy.app.timers.register(_timer_callback, first_interval=1.0)
    print("[AV3RY] 定时器回调已注册 (30fps)")
