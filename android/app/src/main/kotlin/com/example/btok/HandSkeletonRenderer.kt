package com.example.btok

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PointF

/**
 * Ports final_pred.py's skeleton-drawing step: renders 21 hand landmarks (crop-relative
 * pixel coordinates) onto a blank 400x400 canvas as the exact image representation the
 * cnn8grps_rad1_model was trained on (green connective lines, red landmark dots).
 */
object HandSkeletonRenderer {
    private const val CANVAS_SIZE = 400

    private val FINGER_CHAINS = listOf(
        intArrayOf(0, 1, 2, 3, 4),
        intArrayOf(5, 6, 7, 8),
        intArrayOf(9, 10, 11, 12),
        intArrayOf(13, 14, 15, 16),
        intArrayOf(17, 18, 19, 20)
    )

    private val PALM_CONNECTORS = listOf(
        5 to 9, 9 to 13, 13 to 17, 0 to 5, 0 to 17
    )

    // final_pred.py draws via cv2 on a cv2.imread'd (BGR) array with BGR tuples (0,255,0)/(0,0,255);
    // these are plain green/red so the RGB-vs-BGR channel order doesn't affect these two colors.
    private val LINE_PAINT = Paint().apply {
        color = Color.rgb(0, 255, 0)
        strokeWidth = 3f
        style = Paint.Style.STROKE
    }
    private val DOT_PAINT = Paint().apply {
        color = Color.rgb(255, 0, 0)
        strokeWidth = 1f
        style = Paint.Style.STROKE
    }

    /**
     * @param landmarks 21 points, in pixel coordinates relative to the hand crop (NOT the full frame).
     * @param bboxW/@param bboxH the *original* (pre-padding) hand bounding-box width/height used by
     *        final_pred.py to compute the centering offset -- intentionally not the padded crop size.
     */
    fun drawSkeleton(landmarks: List<PointF>, bboxW: Int, bboxH: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(CANVAS_SIZE, CANVAS_SIZE, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(Color.WHITE)

        val offsetX = ((CANVAS_SIZE - bboxW) / 2) - 15
        val offsetY = ((CANVAS_SIZE - bboxH) / 2) - 15
        fun shifted(i: Int) = PointF(landmarks[i].x + offsetX, landmarks[i].y + offsetY)

        for (chain in FINGER_CHAINS) {
            for (i in 0 until chain.size - 1) {
                val a = shifted(chain[i])
                val b = shifted(chain[i + 1])
                canvas.drawLine(a.x, a.y, b.x, b.y, LINE_PAINT)
            }
        }
        for ((a, b) in PALM_CONNECTORS) {
            val p1 = shifted(a)
            val p2 = shifted(b)
            canvas.drawLine(p1.x, p1.y, p2.x, p2.y, LINE_PAINT)
        }
        for (i in 0 until 21) {
            val p = shifted(i)
            canvas.drawCircle(p.x, p.y, 2f, DOT_PAINT)
        }
        return bitmap
    }
}
