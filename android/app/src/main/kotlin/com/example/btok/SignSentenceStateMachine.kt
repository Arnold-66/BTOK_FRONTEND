package com.example.btok

sealed class CommitEvent {
    data class Append(val value: String) : CommitEvent()
    object Backspace : CommitEvent()
}

/**
 * Ports final_pred.py's commit/debounce logic: a per-frame classified symbol (a letter, " ", "next",
 * "Backspace", or "" for no stable gesture) is buffered into a 10-slot ring (ten_prev_char). Only when
 * the "next" gesture is held does the symbol from 2 frames earlier get committed to the sentence --
 * this is what avoids capturing the transition frame between gestures.
 */
class SignSentenceStateMachine {
    private val tenPrevChar = MutableList(10) { " " }
    private var prevChar: String = ""
    private var count = -1

    fun process(rawSymbol: String): CommitEvent? {
        var event: CommitEvent? = null

        if (rawSymbol == "next" && prevChar != "next") {
            val lookback2 = tenPrevChar[Math.floorMod(count - 2, 10)]
            event = if (lookback2 != "next") {
                if (lookback2 == "Backspace") CommitEvent.Backspace else CommitEvent.Append(lookback2)
            } else {
                val lookback0 = tenPrevChar[Math.floorMod(count, 10)]
                if (lookback0 != "Backspace") CommitEvent.Append(lookback0) else null
            }
        }

        prevChar = rawSymbol
        count += 1
        tenPrevChar[Math.floorMod(count, 10)] = rawSymbol
        return event
    }
}
