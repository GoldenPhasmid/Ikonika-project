package com.goldenphasmid.ikonika

import android.app.DownloadManager
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.google.mlkit.common.model.DownloadConditions
import com.google.mlkit.common.model.RemoteModelManager
import com.google.mlkit.nl.translate.TranslateLanguage
import com.google.mlkit.nl.translate.TranslateRemoteModel
import com.google.mlkit.nl.translate.Translation
import com.google.mlkit.nl.translate.Translator
import com.google.mlkit.nl.translate.TranslatorOptions

private const val TAG = "PlatformTranslation"

private const val ESTIMATED_MODEL_BYTES = 36_000_000L

private const val PROGRESS_INTERVAL_MS = 250L

object PlatformTranslation {
    @JvmStatic
    external fun nativeOnModelState(source: String, target: String, downloaded: Boolean, missingBytes: Long)

    @JvmStatic
    external fun nativeOnDownloadProgress(source: String, target: String, receivedBytes: Long, totalBytes: Long)

    @JvmStatic
    external fun nativeOnDownloadFinished(source: String, target: String, success: Boolean, error: String)

    @JvmStatic
    external fun nativeOnTranslated(generation: Long, text: String, result: String)

    private val lock = Any()
    private var translator: Translator? = null
    private var translatorPair: String? = null

    private val mainHandler = Handler(Looper.getMainLooper())
    private var progressPoll: Runnable? = null

    @JvmStatic
    fun isSupported(source: String, target: String): Boolean {
        return source != target
            && TranslateLanguage.fromLanguageTag(source) != null
            && TranslateLanguage.fromLanguageTag(target) != null
    }

    @JvmStatic
    fun checkModel(source: String, target: String) {
        if (!isSupported(source, target)) {
            nativeOnModelState(source, target, false, 0L)

            return
        }

        val needed = listOfNotNull(TranslateLanguage.fromLanguageTag(source), TranslateLanguage.fromLanguageTag(target))
            .filter { it != TranslateLanguage.ENGLISH }

        RemoteModelManager.getInstance().getDownloadedModels(TranslateRemoteModel::class.java)
            .addOnSuccessListener { models ->
                val downloaded = models.map { it.language }.toSet()
                val missing = needed.filterNot { it in downloaded }

                nativeOnModelState(source, target, missing.isEmpty(), missing.size * ESTIMATED_MODEL_BYTES)
            }
            .addOnFailureListener { exception ->
                Log.w(TAG, "could not list downloaded models", exception)

                nativeOnModelState(source, target, false, needed.size * ESTIMATED_MODEL_BYTES)
            }
    }

    private fun translatorFor(source: String, target: String): Translator? {
        synchronized(lock) {
            val pair = "$source-$target"

            if (translatorPair == pair) {
                return translator
            }

            translator?.close()
            translator = null
            translatorPair = null

            val sourceLanguage = TranslateLanguage.fromLanguageTag(source) ?: return null
            val targetLanguage = TranslateLanguage.fromLanguageTag(target) ?: return null

            val options = TranslatorOptions.Builder()
                .setSourceLanguage(sourceLanguage)
                .setTargetLanguage(targetLanguage)
                .build()

            Log.i(TAG, "translator created for $pair")

            translator = Translation.getClient(options)
            translatorPair = pair

            return translator
        }
    }

    private fun startProgress(context: Context, source: String, target: String) {
        stopProgress()

        val manager = context.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        var loggedTotal = 0L

        val poll = object : Runnable {
            override fun run() {
                val query = DownloadManager.Query().setFilterByStatus(
                    DownloadManager.STATUS_PENDING or DownloadManager.STATUS_RUNNING or DownloadManager.STATUS_PAUSED)
                var received = 0L
                var total = 0L

                manager.query(query)?.use { cursor ->
                    val receivedColumn = cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR)
                    val totalColumn = cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_TOTAL_SIZE_BYTES)

                    while (cursor.moveToNext()) {
                        received += maxOf(0L, cursor.getLong(receivedColumn))
                        total += maxOf(0L, cursor.getLong(totalColumn))
                    }
                }

                if (total > 0) {
                    if (total != loggedTotal) {
                        loggedTotal = total
                        Log.i(TAG, "model download for $source-$target is $total bytes")
                    }

                    nativeOnDownloadProgress(source, target, received, total)
                }

                mainHandler.postDelayed(this, PROGRESS_INTERVAL_MS)
            }
        }

        progressPoll = poll
        mainHandler.post(poll)
    }

    private fun stopProgress() {
        progressPoll?.let { mainHandler.removeCallbacks(it) }
        progressPoll = null
    }

    @JvmStatic
    fun download(context: Context, source: String, target: String) {
        val engine = translatorFor(source, target)

        if (engine == null) {
            nativeOnDownloadFinished(source, target, false, "unsupported language pair")

            return
        }

        val appContext = context.applicationContext

        mainHandler.post {
            startProgress(appContext, source, target)

            engine.downloadModelIfNeeded(DownloadConditions.Builder().build())
                .addOnSuccessListener {
                    stopProgress()
                    nativeOnDownloadFinished(source, target, true, "")
                }
                .addOnFailureListener { exception ->
                    stopProgress()
                    Log.w(TAG, "model download failed for $source-$target", exception)

                    nativeOnDownloadFinished(source, target, false, exception.message ?: "")
                }
        }
    }

    @JvmStatic
    fun translate(generation: Long, text: String, source: String, target: String) {
        val engine = translatorFor(source, target)

        if (engine == null) {
            nativeOnTranslated(generation, text, "")

            return
        }

        engine.translate(text)
            .addOnSuccessListener { result ->
                nativeOnTranslated(generation, text, result)
            }
            .addOnFailureListener { exception ->
                Log.w(TAG, "translation failed", exception)

                nativeOnTranslated(generation, text, "")
            }
    }
}
