package io.github.uigleki.nazuna

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.hardware.input.InputManager
import android.os.Build
import android.text.TextPaint
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowInsets
import android.view.WindowManager
import android.widget.ImageButton
import android.widget.LinearLayout
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * The floating lyrics window: two lines, and a control bar a tap shows.
 * The bar is a window of its own, since some systems animate a window that changes size from where it was before it last moved.
 */
@SuppressLint("ViewConstructor")
class FloatingLyricsView(
    context: Context,
    private val windows: WindowManager,
    private val state: FloatingLyrics,
) : LinearLayout(context) {
    companion object {
        private const val MAX_WIDTH_DP = 600f

        /** Moves slightly ahead, so a line arrives as it is sung, as in the app. */
        private const val LEAD = 180L
        private const val CONTROLS_SHOWN = 3000L
    }

    private val params = WindowManager.LayoutParams(
        WindowManager.LayoutParams.MATCH_PARENT,
        WindowManager.LayoutParams.WRAP_CONTENT,
        WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
        PixelFormat.TRANSLUCENT,
    ).apply {
        gravity = Gravity.TOP or Gravity.START
        fitInsetsTypes = insetTypes
        isFitInsetsIgnoringVisibility = true
    }
    private val insetTypes get() = WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout()

    /** Kept in place while hidden, and out of the way of touches. */
    private val barParams = WindowManager.LayoutParams(
        WindowManager.LayoutParams.WRAP_CONTENT,
        WindowManager.LayoutParams.WRAP_CONTENT,
        WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
        PixelFormat.TRANSLUCENT,
    ).apply {
        gravity = Gravity.TOP or Gravity.START
        fitInsetsTypes = insetTypes
        isFitInsetsIgnoringVisibility = true
        alpha = 0f
    }

    private val first = LineView(context)
    private val second = LineView(context).apply { ellipsize = true }
    private val controls = LinearLayout(context)
    private val playButton: ImageButton
    private var playButtonShowsPause = false
    private val slop = ViewConfiguration.get(context).scaledTouchSlop
    private val hideControls = Runnable { setControls(false) }
    private val controlsShown get() = controls.visibility == VISIBLE
    private val tick = Runnable { update() }
    private var shownLine = -2

    private var downX = 0f
    private var downY = 0f
    private var startX = 0
    private var startY = 0
    private var dragging = false

    init {
        orientation = VERTICAL
        gravity = Gravity.CENTER_HORIZONTAL
        val pad = dp(8f).roundToInt()
        setPadding(pad, pad, pad, pad)
        addView(first, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT))
        addView(second, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT))

        val strings = state.strings()
        controls.apply {
            orientation = HORIZONTAL
            gravity = Gravity.CENTER
            visibility = INVISIBLE
            background = GradientDrawable().apply {
                cornerRadius = dp(24f)
                setColor(0xCC000000.toInt())
            }
        }
        fun button(icon: Int, label: Int, action: () -> Unit) = ImageButton(context).apply {
            setImageResource(icon)
            contentDescription = strings.getString(label)
            background = null
            val size = dp(48f).roundToInt()
            controls.addView(this, LayoutParams(size, size))
            setOnClickListener {
                action()
                setControls(true)
            }
        }
        button(R.drawable.ic_floating_previous, R.string.floating_lyrics_previous) {
            state.command("previous")
        }
        playButton = button(R.drawable.ic_floating_play, R.string.floating_lyrics_play) {
            state.command("toggle")
        }
        button(R.drawable.ic_floating_next, R.string.floating_lyrics_next) {
            state.command("next")
        }
        button(R.drawable.ic_floating_lock, R.string.floating_lyrics_lock) {
            setControls(false)
            state.lock(true)
        }
        button(R.drawable.ic_floating_close, R.string.floating_lyrics_close) { state.close() }
        restyle()
        relock()
        addOnLayoutChangeListener { _, left, top, right, bottom, oldLeft, oldTop, oldRight, oldBottom ->
            if (right - left != oldRight - oldLeft || bottom - top != oldBottom - oldTop) {
                place()
                if (controlsShown) syncBar(true)
            }
        }
    }

    private fun dp(value: Float) =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, value, resources.displayMetrics)

    fun show() {
        place(attached = false)
        windows.addView(this, params)
        placeBar()
        windows.addView(controls, barParams)
        retime()
    }

    fun hide() {
        removeCallbacks(tick)
        removeCallbacks(hideControls)
        windows.removeView(controls)
        windows.removeView(this)
    }

    fun restyle() {
        val size = TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_SP, state.size, resources.displayMetrics,
        )
        first.style(size, state.color)
        second.style(size * 0.8f, state.color)
        shownLine = -2
        update()
    }

    fun relock() {
        if (state.locked) {
            setControls(false)
            params.flags = params.flags or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
            // From Android 12, a more opaque window keeps touches from the app below.
            params.alpha = if (Build.VERSION.SDK_INT >= 31) {
                context.getSystemService(InputManager::class.java).maximumObscuringOpacityForTouch
            } else {
                1f
            }
        } else {
            params.flags = params.flags and WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE.inv()
            params.alpha = 1f
        }
        if (isAttachedToWindow) windows.updateViewLayout(this, params)
    }

    /** Follows new lyrics or a new place in the song. */
    fun retime() {
        if (playButtonShowsPause != state.playing) {
            playButtonShowsPause = state.playing
            playButton.setImageResource(
                if (state.playing) R.drawable.ic_floating_pause else R.drawable.ic_floating_play,
            )
            playButton.contentDescription = state.strings().getString(
                if (state.playing) R.string.floating_lyrics_pause else R.string.floating_lyrics_play,
            )
        }
        shownLine = -2
        update()
    }

    // --- Size and position ------------------------------------------------

    /** The size of the area the window may move in. */
    private fun area(): Pair<Int, Int> {
        val metrics = windows.currentWindowMetrics
        val insets = metrics.windowInsets.getInsetsIgnoringVisibility(insetTypes)
        return Pair(
            metrics.bounds.width() - insets.left - insets.right,
            metrics.bounds.height() - insets.top - insets.bottom,
        )
    }

    /** The room the lyrics move in. */
    private fun room(): Pair<Int, Int> {
        val (areaWidth, areaHeight) = area()
        return Pair(max(0, areaWidth - params.width), max(0, areaHeight - lyricsHeight()))
    }

    private fun lyricsHeight(): Int {
        if (height > 0) return height
        measure(
            MeasureSpec.makeMeasureSpec(params.width, MeasureSpec.EXACTLY),
            MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED),
        )
        return measuredHeight
    }

    /** Puts the window where the saved fractions say, for the current screen. */
    fun place(attached: Boolean = isAttachedToWindow) {
        val width = min(area().first, dp(MAX_WIDTH_DP).roundToInt())
        val widthChanged = width != params.width
        params.width = width
        val (roomX, roomY) = room()
        val x = (roomX * state.x).roundToInt()
        val y = (roomY * state.y).roundToInt()
        if (!widthChanged && x == params.x && y == params.y) return
        params.x = x
        params.y = y
        if (attached) windows.updateViewLayout(this, params)
    }

    /** Under the lyrics, or over them where the screen ends first. */
    private fun placeBar() {
        if (controls.measuredWidth == 0) {
            controls.measure(
                MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED),
                MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED),
            )
        }
        val gap = dp(4f).roundToInt()
        val bar = controls.measuredHeight
        val below = params.y + lyricsHeight() + gap
        barParams.x = params.x + (params.width - controls.measuredWidth) / 2
        barParams.y = if (below + bar <= area().second) below else max(0, params.y - gap - bar)
    }

    /** Shows the bar for a while, or hides it. */
    private fun setControls(shown: Boolean) {
        removeCallbacks(hideControls)
        val wanted = shown && !state.locked
        if (wanted) postDelayed(hideControls, CONTROLS_SHOWN)
        syncBar(wanted)
    }

    private fun syncBar(shown: Boolean) {
        val x = barParams.x
        val y = barParams.y
        if (shown) placeBar()
        if (shown == controlsShown && x == barParams.x && y == barParams.y) return
        controls.visibility = if (shown) VISIBLE else INVISIBLE
        val untouchable = WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
        barParams.flags = if (shown) barParams.flags and untouchable.inv() else barParams.flags or untouchable
        // From Android 12, only a clear window lets touches through to another app.
        barParams.alpha = if (shown) 1f else 0f
        if (controls.isAttachedToWindow) windows.updateViewLayout(controls, barParams)
    }

    override fun onConfigurationChanged(newConfig: Configuration?) {
        super.onConfigurationChanged(newConfig)
        place()
        if (controlsShown) syncBar(true)
    }

    // --- Touch ------------------------------------------------------------

    private fun follow(event: MotionEvent) {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                downX = event.rawX
                downY = event.rawY
                startX = params.x
                startY = params.y
                dragging = false
            }
            MotionEvent.ACTION_MOVE -> {
                val dx = event.rawX - downX
                val dy = event.rawY - downY
                if (!dragging && hypot(dx, dy) > slop) {
                    dragging = true
                    setControls(false)
                }
                if (dragging) drag(dx, dy, save = false)
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                if (dragging) drag(event.rawX - downX, event.rawY - downY, save = true)
            }
        }
    }

    private fun drag(dx: Float, dy: Float, save: Boolean) {
        val (roomX, roomY) = room()
        params.x = (startX + dx.roundToInt()).coerceIn(0, roomX)
        params.y = (startY + dy.roundToInt()).coerceIn(0, roomY)
        windows.updateViewLayout(this, params)
        state.moved(
            if (roomX > 0) params.x.toDouble() / roomX else state.x,
            if (roomY > 0) params.y.toDouble() / roomY else state.y,
            save,
        )
    }

    override fun onInterceptTouchEvent(event: MotionEvent): Boolean {
        follow(event)
        return dragging
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        val wasDragging = dragging
        follow(event)
        if (event.actionMasked == MotionEvent.ACTION_UP && !wasDragging && !dragging) {
            setControls(!controlsShown)
        }
        return true
    }


    // --- Time -------------------------------------------------------------

    /** Shows the line due now, and waits for the next one. */
    private fun update() {
        removeCallbacks(tick)
        val lines = state.lines
        if (lines.isEmpty()) {
            if (shownLine != -1) {
                shownLine = -1
                first.text = state.title.orEmpty()
                first.scroll = 0f
                second.visibility = GONE
            }
            return
        }
        val position = state.position() + LEAD
        val at = max(0, lineAt(lines, position))
        if (at != shownLine) {
            shownLine = at
            val line = lines[at].text
            first.text = line.substringBefore('\n')
            val translation = line.substringAfter('\n', "")
            if (translation.isNotEmpty()) {
                second.text = translation
                second.dim = false
            } else {
                second.text = lines.getOrNull(at + 1)?.text?.substringBefore('\n').orEmpty()
                second.dim = true
            }
            second.visibility = VISIBLE
        }
        val start = lines[at].time
        val end = lines.getOrNull(at + 1)?.time
            ?: max(start + 1, if (state.duration > start) state.duration else start + 5000)
        first.scroll = ((position - start).toFloat() / (end - start)).coerceIn(0f, 1f)
        if (!state.playing) return
        if (first.overflows()) {
            postOnAnimation(tick)
        } else if (at + 1 < lines.size) {
            postDelayed(tick, max(0L, lines[at + 1].time - position))
        }
    }

    private fun lineAt(lines: List<LyricLine>, position: Long): Int {
        var low = 0
        var high = lines.size
        while (low < high) {
            val mid = (low + high) ushr 1
            if (lines[mid].time <= position) low = mid + 1 else high = mid
        }
        return low - 1
    }

    override fun onDetachedFromWindow() {
        removeCallbacks(tick)
        removeCallbacks(hideControls)
        super.onDetachedFromWindow()
    }
}

/** One line of text with an outline, centered, or scrolled when too long. */
private class LineView(context: Context) : View(context) {
    private val fill = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { isFakeBoldText = true }
    private val outline = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        isFakeBoldText = true
        style = Paint.Style.STROKE
        strokeJoin = Paint.Join.ROUND
    }
    private var color = Color.WHITE

    /** Cuts the text off with an ellipsis instead of scrolling it. */
    var ellipsize = false

    var dim = false
        set(value) {
            field = value
            applyColor()
        }

    var text = ""
        set(value) {
            if (value == field) return
            field = value
            invalidate()
        }

    /** How far through a line too long to fit, from 0 to 1. */
    var scroll = 0f
        set(value) {
            if (abs(value - field) < 0.0005f) return
            field = value
            if (overflows()) invalidate()
        }

    private val margin get() = outline.strokeWidth

    fun style(size: Float, color: Int) {
        fill.textSize = size
        outline.textSize = size
        outline.strokeWidth = max(size * 0.1f, 2f)
        // Whichever contrasts more, as the preview in the settings picks it too
        outline.color = if (Color.luminance(color) > 0.179f) Color.BLACK else Color.WHITE
        this.color = color
        applyColor()
        requestLayout()
    }

    private fun applyColor() {
        fill.color = if (dim) (color and 0x00FFFFFF) or 0x99000000.toInt() else color
        outline.alpha = if (dim) 0x80 else 0xB3
        invalidate()
    }

    fun overflows() = fill.measureText(text) > width - 2 * margin

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        val metrics = fill.fontMetrics
        val height = (metrics.descent - metrics.ascent + 2 * margin).roundToInt()
        setMeasuredDimension(MeasureSpec.getSize(widthSpec), height)
    }

    override fun onDraw(canvas: Canvas) {
        val room = width - 2 * margin
        val full = fill.measureText(text)
        var shown = text
        val x = when {
            full <= room -> (width - full) / 2
            ellipsize -> {
                shown = TextUtils.ellipsize(text, fill, room, TextUtils.TruncateAt.END).toString()
                (width - fill.measureText(shown)) / 2
            }
            // Holds still at each end for a moment, so both ends can be read.
            else -> margin - (full - room) * ((scroll - 0.15f) / 0.7f).coerceIn(0f, 1f)
        }
        val baseline = margin - fill.fontMetrics.ascent
        canvas.save()
        canvas.clipRect(0f, 0f, width.toFloat(), height.toFloat())
        canvas.drawText(shown, x, baseline, outline)
        canvas.drawText(shown, x, baseline, fill)
        canvas.restore()
    }
}
