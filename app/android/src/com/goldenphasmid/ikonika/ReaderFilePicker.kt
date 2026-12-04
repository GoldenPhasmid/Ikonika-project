package com.goldenphasmid.ikonika

import android.app.Activity
import android.content.ClipData
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import android.util.Log
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import java.io.File

private const val LOG_TAG = "ReaderFilePicker"

object ReaderFilePicker {
    const val PICK_REQUEST_CODE = 8200

    @JvmStatic
    external fun nativeOnPicked(uri: String, displayName: String)

    @JvmStatic
    external fun nativeOnPickFailed(message: String)

    @JvmStatic
    fun pickDocument(activity: Activity) {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
        }

        try {
            activity.startActivityForResult(intent, PICK_REQUEST_CODE)
        } catch (e: Exception) {
            nativeOnPickFailed(e.message ?: e.javaClass.simpleName)
        }
    }

    @JvmStatic
    fun handleResult(activity: Activity, resultCode: Int, data: Intent?) {
        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            return
        }

        val uri = data.data!!

        try {
            activity.contentResolver.takePersistableUriPermission(
                uri, Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
        } catch (e: Exception) {
            Log.w(LOG_TAG, "could not persist read access: ${e.message}")
        }

        val displayName = queryDisplayName(activity, uri)
        val supported = listOf(".epub", ".pdf", ".fb2", ".fb2.zip", ".txt").any {
            displayName.endsWith(it, ignoreCase = true)
        }

        if (!supported) {
            nativeOnPickFailed("Only .pdf, .epub, .fb2 and .txt books are supported")
            return
        }

        nativeOnPicked(uri.toString(), displayName)
    }

    @JvmStatic
    fun showDocument(activity: Activity, location: String) {
        val uri = documentUri(activity, location) ?: return
        val mimeType = documentMimeType(activity, uri, location)

        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, mimeType)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }

        try {
            activity.startActivity(chooserWithoutSelf(activity, intent))
        } catch (e: Exception) {
            Log.w(LOG_TAG, "could not open viewer for $location: ${e.message}")
        }
    }

    @JvmStatic
    fun shareDocument(activity: Activity, location: String) {
        val uri = documentUri(activity, location) ?: return

        val intent = Intent(Intent.ACTION_SEND).apply {
            type = documentMimeType(activity, uri, location)
            putExtra(Intent.EXTRA_STREAM, uri)
            clipData = ClipData.newRawUri("", uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }

        try {
            activity.startActivity(chooserWithoutSelf(activity, intent))
        } catch (e: Exception) {
            Log.w(LOG_TAG, "could not share $location: ${e.message}")
        }
    }

    private fun chooserWithoutSelf(activity: Activity, intent: Intent): Intent {
        return Intent.createChooser(intent, null).apply {
            putExtra(Intent.EXTRA_EXCLUDE_COMPONENTS, arrayOf(ComponentName(activity, ReaderIntakeActivity::class.java)))
        }
    }

    private fun documentUri(activity: Activity, location: String): Uri? {
        if (location.startsWith("content://")) {
            return Uri.parse(location)
        }

        val path = if (location.startsWith("file://")) Uri.parse(location).path ?: location else location

        return try {
            FileProvider.getUriForFile(activity, activity.packageName + ".qtprovider", File(path))
        } catch (e: IllegalArgumentException) {
            Log.w(LOG_TAG, "no shareable address for $location: ${e.message}")
            null
        }
    }

    private fun documentMimeType(activity: Activity, uri: Uri, location: String): String {
        activity.contentResolver.getType(uri)?.let { return it }

        val extension = MimeTypeMap.getFileExtensionFromUrl(Uri.encode(location.substringAfterLast('/'))).lowercase()

        return MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension) ?: "*/*"
    }

    private fun queryDisplayName(activity: Activity, uri: android.net.Uri): String {
        activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor ->
                val column = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)

                if (column >= 0 && cursor.moveToFirst()) {
                    return cursor.getString(column) ?: ""
                }
            }

        return ""
    }
}
