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
            fun face(y: Float, spacing: Float = 6f) {
                for (x in listOf(24f - spacing, 24f + spacing)) {
                    oval(x, y, if (blink || happy) 3.4f else 2.5f,
                        if (blink || happy) 1.1f else 3.3f, 0xff374638.toInt())
                }
                paint.color = 0xff374638.toInt()
                paint.style = Paint.Style.STROKE
                paint.strokeWidth = 1.3f
                paint.strokeCap = Paint.Cap.ROUND
                canvas.drawPath(Path().apply {
                    moveTo(22f, y + 2)
                    quadTo(24f, y + 5, 26f, y + 2)
                }, paint)
                paint.style = Paint.Style.FILL
            }
            fun finish() {
                canvas.restore()
                if (happy) postInvalidateDelayed(if (motionEnabled) 32 else 450)
                else if (animate) postInvalidateDelayed(if (active) 32 else 250)
            }
            if (stage == 0) {
                canvas.rotate(sway * 2, 24f, 26f)
                oval(24f, 26f, 34f, 33f, 0xffa96943.toInt())
                oval(24f, 24f, 31f, 28f, 0xffcb925c.toInt())
                paint.color = 0xff845033.toInt()
                paint.style = Paint.Style.STROKE
                paint.strokeWidth = 1.8f
                canvas.drawPath(Path().apply {
                    moveTo(8f, 28f)
                    quadTo(23f, 33f, 40f, 27f)
                }, paint)
                paint.style = Paint.Style.FILL
                face(22f)
                finish()
                return
            }
            if (stage >= 3) {
                val mature = stage == 4
                if (mature) oval(24f, 42f, 37f, 7f, 0xffb38358.toInt())
                else {
                    oval(24f, 38f, 30f, 12f, 0xffae734c.toInt())
                    oval(24f, 35f, 29f, 6f, 0xffc98e5c.toInt())
                }
                paint.color = 0xffa66e49.toInt()
                canvas.drawPath(Path().apply {
                    moveTo(if (mature) 17f else 20f, 40f)
                    quadTo(23f, 27f, 20f, 15f)
                    lineTo(15f, 10f)
                    lineTo(19f, 8f)
                    lineTo(25f, 18f)
                    lineTo(32f, 10f)
                    lineTo(35f, 14f)
                    quadTo(25f, 23f, if (mature) 31f else 27f, 40f)
                    close()
                }, paint)
                if (mature) {
                    val bend = sway / 9
                    oval(24f + bend, 12f, 28f, 18f, 0xff719954.toInt())
                    oval(12f + bend, 19f, 21f, 15f, 0xff688e4b.toInt())
                    oval(35f + bend, 17f, 22f, 16f, 0xff588447.toInt())
                    oval(13f, 21f, 5f, 6f, 0xffd2945c.toInt())
                    oval(35f, 21f, 5f, 6f, 0xffd2945c.toInt())
                } else {
                    leaf(-56f, 17f, 0xff719954.toInt())
                    leaf(10f, 15f, 0xff82a65e.toInt())
                    leaf(53f, 17f, 0xff588447.toInt())
                }
                face(if (mature) 33f else 29f, if (mature) 3.5f else 2.8f)
                finish()
                return
            }
            if (stage == 2) {
                leaf(-56f, 18f, 0xff719954.toInt())
                leaf(44f, 18f, 0xff588447.toInt())
            } else {
                canvas.save()
                canvas.rotate(-14f + sway, 8f, 18f)
                oval(24f, 12f, 35f, 19f, 0xffaf744a.toInt())
                oval(24f, 10f, 31f, 14f, 0xffcf985f.toInt())
                canvas.restore()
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
            if (stage == 2) {
                paint.color = 0xffffeed0.toInt()
                canvas.drawRoundRect(28f, 31f, 36f, 39f, 2f, 2f, paint)
            }
            face(25f)
            finish()
        }
    }
}
