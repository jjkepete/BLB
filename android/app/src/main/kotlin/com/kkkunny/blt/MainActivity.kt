package com.kkkunny.blt

import android.content.Context
import android.graphics.Color
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import io.flutter.embedding.android.FlutterActivity
import kotlin.math.abs

/**
 * 手柄方向适配。
 *
 * 背景：XInput 手柄（PXN 9607 Pro 等插线时）的十字键和左摇杆在 Linux 里报的是
 * 轴而不是按键 —— 十字键是 ABS_HAT0X / ABS_HAT0Y（-1/0/1），左摇杆是 ABS_X / ABS_Y
 * （-32768~32767）。安卓只把这些塞进 MotionEvent（source=JOYSTICK），不会翻译成
 * KEYCODE_DPAD_*，所以 Flutter 侧收不到方向键、焦点也动不了。
 *
 * 做法：在内容视图最上面压一层透明的 [PadAxisView]，它只截获 JOYSTICK 的
 * ACTION_MOVE，把 HAT / 左摇杆的方向翻译成标准 DPAD 按键事件再丢回按键链路。
 * 不用改系统键位、不需要 root。
 *
 * 注意：Activity.dispatchGenericMotionEvent 在现版本安卓收不到这类事件
 * （输入是由 ViewRootImpl 直接投给 DecorView 的），所以只能走视图层拦截。
 */
class MainActivity : FlutterActivity() {

    private val handler = Handler(Looper.getMainLooper())

    /** 当前按住的方向键码，0 表示回中。 */
    private var heldDir = 0

    /** 长按连发任务。 */
    private var repeatTask: Runnable? = null

    /** 摇杆推到这个比例以上才算一次方向，太小会乱飘。 */
    private val stickThreshold = 0.55f

    /** 首次触发后多久开始连发、连发间隔。 */
    private val repeatDelay = 420L
    private val repeatInterval = 130L

    private var axisView: PadAxisView? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        installAxisHook()
    }

    override fun onPostResume() {
        super.onPostResume()
        // 配置变化会重建视图树，这里确保拦截层还在
        installAxisHook()
    }

    private var hookLogged = false

    private fun installAxisHook() {
        val existing = axisView
        if (existing == null || existing.parent == null) {
            val content = findViewById<ViewGroup>(android.R.id.content)
            if (content != null) {
                val view = PadAxisView(this) { ev -> onPadMove(ev, "view") }
                axisView = view
                content.addView(
                    view,
                    ViewGroup.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        ViewGroup.LayoutParams.MATCH_PARENT
                    )
                )
            }
        }
        // 兜底通道：根视图的通用运动事件监听。视图层没拦到时，事件会冒泡到这里。
        window?.decorView?.setOnGenericMotionListener { _, ev ->
            if (ev.source and InputDevice.SOURCE_JOYSTICK == InputDevice.SOURCE_JOYSTICK) {
                if (ev.actionMasked == MotionEvent.ACTION_MOVE) onPadMove(ev, "decor")
                true
            } else {
                false
            }
        }
        if (!hookLogged) {
            hookLogged = true
            Log.i(TAG, "pad axis hook installed, view=" + (axisView != null))
        }
    }

    private var probeCount = 0

    private fun onPadMove(ev: MotionEvent, from: String) {
        if (probeCount < 6) {
            probeCount++
            Log.d(
                TAG, "move[$from] src=" + ev.source + " act=" + ev.actionMasked +
                    " hatX=" + ev.getAxisValue(MotionEvent.AXIS_HAT_X) +
                    " hatY=" + ev.getAxisValue(MotionEvent.AXIS_HAT_Y) +
                    " x=" + ev.getAxisValue(MotionEvent.AXIS_X) +
                    " y=" + ev.getAxisValue(MotionEvent.AXIS_Y)
            )
        }
        val dir = resolveDirection(
            ev.getAxisValue(MotionEvent.AXIS_HAT_X),
            ev.getAxisValue(MotionEvent.AXIS_HAT_Y),
            ev.getAxisValue(MotionEvent.AXIS_X),
            ev.getAxisValue(MotionEvent.AXIS_Y)
        )
        applyDirection(dir)
    }

    /**
     * 十字键优先；十字键回中后才看左摇杆。
     * 两轴同时有量时取绝对值大的那个，避免斜推时来回抖。
     */
    private fun resolveDirection(hatX: Float, hatY: Float, stickX: Float, stickY: Float): Int {
        if (hatX != 0f || hatY != 0f) {
            return if (abs(hatX) >= abs(hatY)) {
                if (hatX > 0f) KeyEvent.KEYCODE_DPAD_RIGHT else KeyEvent.KEYCODE_DPAD_LEFT
            } else {
                if (hatY > 0f) KeyEvent.KEYCODE_DPAD_DOWN else KeyEvent.KEYCODE_DPAD_UP
            }
        }
        if (abs(stickX) < stickThreshold && abs(stickY) < stickThreshold) return 0
        return if (abs(stickX) >= abs(stickY)) {
            if (stickX > 0f) KeyEvent.KEYCODE_DPAD_RIGHT else KeyEvent.KEYCODE_DPAD_LEFT
        } else {
            if (stickY > 0f) KeyEvent.KEYCODE_DPAD_DOWN else KeyEvent.KEYCODE_DPAD_UP
        }
    }

    private fun applyDirection(dir: Int) {
        if (dir == heldDir) return
        heldDir = dir
        repeatTask?.let { handler.removeCallbacks(it) }
        repeatTask = null
        if (dir == 0) return

        Log.d(TAG, "pad dir -> $dir")
        tap(dir)

        val task = object : Runnable {
            override fun run() {
                if (heldDir == 0) return
                tap(heldDir)
                handler.postDelayed(this, repeatInterval)
            }
        }
        repeatTask = task
        handler.postDelayed(task, repeatDelay)
    }

    private fun tap(keyCode: Int) {
        val now = SystemClock.uptimeMillis()
        dispatchKeyEvent(KeyEvent(now, now, KeyEvent.ACTION_DOWN, keyCode, 0))
        dispatchKeyEvent(KeyEvent(now, now, KeyEvent.ACTION_UP, keyCode, 0))
    }

    override fun onPause() {
        super.onPause()
        applyDirection(0)
    }

    override fun onDestroy() {
        applyDirection(0)
        super.onDestroy()
    }

    companion object {
        private const val TAG = "BLBPad"
    }
}

/**
 * 只做一件事：截住手柄的轴事件，交给 Activity 翻译成方向键。
 * 透明、不可聚焦，触摸事件照常放行给下面的 Flutter 视图。
 */
class PadAxisView(context: Context, private val onMove: (MotionEvent) -> Unit) : View(context) {

    init {
        isFocusable = false
        isFocusableInTouchMode = false
        setBackgroundColor(Color.TRANSPARENT)
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    override fun dispatchGenericMotionEvent(ev: MotionEvent): Boolean {
        if (ev.source and InputDevice.SOURCE_JOYSTICK == InputDevice.SOURCE_JOYSTICK) {
            if (ev.actionMasked == MotionEvent.ACTION_MOVE) {
                onMove(ev)
            }
            // 吃掉：Flutter 侧本来也不处理轴事件
            return true
        }
        return super.dispatchGenericMotionEvent(ev)
    }
}
