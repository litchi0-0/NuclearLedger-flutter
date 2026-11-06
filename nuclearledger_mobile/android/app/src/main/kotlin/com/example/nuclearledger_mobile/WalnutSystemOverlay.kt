package com.example.nuclearledger_mobile

import android.content.Context
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.RectF
import android.os.Build
import android.os.SystemClock
import android.util.DisplayMetrics
import android.util.Log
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
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        private val stageNames = listOf("seed", "cracked", "leaves", "sapling", "tree")
        private val sprites = mutableMapOf<Int, Bitmap?>()
        private val spriteBounds = RectF(4f, 4f, 52f, 52f)

        private fun sprite(stage: Int): Bitmap? = sprites.getOrPut(stage) {
            try {
                val path = "flutter_assets/assets/walnut/${stageNames[stage]}.png"
                context.assets.open(path).use { BitmapFactory.decodeStream(it) }
            } catch (error: java.io.IOException) {
                Log.w("WalnutOverlay", "Could not load walnut sprite", error)
                null
            }
        }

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
            sprites.clear()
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
            val sway = if (active) (sin(PI * 2 * phase) * 4).toFloat() else 0f
            val stretch = if (happy && motionEnabled) (sin(PI * reaction) * .06).toFloat() else 0f
            canvas.save()
            val scale = width / 56f
            canvas.scale(scale, scale)
            canvas.translate(0f, -lift)
            canvas.rotate(if (moving && motionEnabled) 8f else sway, 28f, 28f)
            canvas.scale(1f + stretch, 1f + stretch, 28f, 28f)
            sprite(stage)?.let { canvas.drawBitmap(it, null, spriteBounds, paint) }
            canvas.restore()
            if (happy && motionEnabled) postInvalidateDelayed(32)
            else if (animate) postInvalidateDelayed(if (active) 32 else 250)
        }
    }
}
