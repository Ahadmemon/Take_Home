package dev.fieldvisits.field_visits

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableMaxRefreshRate()
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        enableMaxRefreshRate()
    }

    override fun onResume() {
        super.onResume()
        enableMaxRefreshRate()
    }

    private fun enableMaxRefreshRate() {
        val currentDisplay = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display
        } else {
            @Suppress("DEPRECATION")
            windowManager.defaultDisplay
        } ?: return

        val activeMode = currentDisplay.mode
        val preferredMode = currentDisplay.supportedModes
            .filter {
                it.physicalWidth == activeMode.physicalWidth &&
                    it.physicalHeight == activeMode.physicalHeight
            }
            .maxByOrNull { it.refreshRate }
            ?: return

        val params = window.attributes
        if (params.preferredDisplayModeId == preferredMode.modeId) return

        params.preferredDisplayModeId = preferredMode.modeId
        window.attributes = params
    }
}
