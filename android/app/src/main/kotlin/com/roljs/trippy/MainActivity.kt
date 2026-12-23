package com.roljs.trippy

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import androidx.core.content.IntentCompat
import com.android.installreferrer.api.InstallReferrerClient
import com.android.installreferrer.api.InstallReferrerStateListener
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
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "trippy/assistant_apps",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "installed" -> result.success(
                    call.arguments<List<String>>().orEmpty().filter {
                        packageManager.getLaunchIntentForPackage(it) != null
                    },
                )
                "open" -> {
                    val app = call.arguments<String>()
                        ?.let(packageManager::getLaunchIntentForPackage)
                    if (app != null) startActivity(app)
                    result.success(app != null)
                }
                "browse" -> result.success(browse(Uri.parse(call.arguments<String>())))
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "trippy/share",
        ).setMethodCallHandler { call, result ->
            if (call.method != "text") return@setMethodCallHandler result.notImplemented()
            val send = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
                call.argument<String>("subject")?.let { putExtra(Intent.EXTRA_SUBJECT, it) }
            }
            startActivity(Intent.createChooser(send, null))
            result.success(true)
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "trippy/install",
        ).setMethodCallHandler { call, result ->
            if (call.method == "invite") inviteFromInstall(result) else result.notImplemented()
        }
    }

    /** Opens a page in the browser, even if another app takes such links. */
    private fun browse(page: Uri): Boolean = try {
        startActivity(
            Intent(Intent.ACTION_VIEW, page).apply {
                addCategory(Intent.CATEGORY_BROWSABLE)
                // Only a browser opens web addresses of any website
                selector = Intent(Intent.ACTION_VIEW, Uri.fromParts("https", "", null))
                    .addCategory(Intent.CATEGORY_BROWSABLE)
            },
        )
        true
    } catch (_: Exception) {
        false
    }

    /**
     * The invite code that Google Play passed along when Trippy was installed
     * from an invite link, given only once.
     */
    private fun inviteFromInstall(result: MethodChannel.Result) {
        val prefs = getSharedPreferences("trippy_install", MODE_PRIVATE)
        if (prefs.getBoolean("referrerRead", false)) return result.success(null)
        val client = InstallReferrerClient.newBuilder(this).build()
        var answered = false
        fun answer(code: String?, read: Boolean) {
            if (answered) return
            answered = true
            if (read) prefs.edit().putBoolean("referrerRead", true).apply()
            runOnUiThread { result.success(code) }
            try { client.endConnection() } catch (_: Exception) {}
        }
        try {
            client.startConnection(object : InstallReferrerStateListener {
                override fun onInstallReferrerSetupFinished(response: Int) {
                    when (response) {
                        InstallReferrerClient.InstallReferrerResponse.OK -> answer(
                            inviteIn(try { client.installReferrer.installReferrer } catch (_: Exception) { null }),
                            true,
                        )
                        InstallReferrerClient.InstallReferrerResponse.FEATURE_NOT_SUPPORTED -> answer(null, true)
                        // Asked again on the next start
                        else -> answer(null, false)
                    }
                }

                override fun onInstallReferrerServiceDisconnected() = answer(null, false)
            })
        } catch (_: Exception) {
            answer(null, false)
        }
    }

    private fun inviteIn(referrer: String?): String? = referrer
        ?.split('&')
        ?.map { Uri.decode(it) }
        ?.firstOrNull { it.startsWith("invite=") }
        ?.removePrefix("invite=")
        ?.trim()
        ?.uppercase()
        ?.takeIf { Regex("^[A-Z0-9-]{4,40}$").matches(it) }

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
