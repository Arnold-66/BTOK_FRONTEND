package com.example.btok

import android.content.Context
import android.graphics.Bitmap
import org.tensorflow.lite.Interpreter
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.MappedByteBuffer
import java.nio.channels.FileChannel

/**
 * Wraps the cnn8grps_rad1_model.tflite classifier converted from the desktop app's Keras model.
 * Mirrors final_pred.py's predict(): feeds the raw 400x400x3 skeleton image (no /255 normalization --
 * the source model was trained on raw 0-255 pixel values) and returns the top-2 group indices
 * (ch1, ch2), matching the argmax/zero-out/argmax-again logic. The unused third argmax (ch3) from
 * the source is not needed and is dropped.
 */
class GestureClassifier(context: Context) {
    // Multi-threaded inference: the 400x400x3 conv net is the single most expensive step in the
    // frame pipeline, and the default single-threaded interpreter throttled the whole loop.
    private val interpreter: Interpreter = Interpreter(
        loadModelFile(context),
        Interpreter.Options().apply {
            setNumThreads(Runtime.getRuntime().availableProcessors().coerceIn(2, 4))
        }
    )

    // final_pred.py's training/inference array comes from cv2 (BGR channel order), so the tensor
    // must be filled as [Blue, Green, Red] per pixel to match what the model was trained on --
    // NOT Android's native RGB order.
    private fun bitmapToByteBuffer(bitmap: Bitmap): ByteBuffer {
        val buffer = ByteBuffer.allocateDirect(4 * 400 * 400 * 3)
        buffer.order(ByteOrder.nativeOrder())
        val pixels = IntArray(400 * 400)
        bitmap.getPixels(pixels, 0, 400, 0, 0, 400, 400)
        for (argb in pixels) {
            val r = (argb shr 16) and 0xFF
            val g = (argb shr 8) and 0xFF
            val b = argb and 0xFF
            buffer.putFloat(b.toFloat())
            buffer.putFloat(g.toFloat())
            buffer.putFloat(r.toFloat())
        }
        buffer.rewind()
        return buffer
    }

    fun classifyGroups(skeleton: Bitmap): Pair<Int, Int> {
        val input = bitmapToByteBuffer(skeleton)
        val output = Array(1) { FloatArray(8) }
        interpreter.run(input, output)

        val prob = output[0].copyOf()
        val ch1 = prob.indices.maxByOrNull { prob[it] }!!
        prob[ch1] = 0f
        val ch2 = prob.indices.maxByOrNull { prob[it] }!!
        return ch1 to ch2
    }

    fun close() = interpreter.close()

    private fun loadModelFile(context: Context): MappedByteBuffer {
        val assetFileDescriptor = context.assets.openFd("cnn8grps_rad1_model.tflite")
        val inputStream = assetFileDescriptor.createInputStream()
        val fileChannel = inputStream.channel
        return fileChannel.map(
            FileChannel.MapMode.READ_ONLY,
            assetFileDescriptor.startOffset,
            assetFileDescriptor.declaredLength
        )
    }
}
