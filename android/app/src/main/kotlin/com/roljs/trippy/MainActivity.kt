package com.roljs.trippy

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import androidx.core.content.IntentCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val pendingPhotos = mutableListOf<Map<String, String?>>()
    private val copier = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "trippy/shared_photos",
        ).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "takePending") {
                    result.success(pendingPhotos.toList())
                    pendingPhotos.clear()
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val fromHistory =
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !fromHistory) receivePhotos(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        receivePhotos(intent)
    }

    override fun onDestroy() {
        copier.shutdown()
        channel = null
        super.onDestroy()
    }

    private fun receivePhotos(intent: Intent) {
        if (intent.type?.startsWith("image/") != true) return
        val extra = Intent.EXTRA_STREAM
        val uris = when (intent.action) {
            Intent.ACTION_SEND ->
                listOfNotNull(IntentCompat.getParcelableExtra(intent, extra, Uri::class.java))
            Intent.ACTION_SEND_MULTIPLE ->
                IntentCompat.getParcelableArrayListExtra(intent, extra, Uri::class.java).orEmpty()
            else -> return
        }.filter { it.scheme == "content" }
        if (uris.isEmpty()) return

        copier.execute {
            val root = File(cacheDir, "shared_photos")
            val folder = File(root, System.currentTimeMillis().toString())
            // Photos from shares more than a day old were handled or dropped.
            root.listFiles()
                ?.filter { it.lastModified() < System.currentTimeMillis() - 86_400_000 }
                ?.forEach { it.deleteRecursively() }
            val copies = uris.mapIndexedNotNull { i, uri -> copy(uri, File(folder, "$i")) }
            runOnUiThread {
                pendingPhotos.addAll(copies)
                channel?.invokeMethod("photosShared", null)
            }
        }
    }

    private fun copy(uri: Uri, folder: File): Map<String, String?>? = try {
        val name = contentResolver
            .query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
            // The name comes from another app, so it must not hold a path.
            ?.let { File(it).name }
            ?.takeIf { it.isNotBlank() && it != ".." && it != "." }
            ?: "photo.jpg"
        folder.mkdirs()
        val file = File(folder, name)
        contentResolver.openInputStream(uri)!!.use { input ->
            file.outputStream().use { input.copyTo(it) }
        }
        mapOf("path" to file.path, "mimeType" to contentResolver.getType(uri))
    } catch (e: Exception) {
        null
    }
}
