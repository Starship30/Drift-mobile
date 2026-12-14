package com.drift.schedule.automation

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.view.animation.DecelerateInterpolator
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import com.drift.schedule.MainActivity
import com.drift.schedule.R
import kotlin.math.abs

/**
 * Lightweight, zero-service iOS-style floating banner notification overlay.
 * Attaches to WindowManager only for ~6.5 seconds when an alert fires (or user previews it),
 * then immediately removes itself so it consumes zero background RAM or battery.
 */
object FloatingNotificationOverlay {

    private val mainHandler = Handler(Looper.getMainLooper())
    private var activeView: View? = null
    private var activeWindowManager: WindowManager? = null
    private var dismissRunnable: Runnable? = null

    fun canDrawOverlays(context: Context): Boolean {
        return Settings.canDrawOverlays(context.applicationContext)
    }

    fun show(
        context: Context,
        title: String,
        body: String,
        accentColor: Int = Color.parseColor("#007AFF"),
        targetTab: String = MainActivity.TAB_SCHEDULE,
        academicSubTab: Int = 0,
        durationMs: Long = 6500L
    ) {
        val appContext = context.applicationContext
        if (!canDrawOverlays(appContext)) return

        mainHandler.post {
            dismissImmediate()

            val wm = appContext.getSystemService(Context.WINDOW_SERVICE) as? WindowManager ?: return@post
            val density = appContext.resources.displayMetrics.density
            fun dp(v: Float): Int = (v * density + 0.5f).toInt()

            val isDark = (appContext.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
                Configuration.UI_MODE_NIGHT_YES

            val cardBg = if (isDark) Color.parseColor("#F21C1C1E") else Color.parseColor("#F7FFFFFF")
            val borderColor = if (isDark) Color.parseColor("#2EFFFFFF") else Color.parseColor("#18000000")
            val titleColor = if (isDark) Color.parseColor("#FFFFFFFF") else Color.parseColor("#FF1C1C1E")
            val bodyColor = if (isDark) Color.parseColor("#C8EBEBF5") else Color.parseColor("#B03C3C43")
            val closeColor = if (isDark) Color.parseColor("#88EBEBF5") else Color.parseColor("#883C3C43")

            val container = FrameLayout(appContext).apply {
                setPadding(dp(12f), dp(8f), dp(12f), dp(12f))
                clipChildren = false
                clipToPadding = false
            }

            val card = LinearLayout(appContext).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(dp(14f), dp(12f), dp(12f), dp(12f))
                elevation = dp(14f).toFloat()
                background = GradientDrawable().apply {
                    shape = GradientDrawable.RECTANGLE
                    cornerRadius = dp(22f).toFloat()
                    setColor(cardBg)
                    setStroke(maxOf(1, dp(0.75f)), borderColor)
                }
            }

            // Left icon badge
            val iconBadge = FrameLayout(appContext).apply {
                layoutParams = LinearLayout.LayoutParams(dp(38f), dp(38f)).apply {
                    marginEnd = dp(12f)
                }
                background = GradientDrawable().apply {
                    shape = GradientDrawable.RECTANGLE
                    cornerRadius = dp(11f).toFloat()
                    setColor(accentColor)
                }
                val iconView = ImageView(appContext).apply {
                    setImageResource(R.drawable.ic_stat_schedule)
                    setColorFilter(Color.WHITE)
                    layoutParams = FrameLayout.LayoutParams(dp(20f), dp(20f), Gravity.CENTER)
                }
                addView(iconView)
            }
            card.addView(iconBadge)

            // Center text column
            val textCol = LinearLayout(appContext).apply {
                orientation = LinearLayout.VERTICAL
                layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
            }

            val headerRow = LinearLayout(appContext).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
            }
            val titleView = TextView(appContext).apply {
                text = title
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
                setTextColor(titleColor)
                setTypeface(Typeface.DEFAULT, Typeface.BOLD)
                maxLines = 1
                ellipsize = TextUtils.TruncateAt.END
                layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
            }
            val tagView = TextView(appContext).apply {
                text = "Drift"
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
                setTextColor(closeColor)
                setPadding(dp(8f), 0, 0, 0)
            }
            headerRow.addView(titleView)
            headerRow.addView(tagView)

            val bodyView = TextView(appContext).apply {
                text = body
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
                setTextColor(bodyColor)
                maxLines = 2
                ellipsize = TextUtils.TruncateAt.END
                setPadding(0, dp(2f), 0, 0)
            }

            textCol.addView(headerRow)
            textCol.addView(bodyView)
            card.addView(textCol)

            // Right close button
            val closeBtn = TextView(appContext).apply {
                text = "×"
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f)
                setTextColor(closeColor)
                gravity = Gravity.CENTER
                layoutParams = LinearLayout.LayoutParams(dp(30f), dp(30f)).apply {
                    marginStart = dp(6f)
                }
                setOnClickListener { animateDismiss(container) }
            }
            card.addView(closeBtn)

            val screenWidth = appContext.resources.displayMetrics.widthPixels
            val cardWidth = minOf(screenWidth - dp(24f), dp(420f))
            container.addView(
                card,
                FrameLayout.LayoutParams(cardWidth, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.CENTER_HORIZONTAL)
            )

            // Swipe-up to dismiss + tap to open corresponding tab
            var downY = 0f
            var moved = false
            @SuppressLint("ClickableViewAccessibility")
            card.setOnTouchListener { _, event ->
                when (event.actionMasked) {
                    MotionEvent.ACTION_DOWN -> {
                        downY = event.rawY
                        moved = false
                        true
                    }
                    MotionEvent.ACTION_MOVE -> {
                        val dy = event.rawY - downY
                        if (dy < -dp(8f)) {
                            moved = true
                            container.translationY = dy
                        }
                        true
                    }
                    MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                        val dy = event.rawY - downY
                        if (moved && dy < -dp(32f)) {
                            animateDismiss(container)
                        } else if (!moved && abs(dy) < dp(12f)) {
                            dismissImmediate()
                            runCatching {
                                appContext.startActivity(
                                    MainActivity.createOpenTabIntent(appContext, targetTab, academicSubTab)
                                )
                            }
                        } else {
                            container.animate().translationY(0f).setDuration(180L).start()
                        }
                        true
                    }
                    else -> false
                }
            }

            val statusBarHeight = getStatusBarHeight(appContext, dp(32f))
            val windowType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            }

            val lp = WindowManager.LayoutParams(
                WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.WRAP_CONTENT,
                windowType,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                    WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
                y = statusBarHeight + dp(4f)
            }

            container.alpha = 0f
            container.translationY = -dp(90f).toFloat()

            val added = runCatching {
                wm.addView(container, lp)
                true
            }.getOrDefault(false)

            if (!added) return@post

            activeView = container
            activeWindowManager = wm

            container.animate()
                .alpha(1f)
                .translationY(0f)
                .setDuration(260L)
                .setInterpolator(DecelerateInterpolator())
                .start()

            val autoDismiss = Runnable { animateDismiss(container) }
            dismissRunnable = autoDismiss
            mainHandler.postDelayed(autoDismiss, durationMs)
        }
    }

    private fun animateDismiss(view: View) {
        dismissRunnable?.let { mainHandler.removeCallbacks(it) }
        dismissRunnable = null
        if (activeView !== view) return
        view.animate()
            .alpha(0f)
            .translationY(-180f)
            .setDuration(200L)
            .setListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) {
                    if (activeView === view) {
                        dismissImmediate()
                    }
                }
            })
            .start()
    }

    private fun dismissImmediate() {
        dismissRunnable?.let { mainHandler.removeCallbacks(it) }
        dismissRunnable = null
        val view = activeView
        val wm = activeWindowManager
        activeView = null
        activeWindowManager = null
        if (view != null && wm != null) {
            runCatching { wm.removeViewImmediate(view) }
        }
    }

    private fun getStatusBarHeight(context: Context, fallbackPx: Int): Int {
        val resId = context.resources.getIdentifier("status_bar_height", "dimen", "android")
        return if (resId > 0) context.resources.getDimensionPixelSize(resId) else fallbackPx
    }
}
