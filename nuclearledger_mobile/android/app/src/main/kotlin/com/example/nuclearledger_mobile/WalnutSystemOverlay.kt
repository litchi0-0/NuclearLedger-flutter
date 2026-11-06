package com.example.nuclearledger_mobile

import android.content.Context
import android.content.SharedPreferences
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.Rect
import android.os.Build
import android.os.SystemClock
import android.util.DisplayMetrics
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowInsets
import android.view.WindowManager
import kotlin.math.PI
import kotlin.math.hypot
import kotlin.math.roundToInt
import kotlin.math.sin

/** A small Android-only window. It lives only as long as the current app task's Activity. */
internal class WalnutSystemOverlay(
    context: Context,
    private val prefs: SharedPreferences,
    private val currentStage: () -> Int,
    private val interact: () -> Unit,
    private val openLedger: () -> Unit,
) {
    private val windowContext = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
        context.createWindowContext(WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY, null)
    } else context.applicationContext
    private val wm = windowContext.getSystemService(WindowManager::class.java)
    private fun dp(value: Int) = (value * windowContext.resources.displayMetrics.density).roundToInt()
    private val size = dp(56)
    private val params = WindowManager.LayoutParams(
        size, size, WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
        PixelFormat.TRANSLUCENT,
    ).apply { gravity = Gravity.TOP or Gravity.LEFT }
    private var attached = false
    private var dockLeft = prefs.getBoolean("left", false)
    private var dockHeight = prefs.getFloat("height", .38f).coerceIn(0f, 1f)
    private val pet = PetView(windowContext)

    fun show(): Boolean = try {
        position()
        wm.addView(pet, params)
        attached = true
        true
    } catch (_: RuntimeException) {
        false
    }

    fun close() {
        if (!attached) return
        attached = false
        try {
            wm.removeViewImmediate(pet)
        } catch (_: IllegalArgumentException) {
            // The system may have removed the window after permission was revoked.
        }
    }

    fun reposition() {
        position()
        update()
    }

    private fun limits(): Rect {
        val area = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val metrics = wm.maximumWindowMetrics
            val bars = metrics.windowInsets.getInsetsIgnoringVisibility(
                WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout(),
            )
            Rect(bars.left, bars.top, metrics.bounds.width() - bars.right,
                metrics.bounds.height() - bars.bottom)
        } else {
            @Suppress("DEPRECATION")
            val metrics = DisplayMetrics().also { wm.defaultDisplay.getMetrics(it) }
            Rect(0, dp(28), metrics.widthPixels, metrics.heightPixels - dp(28))
        }
        val x = area.left + dp(4)
        val y = area.top + dp(4)
        return Rect(x, y, (area.right - size - dp(4)).coerceAtLeast(x),
            (area.bottom - size - dp(4)).coerceAtLeast(y))
    }

    private fun position() {
        val bounds = limits()
        params.x = if (dockLeft) bounds.left else bounds.right
        params.y = bounds.top + (bounds.height() * dockHeight).roundToInt()
    }

    private fun update() {
        if (!attached) return
        try {
            wm.updateViewLayout(pet, params)
        } catch (_: RuntimeException) {
            close()
        }
    }

    private inner class PetView(context: Context) : View(context) {
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        private val slop = ViewConfiguration.get(context).scaledTouchSlop
        private var startX = 0f
        private var startY = 0f
        private var windowX = 0
        private var windowY = 0
        private var moving = false
        private var longPressed = false
        private var interactionAt = -1000L
        private val hold = Runnable {
            if (!moving && isAttachedToWindow) performLongClick()
        }
        private val epoch = SystemClock.uptimeMillis()

        init {
            contentDescription = "核桃，轻点互动，长按记一笔"
            isClickable = true
            isLongClickable = true
        }

        override fun performClick(): Boolean {
            super.performClick()
            interact()
            interactionAt = SystemClock.uptimeMillis()
            invalidate()
            return true
        }

        override fun performLongClick(): Boolean {
            longPressed = true
            super.performLongClick()
            openLedger()
            return true
        }

        override fun onDetachedFromWindow() {
            removeCallbacks(hold)
            super.onDetachedFromWindow()
        }

        override fun onTouchEvent(event: MotionEvent): Boolean {
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    startX = event.rawX
                    startY = event.rawY
                    windowX = params.x
                    windowY = params.y
                    moving = false
                    longPressed = false
                    removeCallbacks(hold)
                    postDelayed(hold, ViewConfiguration.getLongPressTimeout().toLong())
                }
                MotionEvent.ACTION_MOVE -> {
                    if (longPressed) return true
                    val dx = event.rawX - startX
                    val dy = event.rawY - startY
                    if (hypot(dx, dy) > slop) moving = true
                    if (moving) {
                        removeCallbacks(hold)
                        val bounds = limits()
                        params.x = (windowX + dx.roundToInt()).coerceIn(bounds.left, bounds.right)
                        params.y = (windowY + dy.roundToInt()).coerceIn(bounds.top, bounds.bottom)
                        update()
                        invalidate()
                    }
                }
                MotionEvent.ACTION_UP -> {
                    removeCallbacks(hold)
                    if (longPressed) return true
                    if (!moving) return performClick()
                    val bounds = limits()
                    dockLeft = params.x < (bounds.left + bounds.right) / 2
                    if (bounds.height() > 0) {
                        dockHeight = (params.y - bounds.top).toFloat() / bounds.height()
                    }
                    prefs.edit().putBoolean("left", dockLeft).putFloat("height", dockHeight).apply()
                    moving = false
                    reposition()
                    invalidate()
                }
                MotionEvent.ACTION_CANCEL -> {
                    removeCallbacks(hold)
                    moving = false
                    reposition()
                    invalidate()
                }
            }
            return true
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val motionEnabled = android.animation.ValueAnimator.areAnimatorsEnabled()
            val animate = !moving && motionEnabled
            val now = SystemClock.uptimeMillis()
            val reaction = (now - interactionAt) / 450f
            val happy = reaction < 1f && !moving
            val stage = currentStage()
            val phase = ((now - epoch) % 3000) / 1400f
            val active = animate && phase < 1f
            val lift = when {
                happy && motionEnabled -> (sin(PI * reaction) * 6).toFloat()
                active -> (sin(PI * phase) * 3).toFloat()
                else -> 0f
            }
            val blink = active && phase in 0.4f..0.51f
            val sway = if (active) (sin(PI * 2 * phase) * 8).toFloat() else 0f
            val scale = width / 56f
            canvas.save()
            canvas.scale(scale, scale)
            canvas.translate(4f, 5f - lift)
            if (moving && motionEnabled) canvas.rotate(8f, 24f, 24f)
            fun oval(x: Float, y: Float, w: Float, h: Float, color: Int) {
                paint.color = color
                canvas.drawOval(x - w / 2, y - h / 2, x + w / 2, y + h / 2, paint)
            }
            fun leaf(angle: Float, length: Float, color: Int) {
                canvas.save()
                canvas.translate(24f, 19f)
                canvas.rotate(angle + sway)
                paint.color = color
                canvas.drawPath(Path().apply {
                    moveTo(0f, 0f)
                    quadTo(-9f, -length * .7f, 0f, -length)
                    quadTo(9f, -length * .7f, 0f, 0f)
                }, paint)
                canvas.restore()
            }
            leaf(if (stage == 0) -44f else -56f, if (stage == 0) 14f else 18f, 0xff719954.toInt())
            leaf(if (stage == 0) 26f else 44f, if (stage == 0) 15f else 18f, 0xff588447.toInt())
            if (stage == 2) oval(24f, 10f, 7f, 10f, 0xffefbe68.toInt())
            if (stage == 3) {
                repeat(5) { i ->
                    val a = 2 * PI * i / 5
                    oval(24f + (kotlin.math.cos(a) * 4).toFloat(), 10f + (sin(a) * 4).toFloat(),
                        6f, 6f, 0xffffe5a1.toInt())
                }
                oval(24f, 10f, 5f, 5f, 0xffce8444.toInt())
            }
            oval(24f, 27f, 30f, 25f, 0xffbfdda0.toInt())
            paint.color = 0xffbd8153.toInt()
            canvas.drawPath(Path().apply {
                moveTo(5f, 29f)
                quadTo(10f, 27f, 14f, 30f)
                quadTo(24f, 34f, 35f, 30f)
                quadTo(41f, 27f, 43f, 30f)
                cubicTo(41f, 42f, 34f, 44f, 24f, 44f)
                cubicTo(14f, 44f, 7f, 40f, 5f, 29f)
                close()
            }, paint)
            paint.color = 0xffffeed0.toInt()
            canvas.drawRoundRect(28f, 31f, 36f, 39f, 2f, 2f, paint)
            for (x in listOf(18f, 30f)) {
                oval(x, 25f, if (blink || happy) 3.4f else 2.5f, if (blink || happy) 1.1f else 3.3f, 0xff374638.toInt())
            }
            paint.color = 0xff374638.toInt()
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = 1.3f
            paint.strokeCap = Paint.Cap.ROUND
            canvas.drawPath(Path().apply { moveTo(22f, 27f); quadTo(24f, 30f, 26f, 27f) }, paint)
            paint.style = Paint.Style.FILL
            canvas.restore()
            if (happy) postInvalidateDelayed(if (motionEnabled) 32 else 450)
            else if (animate) postInvalidateDelayed(if (active) 32 else 250)
        }
    }
}
