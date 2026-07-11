package com.example.btok

import android.os.Handler
import android.os.Looper
import androidx.camera.core.CameraSelector
import androidx.camera.view.PreviewView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

private const val CONTROL_CHANNEL = "com.example.btok/sign_control"
private const val EVENT_CHANNEL = "com.example.btok/sign_stream"
private const val CAMERA_PREVIEW_VIEW_TYPE = "com.example.btok/camera_preview"

/**
 * A LifecycleOwner CameraX can bind to that's driven explicitly by the "start"/"stop" method calls
 * from Dart (tied to SignDetectionPage's visibility), rather than the Activity's own lifecycle --
 * plain io.flutter.embedding.android.FlutterActivity does not itself implement LifecycleOwner.
 */
private class SignPipelineLifecycleOwner : LifecycleOwner {
    private val registry = LifecycleRegistry(this)
    override val lifecycle: Lifecycle get() = registry

    init {
        registry.currentState = Lifecycle.State.CREATED
    }

    fun start() {
        registry.currentState = Lifecycle.State.STARTED
    }

    fun stop() {
        registry.currentState = Lifecycle.State.CREATED
    }
}

class MainActivity : FlutterActivity() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val pipelineLifecycleOwner = SignPipelineLifecycleOwner()
    private var signLanguageEngine: SignLanguageEngine? = null
    private var eventSink: EventChannel.EventSink? = null

    // The PlatformView's PreviewView and Dart's "start" call can arrive in either order, so both
    // sides just record readiness and whichever happens second triggers the actual camera bind.
    private var previewView: PreviewView? = null
    private var startRequested = false
    private var currentLensFacing = CameraSelector.LENS_FACING_FRONT

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        flutterEngine.platformViewsController.registry.registerViewFactory(
            CAMERA_PREVIEW_VIEW_TYPE,
            CameraPreviewFactory { view ->
                previewView = view
                if (startRequested) startSignLanguagePipeline()
            }
        )

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                    eventSink = sink
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            }
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CONTROL_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    startRequested = true
                    if (previewView != null) startSignLanguagePipeline()
                    result.success(null)
                }
                "stop" -> {
                    startRequested = false
                    stopSignLanguagePipeline()
                    result.success(null)
                }
                "switchCamera" -> {
                    val lens = call.argument<String>("lens") ?: "front"
                    currentLensFacing = if (lens == "back") CameraSelector.LENS_FACING_BACK else CameraSelector.LENS_FACING_FRONT
                    signLanguageEngine?.switchCamera(cameraSelectorFor(currentLensFacing))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun cameraSelectorFor(lensFacing: Int): CameraSelector =
        if (lensFacing == CameraSelector.LENS_FACING_BACK) CameraSelector.DEFAULT_BACK_CAMERA
        else CameraSelector.DEFAULT_FRONT_CAMERA

    private fun startSignLanguagePipeline() {
        val view = previewView ?: return
        if (signLanguageEngine == null) {
            signLanguageEngine = SignLanguageEngine(
                applicationContext,
                onResult = { signResult ->
                    mainHandler.post {
                        eventSink?.success(mapOf("type" to signResult.type, "value" to signResult.value))
                    }
                },
                onSkeleton = { jpegBytes, symbol ->
                    mainHandler.post {
                        eventSink?.success(
                            mapOf("type" to "skeleton", "bytes" to jpegBytes, "symbol" to symbol)
                        )
                    }
                }
            )
        }
        pipelineLifecycleOwner.start()
        signLanguageEngine?.start(pipelineLifecycleOwner, view, cameraSelectorFor(currentLensFacing))
    }

    private fun stopSignLanguagePipeline() {
        signLanguageEngine?.stop()
        pipelineLifecycleOwner.stop()
    }

    override fun onDestroy() {
        stopSignLanguagePipeline()
        super.onDestroy()
    }
}
