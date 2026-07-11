package com.example.btok

import android.content.Context
import android.graphics.Bitmap
import android.graphics.PointF
import android.util.Log
import android.util.Size
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.handlandmarker.HandLandmarker
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong

data class SignResult(val type: String, val value: String)

/**
 * Owns the native camera-frame -> hand-landmark -> classification -> committed-letter pipeline,
 * mirroring final_pred.py end to end. CameraX is the sole camera owner: Preview (rendered via a
 * PlatformView-hosted PreviewView) and ImageAnalysis are bound together in one session so there's
 * no conflict with a second consumer of the camera.
 *
 * Like final_pred.py, detection is TWO-PASS: pass 1 locates the hand in the full frame (hd), then
 * MediaPipe runs again on the padded hand crop (hd2). The second pass is what gives the desktop
 * app its landmark precision -- MediaPipe internally downscales its input, so detecting on a crop
 * where the hand fills the image yields far more accurate landmarks than reusing full-frame ones.
 * The letter rules (e.g. U vs V, an 8px difference) need that precision, and the crop-pass
 * coordinates are also in the same pixel regime the rules' absolute thresholds were tuned for.
 */
class SignLanguageEngine(
    private val context: Context,
    private val onResult: (SignResult) -> Unit,
    // Called every processed frame with the 400x400 skeleton canvas (JPEG bytes) that was fed to
    // the CNN, plus the raw per-frame symbol -- lets the UI show live landmark tracing like the
    // desktop app's skeleton panel.
    private val onSkeleton: ((ByteArray, String) -> Unit)? = null
) {
    companion object {
        private const val TAG = "SignLanguageEngine"
        // final_pred.py's fixed padding (px) added around the detected hand bounding box before crop.
        private const val CROP_OFFSET = 29
    }

    private var cameraProvider: ProcessCameraProvider? = null
    // Two independent landmarkers in VIDEO (tracking) mode, matching cvzone's HandDetector
    // (staticMode=False) on desktop: after the first detection, MediaPipe tracks the hand
    // instead of re-running the expensive palm detector every frame -- much faster and the
    // landmarks are temporally smoothed. Two instances because each pipeline (full frame vs
    // hand crop) needs its own tracking state, exactly like final_pred.py's hd and hd2.
    private var fullLandmarker: HandLandmarker? = null
    private var cropLandmarker: HandLandmarker? = null
    private val fullTsMs = AtomicLong(0)
    private val cropTsMs = AtomicLong(0)
    private var classifier: GestureClassifier? = null
    private val stateMachine = SignSentenceStateMachine()
    private val analysisExecutor = Executors.newSingleThreadExecutor()

    private var currentLifecycleOwner: LifecycleOwner? = null
    private var currentPreviewView: PreviewView? = null
    private var currentSelector: CameraSelector = CameraSelector.DEFAULT_FRONT_CAMERA

    private fun buildLandmarker(): HandLandmarker {
        val baseOptions = BaseOptions.builder()
            .setModelAssetPath("hand_landmarker.task")
            .build()
        val options = HandLandmarker.HandLandmarkerOptions.builder()
            .setBaseOptions(baseOptions)
            .setNumHands(1)
            .setRunningMode(RunningMode.VIDEO)
            .build()
        return HandLandmarker.createFromOptions(context, options)
    }

    private fun ensureMlComponents() {
        if (classifier == null) classifier = GestureClassifier(context)
        if (fullLandmarker == null) fullLandmarker = buildLandmarker()
        if (cropLandmarker == null) cropLandmarker = buildLandmarker()
    }

    fun start(
        lifecycleOwner: LifecycleOwner,
        previewView: PreviewView,
        cameraSelector: CameraSelector = CameraSelector.DEFAULT_FRONT_CAMERA
    ) {
        ensureMlComponents()
        currentLifecycleOwner = lifecycleOwner
        currentPreviewView = previewView
        currentSelector = cameraSelector
        bindCamera()
    }

    fun switchCamera(cameraSelector: CameraSelector) {
        currentSelector = cameraSelector
        bindCamera()
    }

    private fun bindCamera() {
        val lifecycleOwner = currentLifecycleOwner ?: return
        val previewView = currentPreviewView ?: return

        val providerFuture = ProcessCameraProvider.getInstance(context)
        providerFuture.addListener({
            val provider = providerFuture.get()
            cameraProvider = provider

            val preview = Preview.Builder().build().also {
                it.setSurfaceProvider(previewView.surfaceProvider)
            }
            // 720p analysis frames: the default 640x480 makes the first-pass hand detection
            // flaky at arm's length on wide-angle phone lenses.
            val analysis = ImageAnalysis.Builder()
                .setResolutionSelector(
                    ResolutionSelector.Builder()
                        .setResolutionStrategy(
                            ResolutionStrategy(
                                Size(1280, 720),
                                ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER
                            )
                        )
                        .build()
                )
                .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                .build()
            analysis.setAnalyzer(analysisExecutor) { imageProxy -> analyzeFrame(imageProxy) }

            provider.unbindAll()
            provider.bindToLifecycle(lifecycleOwner, currentSelector, preview, analysis)
        }, ContextCompat.getMainExecutor(context))
    }

    fun stop() {
        cameraProvider?.unbindAll()
        cameraProvider = null
        fullLandmarker?.close()
        fullLandmarker = null
        cropLandmarker?.close()
        cropLandmarker = null
        classifier?.close()
        classifier = null
        currentLifecycleOwner = null
        currentPreviewView = null
    }

    private fun analyzeFrame(imageProxy: ImageProxy) {
        val classifierRef = classifier
        if (fullLandmarker == null || cropLandmarker == null || classifierRef == null) {
            imageProxy.close()
            return
        }
        try {
            // Already rotated upright and mirrored (cv2.flip(frame, 1) parity) by ImageUtils.
            val frame = ImageUtils.imageProxyToBitmap(imageProxy)
            processFrame(frame, classifierRef)
        } catch (t: Throwable) {
            // Never let one bad frame kill the analyzer thread -- but always leave evidence.
            Log.e(TAG, "Frame processing failed", t)
        } finally {
            imageProxy.close()
        }
    }

    private fun processFrame(frame: Bitmap, classifierRef: GestureClassifier) {
        // Pass 1 (final_pred.py's `hd`): locate the hand. Runs on a downscaled copy -- landmark
        // coordinates are normalized, so bbox precision is unaffected, and the precise landmarks
        // come from pass 2 anyway. Halving the input roughly quarters the tracking cost.
        val pass1Input = if (frame.width > 640) {
            val s = 640f / frame.width
            Bitmap.createScaledBitmap(frame, 640, (frame.height * s).toInt(), true)
        } else frame
        val fullResult = fullLandmarker!!.detectForVideo(
            BitmapImageBuilder(pass1Input).build(),
            fullTsMs.addAndGet(33)
        )
        if (fullResult.landmarks().isEmpty()) return

        val fullPts = fullResult.landmarks()[0].map {
            PointF(it.x() * frame.width, it.y() * frame.height)
        }
        val minX = fullPts.minOf { it.x }.toInt()
        val maxX = fullPts.maxOf { it.x }.toInt()
        val minY = fullPts.minOf { it.y }.toInt()
        val maxY = fullPts.maxOf { it.y }.toInt()
        // Pre-padding bbox size: final_pred.py uses these (not the padded crop size) for the
        // skeleton centering offsets.
        val bboxW = (maxX - minX).coerceAtLeast(1)
        val bboxH = (maxY - minY).coerceAtLeast(1)

        // Padded crop (bbox + CROP_OFFSET on all sides), clamped to the frame.
        val cropX = (minX - CROP_OFFSET).coerceAtLeast(0)
        val cropY = (minY - CROP_OFFSET).coerceAtLeast(0)
        val cropRight = (maxX + CROP_OFFSET).coerceAtMost(frame.width)
        val cropBottom = (maxY + CROP_OFFSET).coerceAtMost(frame.height)
        val cropW = cropRight - cropX
        val cropH = cropBottom - cropY
        if (cropW < 20 || cropH < 20) return

        val crop = Bitmap.createBitmap(frame, cropX, cropY, cropW, cropH)

        // Pass 2 (final_pred.py's `hd2`): re-detect on the zoomed crop for precise landmarks in
        // crop-pixel coordinates -- the same regime self.pts is in on desktop.
        val cropResult = cropLandmarker!!.detectForVideo(
            BitmapImageBuilder(crop).build(),
            cropTsMs.addAndGet(33)
        )
        if (cropResult.landmarks().isEmpty()) return
        val cropPts = cropResult.landmarks()[0].map {
            PointF(it.x() * cropW, it.y() * cropH)
        }

        val skeleton = HandSkeletonRenderer.drawSkeleton(cropPts, bboxW, bboxH)
        val (ch1, ch2) = classifierRef.classifyGroups(skeleton)
        val rawSymbol = LetterDisambiguator.disambiguate(ch1, ch2, cropPts)

        // Ship the skeleton even when no stable symbol was recognized -- the live tracing is
        // most useful exactly while the user is still adjusting their hand.
        onSkeleton?.let { cb ->
            val stream = ByteArrayOutputStream()
            skeleton.compress(Bitmap.CompressFormat.JPEG, 80, stream)
            cb(stream.toByteArray(), rawSymbol)
        }

        if (rawSymbol.isEmpty()) return

        when (val event = stateMachine.process(rawSymbol)) {
            is CommitEvent.Append -> onResult(SignResult("letter", event.value))
            is CommitEvent.Backspace -> onResult(SignResult("backspace", ""))
            null -> {}
        }
    }
}
