package com.krittika.kotha

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.work.Worker
import androidx.work.WorkerParameters
import com.krittika.kotha.system.KothaSystemPlugin
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

class ReconcileWorker(
    context: Context,
    params: WorkerParameters,
) : Worker(context, params) {

    override fun doWork(): Result {
        val prefs = applicationContext.getSharedPreferences(
            KothaSystemPlugin.PREFS_NAME,
            Context.MODE_PRIVATE,
        )
        if (!prefs.getBoolean(KothaSystemPlugin.KEY_INITIALIZED, false)) {
            return Result.success()
        }

        val latch = CountDownLatch(1)
        val mainHandler = Handler(Looper.getMainLooper())
        var engine: FlutterEngine? = null

        mainHandler.post {
            try {
                val loader = FlutterInjector.instance().flutterLoader()
                if (!loader.initialized()) {
                    loader.startInitialization(applicationContext)
                }
                loader.ensureInitializationComplete(applicationContext, null)
                val headlessEngine = FlutterEngine(applicationContext)
                engine = headlessEngine
                val entrypoint = DartExecutor.DartEntrypoint(
                    loader.findAppBundlePath(),
                    "package:kotha_bangla_voice/services/background_entrypoints.dart",
                    "reconcileAlarmsCallback",
                )
                headlessEngine.dartExecutor.executeDartEntrypoint(entrypoint)
                mainHandler.postDelayed({ latch.countDown() }, 12_000L)
            } catch (_: Exception) {
                latch.countDown()
            }
        }

        return try {
            latch.await(30, TimeUnit.SECONDS)
            mainHandler.post {
                try {
                    engine?.destroy()
                } catch (_: Exception) {
                    // Ignore teardown errors.
                }
            }
            Result.success()
        } catch (_: InterruptedException) {
            Result.retry()
        }
    }
}
