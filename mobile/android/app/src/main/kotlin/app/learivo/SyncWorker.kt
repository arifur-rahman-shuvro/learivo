package app.learivo

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.work.Worker
import androidx.work.WorkerParameters
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

// Runs the app's sync while the app is closed: starts a Flutter engine with no screen, runs
// `backgroundSyncMain` (lib/sync/background_sync.dart) and waits for it to say it is done.
class SyncWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    override fun doWork(): Result {
        val latch = CountDownLatch(1)
        var ok = false
        var engine: FlutterEngine? = null
        val main = Handler(Looper.getMainLooper())
        main.post {
            try {
                val loader = FlutterInjector.instance().flutterLoader()
                loader.startInitialization(applicationContext)
                loader.ensureInitializationComplete(applicationContext, null)
                val e = FlutterEngine(applicationContext)
                engine = e
                MethodChannel(e.dartExecutor.binaryMessenger, "app.learivo/bgsync").setMethodCallHandler { call, result ->
                    if (call.method == "done") {
                        ok = call.arguments as? Boolean ?: false
                        result.success(null)
                        latch.countDown()
                    } else result.notImplemented()
                }
                e.dartExecutor.executeDartEntrypoint(
                    DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "package:learivo/sync/background_sync.dart", "backgroundSyncMain")
                )
            } catch (_: Throwable) {
                latch.countDown()
            }
        }
        val finished = latch.await(8, TimeUnit.MINUTES)
        main.post { engine?.destroy() }
        // Try again later (the phone backs off) when the network failed or something went wrong.
        return if (finished && ok) Result.success() else Result.retry()
    }
}
