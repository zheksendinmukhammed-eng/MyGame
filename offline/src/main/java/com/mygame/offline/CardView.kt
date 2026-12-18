package com.mygame.offline

import android.content.Context
import android.util.AttributeSet
import android.widget.ImageView
import androidx.appcompat.widget.AppCompatImageView
import com.mygame.offline.game.Card
import com.mygame.offline.game.Rank
import com.mygame.offline.game.Suit

class CardView @JvmOverloads constructor(
    context: Context,
    attrs: AttributeSet? = null
) : AppCompatImageView(context, attrs) {

    var card: Card? = null
        set(value) {
            field = value
            scaleType = ImageView.ScaleType.FIT_CENTER
            if (value == null) {
                setImageResource(R.drawable.back1_small)
                contentDescription = context.getString(R.string.card_hidden)
            } else {
                setImageResource(drawableFor(value))
                contentDescription = value.rank.display + value.suitSymbol
            }
        }

    private fun drawableFor(card: Card): Int {
        val suitLetter = when (card.suit) {
            Suit.SPADES -> "s"
            Suit.HEARTS -> "h"
            Suit.DIAMONDS -> "d"
            Suit.CLUBS -> "c"
        }
        val rankCode = when (card.rank) {
            Rank.ACE -> "1"
            Rank.JACK -> "j"
            Rank.QUEEN -> "q"
            Rank.KING -> "k"
            else -> card.rank.display
        }
        val id = context.resources.getIdentifier(
            suitLetter + rankCode, "drawable", context.packageName
        )
        return if (id != 0) id else R.drawable.back1_small
    }
}
