package com.example.btok

import android.graphics.PointF
import kotlin.math.hypot

/**
 * Direct transliteration of final_pred.py's predict()/disambiguation logic (the ~35 landmark-geometry
 * rule blocks that refine the CNN's 8-group prediction down to a specific letter, plus the
 * space/next/backspace pose detection). Landmarks are the 21 MediaPipe hand points (0=wrist,
 * 1-4=thumb, 5-8=index, 9-12=middle, 13-16=ring, 17-20=pinky -- same topology cvzone/MediaPipe Hands
 * used), in pixel coordinates relative to the hand crop (matching final_pred.py's self.pts).
 *
 * Returns one of: a single letter "A".."Z", a single space " ", the literal "next", the literal
 * "Backspace", or "" if no stable gesture was recognized this frame.
 */
object LetterDisambiguator {

    private fun distance(a: PointF, b: PointF): Double =
        hypot((a.x - b.x).toDouble(), (a.y - b.y).toDouble())

    fun disambiguate(ch1In: Int, ch2: Int, pts: List<PointF>): String {
        var group = ch1In
        val pl = ch1In to ch2

        fun `in`(vararg pairs: Pair<Int, Int>) = pl in pairs

        // --- 8-group refinement rules, transliterated in source order (plain sequential ifs, not elif) ---

        if (`in`(5 to 2, 5 to 3, 3 to 5, 3 to 6, 3 to 0, 3 to 2, 6 to 4, 6 to 1, 6 to 2, 6 to 6, 6 to 7, 6 to 0,
                6 to 5, 4 to 1, 1 to 0, 1 to 1, 6 to 3, 1 to 6, 5 to 6, 5 to 1, 4 to 5, 1 to 4, 1 to 5, 2 to 0,
                2 to 6, 4 to 6, 1 to 0, 5 to 7, 1 to 6, 6 to 1, 7 to 6, 2 to 5, 7 to 1, 5 to 4, 7 to 0, 7 to 5, 7 to 2)
        ) {
            if (pts[6].y < pts[8].y && pts[10].y < pts[12].y && pts[14].y < pts[16].y && pts[18].y < pts[20].y) group = 0
        }

        if (`in`(2 to 2, 2 to 1)) {
            if (pts[5].x < pts[4].x) group = 0
        }

        if (`in`(0 to 0, 0 to 6, 0 to 2, 0 to 5, 0 to 1, 0 to 7, 5 to 2, 7 to 6, 7 to 1)) {
            if (pts[0].x > pts[8].x && pts[0].x > pts[4].x && pts[0].x > pts[12].x && pts[0].x > pts[16].x &&
                pts[0].x > pts[20].x && pts[5].x > pts[4].x
            ) group = 2
        }

        if (`in`(6 to 0, 6 to 6, 6 to 2)) {
            if (distance(pts[8], pts[16]) < 52) group = 2
        }

        if (`in`(1 to 4, 1 to 5, 1 to 6, 1 to 3, 1 to 0)) {
            if (pts[6].y > pts[8].y && pts[14].y < pts[16].y && pts[18].y < pts[20].y &&
                pts[0].x < pts[8].x && pts[0].x < pts[12].x && pts[0].x < pts[16].x && pts[0].x < pts[20].x
            ) group = 3
        }

        if (`in`(4 to 6, 4 to 1, 4 to 5, 4 to 3, 4 to 7)) {
            if (pts[4].x > pts[0].x) group = 3
        }

        if (`in`(5 to 3, 5 to 0, 5 to 7, 5 to 4, 5 to 2, 5 to 1, 5 to 5)) {
            if (pts[2].y + 15 < pts[16].y) group = 3
        }

        if (`in`(6 to 4, 6 to 1, 6 to 2)) {
            if (distance(pts[4], pts[11]) > 55) group = 4
        }

        if (`in`(1 to 4, 1 to 6, 1 to 1)) {
            if (distance(pts[4], pts[11]) > 50 &&
                pts[6].y > pts[8].y && pts[10].y < pts[12].y && pts[14].y < pts[16].y && pts[18].y < pts[20].y
            ) group = 4
        }

        if (`in`(3 to 6, 3 to 4)) {
            if (pts[4].x < pts[0].x) group = 4
        }

        if (`in`(2 to 2, 2 to 5, 2 to 4)) {
            if (pts[1].x < pts[12].x) group = 4
        }

        if (`in`(3 to 6, 3 to 5, 3 to 4)) {
            if ((pts[6].y > pts[8].y && pts[10].y < pts[12].y && pts[14].y < pts[16].y && pts[18].y < pts[20].y) &&
                pts[4].y > pts[10].y
            ) group = 5
        }

        if (`in`(3 to 2, 3 to 1, 3 to 6)) {
            if (pts[4].y + 17 > pts[8].y && pts[4].y + 17 > pts[12].y && pts[4].y + 17 > pts[16].y &&
                pts[4].y + 17 > pts[20].y
            ) group = 5
        }

        if (`in`(4 to 4, 4 to 5, 4 to 2, 7 to 5, 7 to 6, 7 to 0)) {
            if (pts[4].x > pts[0].x) group = 5
        }

        if (`in`(0 to 2, 0 to 6, 0 to 1, 0 to 5, 0 to 0, 0 to 7, 0 to 4, 0 to 3, 2 to 7)) {
            if (pts[0].x < pts[8].x && pts[0].x < pts[12].x && pts[0].x < pts[16].x && pts[0].x < pts[20].x) group = 5
        }

        if (`in`(5 to 7, 5 to 2, 5 to 6)) {
            if (pts[3].x < pts[0].x) group = 7
        }

        if (`in`(4 to 6, 4 to 2, 4 to 4, 4 to 1, 4 to 5, 4 to 7)) {
            if (pts[6].y < pts[8].y) group = 7
        }

        if (`in`(6 to 7, 0 to 7, 0 to 1, 0 to 0, 6 to 4, 6 to 6, 6 to 5, 6 to 1)) {
            if (pts[18].y > pts[20].y) group = 7
        }

        if (`in`(0 to 4, 0 to 2, 0 to 3, 0 to 1, 0 to 6)) {
            if (pts[5].x > pts[16].x) group = 6
        }

        if (`in`(7 to 2)) {
            if (pts[18].y < pts[20].y && pts[8].y < pts[10].y) group = 6
        }

        if (`in`(2 to 1, 2 to 2, 2 to 6, 2 to 7, 2 to 0)) {
            if (distance(pts[8], pts[16]) > 50) group = 6
        }

        if (`in`(4 to 6, 4 to 2, 4 to 1, 4 to 4)) {
            if (distance(pts[4], pts[11]) < 60) group = 6
        }

        if (`in`(1 to 4, 1 to 6, 1 to 0, 1 to 2)) {
            if (pts[5].x - pts[4].x - 15 > 0) group = 6
        }

        if (`in`(5 to 0, 5 to 1, 5 to 4, 5 to 5, 5 to 6, 6 to 1, 7 to 6, 0 to 2, 7 to 1, 7 to 4, 6 to 6, 7 to 2,
                6 to 3, 6 to 4, 7 to 5)
        ) {
            if (pts[6].y > pts[8].y && pts[10].y > pts[12].y && pts[14].y > pts[16].y && pts[18].y > pts[20].y) group = 1
        }

        if (`in`(6 to 1, 6 to 0, 0 to 3, 6 to 4, 2 to 2, 0 to 6, 6 to 2, 7 to 6, 4 to 6, 4 to 1, 4 to 2, 0 to 2,
                7 to 1, 7 to 4, 6 to 6, 7 to 2, 7 to 5)
        ) {
            if (pts[6].y < pts[8].y && pts[10].y > pts[12].y && pts[14].y > pts[16].y && pts[18].y > pts[20].y) group = 1
        }

        if (`in`(6 to 1, 6 to 0, 4 to 2, 4 to 1, 4 to 6, 4 to 4)) {
            if (pts[10].y > pts[12].y && pts[14].y > pts[16].y && pts[18].y > pts[20].y) group = 1
        }

        if (`in`(5 to 0, 3 to 4, 3 to 0, 3 to 1, 3 to 5, 5 to 5, 5 to 4, 5 to 1, 7 to 6)) {
            if ((pts[6].y > pts[8].y && pts[10].y < pts[12].y && pts[14].y < pts[16].y && pts[18].y < pts[20].y) &&
                pts[2].x < pts[0].x && pts[4].y > pts[14].y
            ) group = 1
        }

        if (`in`(4 to 1, 4 to 2, 4 to 4)) {
            if (distance(pts[4], pts[11]) < 50 &&
                pts[6].y > pts[8].y && pts[10].y < pts[12].y && pts[14].y < pts[16].y && pts[18].y < pts[20].y
            ) group = 1
        }

        if (`in`(3 to 4, 3 to 0, 3 to 1, 3 to 5, 3 to 6)) {
            if ((pts[6].y > pts[8].y && pts[10].y < pts[12].y && pts[14].y < pts[16].y && pts[18].y < pts[20].y) &&
                pts[2].x < pts[0].x && pts[14].y < pts[4].y
            ) group = 1
        }

        if (`in`(6 to 6, 6 to 4, 6 to 1, 6 to 2)) {
            if (pts[5].x - pts[4].x - 15 < 0) group = 1
        }

        if (`in`(5 to 4, 5 to 5, 5 to 1, 0 to 3, 0 to 7, 5 to 0, 0 to 2, 6 to 2, 7 to 5, 7 to 1, 7 to 6, 7 to 7)) {
            if (pts[6].y < pts[8].y && pts[10].y < pts[12].y && pts[14].y < pts[16].y && pts[18].y > pts[20].y) group = 1
        }

        if (`in`(1 to 5, 1 to 7, 1 to 1, 1 to 6, 1 to 3, 1 to 0)) {
            if (pts[4].x < pts[5].x + 15 &&
                (pts[6].y < pts[8].y && pts[10].y < pts[12].y && pts[14].y < pts[16].y && pts[18].y > pts[20].y)
            ) group = 7
        }

        if (`in`(5 to 5, 5 to 0, 5 to 4, 5 to 1, 4 to 6, 4 to 1, 7 to 6, 3 to 0, 3 to 5)) {
            if ((pts[6].y > pts[8].y && pts[10].y > pts[12].y && pts[14].y < pts[16].y && pts[18].y < pts[20].y) &&
                pts[4].y > pts[14].y
            ) group = 1
        }

        if (`in`(3 to 5, 3 to 0, 3 to 6, 5 to 1, 4 to 1, 2 to 0, 5 to 0, 5 to 5)) {
            val fg = 13
            if (!(pts[0].x + fg < pts[8].x && pts[0].x + fg < pts[12].x && pts[0].x + fg < pts[16].x && pts[0].x + fg < pts[20].x) &&
                !(pts[0].x > pts[8].x && pts[0].x > pts[12].x && pts[0].x > pts[16].x && pts[0].x > pts[20].x) &&
                distance(pts[4], pts[11]) < 50
            ) group = 1
        }

        if (`in`(5 to 0, 5 to 5, 0 to 1)) {
            if (pts[6].y > pts[8].y && pts[10].y > pts[12].y && pts[14].y > pts[16].y) group = 1
        }

        // --- group -> letter mapping ---

        var group1Unresolved = false
        var letter: String = when (group) {
            0 -> {
                var l = "S"
                if (pts[4].x < pts[6].x && pts[4].x < pts[10].x && pts[4].x < pts[14].x && pts[4].x < pts[18].x) l = "A"
                if (pts[4].x > pts[6].x && pts[4].x < pts[10].x && pts[4].x < pts[14].x && pts[4].x < pts[18].x &&
                    pts[4].y < pts[14].y && pts[4].y < pts[18].y
                ) l = "T"
                if (pts[4].y > pts[8].y && pts[4].y > pts[12].y && pts[4].y > pts[16].y && pts[4].y > pts[20].y) l = "E"
                if (pts[4].x > pts[6].x && pts[4].x > pts[10].x && pts[4].x > pts[14].x && pts[4].y < pts[18].y) l = "M"
                if (pts[4].x > pts[6].x && pts[4].x > pts[10].x && pts[4].y < pts[18].y && pts[4].y < pts[14].y) l = "N"
                l
            }
            2 -> if (distance(pts[12], pts[4]) > 42) "C" else "O"
            3 -> if (distance(pts[8], pts[12]) > 72) "G" else "H"
            7 -> if (distance(pts[8], pts[4]) > 42) "Y" else "J"
            4 -> "L"
            6 -> "X"
            5 -> {
                if (pts[4].x > pts[12].x && pts[4].x > pts[16].x && pts[4].x > pts[20].x) {
                    if (pts[8].y < pts[5].y) "Z" else "Q"
                } else "P"
            }
            1 -> {
                var l: String? = null
                if (pts[6].y > pts[8].y && pts[10].y > pts[12].y && pts[14].y > pts[16].y && pts[18].y > pts[20].y) l = "B"
                if (pts[6].y > pts[8].y && pts[10].y < pts[12].y && pts[14].y < pts[16].y && pts[18].y < pts[20].y) l = "D"
                if (pts[6].y < pts[8].y && pts[10].y > pts[12].y && pts[14].y > pts[16].y && pts[18].y > pts[20].y) l = "F"
                if (pts[6].y < pts[8].y && pts[10].y < pts[12].y && pts[14].y < pts[16].y && pts[18].y > pts[20].y) l = "I"
                if (pts[6].y > pts[8].y && pts[10].y > pts[12].y && pts[14].y > pts[16].y && pts[18].y < pts[20].y) l = "W"
                if (pts[6].y > pts[8].y && pts[10].y > pts[12].y && pts[14].y < pts[16].y && pts[18].y < pts[20].y &&
                    pts[4].y < pts[9].y
                ) l = "K"
                if ((distance(pts[8], pts[12]) - distance(pts[6], pts[10])) < 8 &&
                    (pts[6].y > pts[8].y && pts[10].y > pts[12].y && pts[14].y < pts[16].y && pts[18].y < pts[20].y)
                ) l = "U"
                if ((distance(pts[8], pts[12]) - distance(pts[6], pts[10])) >= 8 &&
                    (pts[6].y > pts[8].y && pts[10].y > pts[12].y && pts[14].y < pts[16].y && pts[18].y < pts[20].y) &&
                    pts[4].y > pts[9].y
                ) l = "V"
                if (pts[8].x > pts[12].x &&
                    (pts[6].y > pts[8].y && pts[10].y > pts[12].y && pts[14].y < pts[16].y && pts[18].y < pts[20].y)
                ) l = "R"
                // final_pred.py leaves ch1 as the raw int 1 here if none of the above matched, which
                // later causes a str+int crash if ever committed to the sentence. We treat it as
                // "no stable letter this frame" instead of reproducing that crash.
                if (l == null) group1Unresolved = true
                l ?: ""
            }
            else -> ""
        }

        // --- space / next / backspace pose detection (must mutate `letter` sequentially, exactly
        //     as final_pred.py mutates ch1 in place -- later checks see the already-updated value) ---

        if (group1Unresolved || letter in listOf("E", "S", "X", "Y", "B")) {
            if (pts[6].y > pts[8].y && pts[10].y < pts[12].y && pts[14].y < pts[16].y && pts[18].y > pts[20].y) {
                letter = " "
            }
        }

        if (letter == "E" || letter == "Y" || letter == "B") {
            if (pts[4].x < pts[5].x &&
                pts[6].y > pts[8].y && pts[10].y > pts[12].y && pts[14].y > pts[16].y && pts[18].y > pts[20].y
            ) {
                letter = "next"
            }
        }

        // final_pred.py's guard here was `if ch1=='Next' or 'B' or 'C' or 'H' or 'F' or 'X':` -- due to
        // Python truthiness of non-empty string literals this is unconditionally true every frame, so
        // this Backspace-pose check really does run on every frame in the shipped app. Preserved as
        // unconditional here to match that actual (buggy but shipped) behavior rather than the
        // evidently-intended `ch1 in [...]` check.
        if (pts[0].x > pts[8].x && pts[0].x > pts[12].x && pts[0].x > pts[16].x && pts[0].x > pts[20].x &&
            pts[4].y < pts[8].y && pts[4].y < pts[12].y && pts[4].y < pts[16].y && pts[4].y < pts[20].y &&
            pts[4].y < pts[6].y && pts[4].y < pts[10].y && pts[4].y < pts[14].y && pts[4].y < pts[18].y
        ) {
            letter = "Backspace"
        }

        // final_pred.py also checks `ch1=="  "` (double space) here, but ch1 is never actually assigned
        // that literal two-space string anywhere -- that branch is dead code in the source, so it's not
        // ported. A single space still reaches the sentence normally via the space pose above + "next".

        if (group1Unresolved && letter.isEmpty()) return ""
        return letter
    }
}
