package app.learivo

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import java.io.File
import java.util.concurrent.TimeUnit

// The fingerprint / face / PIN prompt needs a FragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    private var share: MethodChannel? = null

    // A PDF that another app shared to us, already copied into the cache and waiting for Dart to take it.
    private var pending: Map<String, String>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) capture(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        capture(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // With the app lock on, hide the app preview in the recent-apps list (this also blocks screenshots).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.learivo/privacy").setMethodCallHandler { call, result ->
            if (call.method == "setSecure") {
                val on = call.arguments as? Boolean ?: false
                if (on) window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
                else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                result.success(null)
            } else if (call.method == "setKeepOn") {
                val on = call.arguments as? Boolean ?: false
                if (on) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                result.success(null)
            } else result.notImplemented()
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.learivo/widget").setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    @Suppress("UNCHECKED_CAST")
                    LearivoWidget.save(applicationContext, call.arguments as? Map<String, String>)
                    result.success(null)
                }
                "clear" -> {
                    LearivoWidget.save(applicationContext, null)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.learivo/bgsync").setMethodCallHandler { call, result ->
            val work = WorkManager.getInstance(applicationContext)
            when (call.method) {
                "schedule" -> {
                    val hours = (call.argument<Int>("hours") ?: 6).toLong()
                    val request = PeriodicWorkRequestBuilder<SyncWorker>(hours, TimeUnit.HOURS)
                        .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                        .build()
                    // KEEP: an existing schedule is left alone, so opening the app does not push the next run back.
                    work.enqueueUniquePeriodicWork("learivo-background-sync", ExistingPeriodicWorkPolicy.KEEP, request)
                    result.success(null)
                }
                "cancel" -> {
                    work.cancelUniqueWork("learivo-background-sync")
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        share = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.learivo/share").also {
            it.setMethodCallHandler { call, result ->
                if (call.method == "takePending") {
                    result.success(pending)
                    pending = null
                } else result.notImplemented()
            }
        }
    }

    private fun deliver(map: Map<String, String>) {
        pending = map
        // If Dart is listening it takes the item now; otherwise it stays until Dart asks.
        share?.invokeMethod("shared", map, object : MethodChannel.Result {
            override fun success(result: Any?) { pending = null }
            override fun error(code: String, message: String?, details: Any?) {}
            override fun notImplemented() {}
        })
    }

    private fun capture(intent: Intent?) {
        if (intent == null) return
        if (intent.action == Intent.ACTION_SEND && intent.type?.startsWith("text/plain") == true) {
            val text = intent.getStringExtra(Intent.EXTRA_TEXT)
            if (!text.isNullOrBlank()) {
                intent.action = null
                deliver(mapOf("kind" to "text", "text" to text, "subject" to (intent.getStringExtra(Intent.EXTRA_SUBJECT) ?: "")))
            }
            return
        }
        val uri: Uri? = when (intent.action) {
            Intent.ACTION_SEND -> if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                else @Suppress("DEPRECATION") intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
            Intent.ACTION_VIEW -> intent.data
            else -> null
        }
        if (uri == null || intent.type != "application/pdf") return
        // Do not handle the same intent twice.
        intent.action = null
        Thread {
            try {
                var name = "shared.pdf"
                contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                    if (c.moveToFirst()) c.getString(0)?.let { name = it }
                }
                val dir = File(cacheDir, "shared").also { it.mkdirs() }
                val out = File(dir, "shared_${System.currentTimeMillis()}.pdf")
                contentResolver.openInputStream(uri)?.use { input -> out.outputStream().use { input.copyTo(it) } }
                runOnUiThread {
                    deliver(mapOf("kind" to "pdf", "path" to out.absolutePath, "name" to name))
                }
            } catch (_: Exception) {
            }
        }.start()
    }
}
