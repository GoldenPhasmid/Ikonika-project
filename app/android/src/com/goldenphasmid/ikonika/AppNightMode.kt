package com.goldenphasmid.ikonika

import android.app.UiModeManager
import android.content.Context
import android.os.Build
import android.util.Log

object AppNightMode {
    @JvmStatic
    fun apply(context: Context, followSystem: Boolean, dark: Boolean) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return
        }

        val uiModeManager = context.getSystemService(UiModeManager::class.java) ?: return

        val mode = when {
            followSystem -> UiModeManager.MODE_NIGHT_AUTO
            dark -> UiModeManager.MODE_NIGHT_YES
            else -> UiModeManager.MODE_NIGHT_NO
        }

        uiModeManager.setApplicationNightMode(mode)
        Log.i("Ikonika", "application night mode set to $mode")
    }
}
