package io.github.uigleki.nazuna

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.hardware.input.InputManager
import android.os.Build
import android.text.TextDirectionHeuristics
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
import kotlin.math.ceil
import kotlin.math.floor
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

        // Each frame costs the same however little changes, and at the 120 Hz of many screens they take a whole core.
        private const val COLOR_FRAME = 33L
        private const val SCROLL_FRAME = 16L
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
        // The soft edge of a line reaches beyond it
        clipChildren = false
        clipToPadding = false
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
            // How far a line is sung and scrolled depends on the width
            if (right - left != oldRight - oldLeft) update()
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
        second.style(size * 0.8f, Color.WHITE)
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
                first.sung = Float.MAX_VALUE
                first.scroll = 0f
                second.visibility = GONE
            }
            return
        }
        val position = state.position()
        val ahead = position + LEAD
        var due = lineAt(lines, ahead)
        // The last word is sung to its end before the line goes
        val before = lineAt(lines, position)
        if (before in 0 until due && lines[before].end > position) due = before
        val at = max(0, due)
        if (at != shownLine) {
            shownLine = at
            val line = lines[at].text
            first.text = line.substringBefore('\n')
            val translation = line.substringAfter('\n', "")
            second.text = translation.ifEmpty {
                lines.getOrNull(at + 1)?.text?.substringBefore('\n').orEmpty()
            }
            second.visibility = VISIBLE
        }
        val line = lines[at]
        val moving = if (line.words.isEmpty()) {
            first.sung = if (due < 0) 0f else Float.MAX_VALUE
            val end = lines.getOrNull(at + 1)?.time
                ?: max(line.time + 1, if (state.duration > line.time) state.duration else line.time + 5000)
            val through = (ahead - line.time).toFloat() / (end - line.time)
            // Holds still at each end for a moment, so both ends can be read
            first.scroll = first.overflow * ((through - 0.15f) / 0.7f).coerceIn(0f, 1f)
            first.overflow > 0
        } else {
            first.sing(line.words, position)
            due >= 0 && position < line.end
        }
        if (!state.playing) return
        if (moving) {
            postDelayed(tick, if (first.overflow > 0) SCROLL_FRAME else COLOR_FRAME)
        } else {
            val next = lines.getOrNull(due + 1) ?: return
            postDelayed(tick, max(0L, ceil((next.time - ahead) / state.speed).toLong()))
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

/** One line of text in a soft black edge, centered, or scrolled when too long. */
private class LineView(context: Context) : View(context) {
    private val fill = TextPaint(Paint.ANTI_ALIAS_FLAG)
    private val edgePaint = Paint(Paint.FILTER_BITMAP_FLAG)
    private var color = Color.WHITE

    /** What surrounds the text, kept as a picture since blurring it takes long. */
    private var edge: Bitmap? = null
    private var shown = ""
    private var shownWidth = 0f
    private var rightToLeft = false

    /** Cuts the text off with an ellipsis instead of scrolling it. */
    var ellipsize = false

    var text = ""
        set(value) {
            if (value == field) return
            field = value
            fit()
        }

    /** How much of the text has the color of what is sung, in pixels from where it starts. */
    var sung = 0f
        set(value) {
            val to = if (value < shownWidth) floor(value) else shownWidth
            if (to == field) return
            field = to
            invalidate()
        }

    /** How far a text too long to fit has moved, up to [overflow]. */
    var scroll = 0f
        set(value) {
            if (value == field || (value > 0 && value < overflow && abs(value - field) < 0.25f)) return
            field = value
            invalidate()
        }

    val overflow get() = max(0f, shownWidth - (width - 2 * reach))

    /** How far the edge spreads around the text. */
    private val reach get() = fill.textSize * 0.35f

    fun style(size: Float, color: Int) {
        fill.textSize = size
        this.color = color
        requestLayout()
        fit()
    }

    /** Colors the words sung by [position], and keeps the one being sung in view. */
    fun sing(words: List<LyricMark>, position: Long) {
        val next = words.indexOfFirst { it.time > position }
        sung = when (next) {
            -1 -> shownWidth
            0 -> 0f
            else -> {
                val from = words[next - 1]
                val to = words[next]
                val start = widthTo(from.at)
                start + (widthTo(to.at) - start) * (position - from.time) / (to.time - from.time)
            }
        }
        scroll = (sung - (width - 2 * reach) / 2).coerceIn(0f, overflow)
    }

    private fun widthTo(at: Int) = fill.measureText(text, 0, min(at, text.length))

    private fun fit() {
        shown = text
        shownWidth = fill.measureText(text)
        if (ellipsize && overflow > 0) {
            shown = TextUtils.ellipsize(text, fill, max(0f, width - 2 * reach), TextUtils.TruncateAt.END)
                .toString()
            shownWidth = fill.measureText(shown)
        }
        rightToLeft = TextDirectionHeuristics.FIRSTSTRONG_LTR.isRtl(shown, 0, shown.length)
        sung = 0f
        scroll = 0f
        edge = null
        invalidate()
    }

    override fun onSizeChanged(width: Int, height: Int, oldWidth: Int, oldHeight: Int) {
        if (width != oldWidth) fit()
    }

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        val metrics = fill.fontMetrics
        val height = (metrics.descent - metrics.ascent + 0.2f * fill.textSize).roundToInt()
        setMeasuredDimension(MeasureSpec.getSize(widthSpec), height)
    }

    private fun drawEdge(maxWidth: Int): Bitmap {
        val metrics = fill.fontMetrics
        val size = fill.textSize
        val bitmap = Bitmap.createBitmap(
            ceil(shownWidth + 2 * reach).toInt().coerceIn(1, maxWidth),
            ceil(metrics.descent - metrics.ascent + 2 * reach).toInt(),
            Bitmap.Config.ALPHA_8,
        )
        val canvas = Canvas(bitmap)
        val stroke = TextPaint(fill).apply {
            style = Paint.Style.STROKE
            strokeJoin = Paint.Join.ROUND
            strokeWidth = size * 0.26f
            maskFilter = BlurMaskFilter(size * 0.15f, BlurMaskFilter.Blur.NORMAL)
            color = Color.BLACK
            alpha = 0xCC
        }
        canvas.drawText(shown, reach, reach - metrics.ascent, stroke)
        stroke.apply {
            strokeWidth = max(size * 0.09f, 2f)
            maskFilter = null
            alpha = 0xBF
        }
        canvas.drawText(shown, reach, reach - metrics.ascent, stroke)
        return bitmap
    }

    override fun onDraw(canvas: Canvas) {
        if (shown.isEmpty()) return
        val overflow = overflow
        val x = when {
            overflow == 0f -> ((width - shownWidth) / 2).roundToInt().toFloat()
            rightToLeft -> reach - overflow + scroll
            else -> reach - scroll
        }
        val ascent = fill.fontMetrics.ascent
        val baseline = (0.1f * fill.textSize - ascent).roundToInt().toFloat()
        val edge = edge ?: drawEdge(canvas.maximumBitmapWidth).also { edge = it }
        canvas.save()
        canvas.clipRect(0f, -reach, width.toFloat(), height + reach)
        canvas.drawBitmap(edge, x - reach, baseline + ascent - reach, edgePaint)
        if (sung < shownWidth) {
            fill.color = Color.WHITE
            canvas.drawText(shown, x, baseline, fill)
        }
        if (sung > 0) {
            if (sung < shownWidth) {
                val from = if (rightToLeft) x + shownWidth - sung else x - reach
                val to = if (rightToLeft) x + shownWidth + reach else x + sung
                canvas.clipRect(from, -reach, to, height + reach)
            }
            fill.color = color
            canvas.drawText(shown, x, baseline, fill)
        }
        canvas.restore()
    }
}
