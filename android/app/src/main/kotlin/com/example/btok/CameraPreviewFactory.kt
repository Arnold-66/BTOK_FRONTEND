package com.example.btok

import android.content.Context
import android.view.View
import androidx.camera.view.PreviewView
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/**
 * Hosts a CameraX PreviewView as a Flutter PlatformView. CameraX owns the camera exclusively here
 * (both this preview and SignLanguageEngine's ImageAnalysis are bound together to one session) --
 * having Flutter's own `camera` plugin preview running at the same time as this caused a real
 * camera-session conflict (frozen preview + corrupted analysis frames) on device.
 */
class CameraPreviewFactory(
    private val onPreviewViewCreated: (PreviewView) -> Unit
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val previewView = PreviewView(context)
        // TextureView mode. The default PERFORMANCE mode uses a SurfaceView, which does not
        // composite correctly inside a Flutter PlatformView -- it escapes its widget bounds and
        // paints over the top of the screen instead of staying clipped to its box.
        previewView.implementationMode = PreviewView.ImplementationMode.COMPATIBLE
        onPreviewViewCreated(previewView)
        return object : PlatformView {
            override fun getView(): View = previewView
            override fun dispose() {}
        }
    }
}
