package com.mygame.blackjack

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.util.AttributeSet
import android.view.View
import com.mygame.blackjack.game.Card

class CardView @JvmOverloads constructor(
    context: Context,
    attrs: AttributeSet? = null
) : View(context, attrs) {

    var card: Card? = null
        set(value) {
            field = value
            contentDescription = value?.let { it.rank.display + it.suitSymbol }
            invalidate()
        }

    private val facePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        style = Paint.Style.FILL
    }
    private val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.parseColor("#37474F")
        style = Paint.Style.STROKE
        strokeWidth = 3f
    }
    private val redPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#C62828") }
    private val blackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#212121") }
    private val cornerRadius = 16f

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val w = width.toFloat()
        val h = height.toFloat()
        canvas.drawRoundRect(RectF(0f, 0f, w, h), cornerRadius, cornerRadius, facePaint)
        canvas.drawRoundRect(RectF(2f, 2f, w - 2f, h - 2f), cornerRadius, cornerRadius, borderPaint)

        val current = card ?: return
        val paint = if (current.isRed) redPaint else blackPaint
        val rankSize = h * 0.30f
        val suitSize = h * 0.34f

        val rankPaint = Paint(paint).apply { textSize = rankSize; textAlign = Paint.Align.CENTER }
        val suitPaint = Paint(paint).apply { textSize = suitSize; textAlign = Paint.Align.CENTER }

        val cx = w / 2f
        canvas.drawText(current.rank.display, cx, h * 0.34f, rankPaint)
        canvas.drawText(current.suitSymbol, cx, h * 0.72f, suitPaint)
        canvas.save()
        canvas.rotate(180f, cx, h / 2f)
        canvas.drawText(current.rank.display, cx, h * 0.34f, rankPaint)
        canvas.drawText(current.suitSymbol, cx, h * 0.72f, suitPaint)
        canvas.restore()
    }
}
