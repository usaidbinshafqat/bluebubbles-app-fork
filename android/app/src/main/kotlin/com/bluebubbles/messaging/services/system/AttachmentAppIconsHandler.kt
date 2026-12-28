package com.bluebubbles.messaging.services.system

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.provider.AlarmClock
import android.provider.MediaStore
import androidx.core.graphics.drawable.toBitmap
import com.bluebubbles.messaging.models.MethodCallHandlerImpl
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/// The icons of the phone's own apps for the rows of the iOS skin's attachment menu
class AttachmentAppIconsHandler : MethodCallHandlerImpl() {
    companion object {
        const val tag = "get-attachment-app-icons"
    }

    override fun handleMethodCall(call: MethodCall, result: MethodChannel.Result, context: Context) {
        val apps = mapOf(
            "Camera" to Intent(MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA),
            "Photos" to Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_APP_GALLERY),
            "Location" to Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_APP_MAPS),
            "Send Later" to Intent(AlarmClock.ACTION_SHOW_ALARMS),
            "Files" to Intent(Intent.ACTION_MAIN).setPackage("com.google.android.apps.nbu.files"),
        )
        result.success(apps.mapNotNull { (row, intent) -> icon(context.packageManager, intent)?.let { row to it } }.toMap())
    }

    private fun icon(packages: PackageManager, intent: Intent): ByteArray? {
        val apps = packages.queryIntentActivities(intent, 0).map { it.activityInfo.applicationInfo }
        // Without a default app this is Android's "Open with" sheet, which isn't one of them
        val default = packages.resolveActivity(intent, PackageManager.MATCH_DEFAULT_ONLY)?.activityInfo?.packageName
        val app = apps.firstOrNull { it.packageName == default } ?: apps.firstOrNull() ?: return null
        return ByteArrayOutputStream().also {
            app.loadIcon(packages).toBitmap(144, 144).compress(Bitmap.CompressFormat.PNG, 100, it)
        }.toByteArray()
    }
}
