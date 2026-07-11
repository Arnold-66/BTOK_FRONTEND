package com.example.btok

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageFormat
import android.graphics.Matrix
import android.graphics.Rect
import android.graphics.YuvImage
import androidx.camera.core.ImageProxy
import java.io.ByteArrayOutputStream

object ImageUtils {
    /**
     * Converts a CameraX YUV_420_888 ImageProxy to an upright, HORIZONTALLY MIRRORED Bitmap.
     * Uses the standard NV21-repack + YuvImage JPEG round-trip since it works reliably
     * across devices without depending on newer/experimental CameraX bitmap-conversion APIs.
     *
     * The mirror is unconditional and load-bearing: final_pred.py runs cv2.flip(frame, 1) before
     * any detection, and the CNN was trained on right-hand signs seen through that flipped
     * (selfie-view) frame. CameraX analysis frames arrive UNMIRRORED for both lenses, so without
     * this flip the model sees left-hand chirality and accuracy collapses.
     */
    fun imageProxyToBitmap(imageProxy: ImageProxy): Bitmap {
        // CameraX's native YUV->ARGB conversion (C++, stride-aware) -- much faster than the old
        // NV21 + JPEG round-trip, which cost tens of ms per frame and capped the pipeline at a
        // few fps. The JPEG path is kept only as a fallback for exotic devices.
        val bitmap = try {
            imageProxy.toBitmap()
        } catch (_: Throwable) {
            decodeViaJpeg(imageProxy)
        }

        val rotation = imageProxy.imageInfo.rotationDegrees
        val matrix = Matrix().apply {
            if (rotation != 0) postRotate(rotation.toFloat())
            // cv2.flip(frame, 1) equivalent -- applied after rotation so the upright image
            // is what gets mirrored.
            postScale(-1f, 1f)
        }
        return Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
    }

    private fun decodeViaJpeg(imageProxy: ImageProxy): Bitmap {
        val nv21 = yuv420ToNv21(imageProxy)
        val yuvImage = YuvImage(nv21, ImageFormat.NV21, imageProxy.width, imageProxy.height, null)
        val out = ByteArrayOutputStream()
        yuvImage.compressToJpeg(Rect(0, 0, imageProxy.width, imageProxy.height), 90, out)
        val bytes = out.toByteArray()
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
    }

    /**
     * Repacks YUV_420_888 planes into NV21, honoring each plane's rowStride/pixelStride.
     * A naive buffer concatenation only works when rowStride == width (no padding) -- common at
     * 640x480 but NOT at 1280x720, where padded rows silently garble every frame and hand
     * detection finds nothing.
     */
    private fun yuv420ToNv21(image: ImageProxy): ByteArray {
        val width = image.width
        val height = image.height
        val ySize = width * height
        val nv21 = ByteArray(ySize + 2 * (ySize / 4))

        val yPlane = image.planes[0]
        val yBuffer = yPlane.buffer
        var pos = 0
        if (yPlane.rowStride == width && yPlane.pixelStride == 1) {
            yBuffer.position(0)
            yBuffer.get(nv21, 0, ySize)
            pos = ySize
        } else {
            for (row in 0 until height) {
                yBuffer.position(row * yPlane.rowStride)
                yBuffer.get(nv21, pos, width)
                pos += width
            }
        }

        // NV21 chroma layout is interleaved VU pairs.
        val uPlane = image.planes[1]
        val vPlane = image.planes[2]
        val uBuffer = uPlane.buffer
        val vBuffer = vPlane.buffer
        val chromaHeight = height / 2
        val chromaWidth = width / 2
        for (row in 0 until chromaHeight) {
            for (col in 0 until chromaWidth) {
                nv21[pos++] = vBuffer.get(row * vPlane.rowStride + col * vPlane.pixelStride)
                nv21[pos++] = uBuffer.get(row * uPlane.rowStride + col * uPlane.pixelStride)
            }
        }
        return nv21
    }
}
