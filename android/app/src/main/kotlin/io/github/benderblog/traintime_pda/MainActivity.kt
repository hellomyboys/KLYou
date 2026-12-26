package io.github.benderblog.traintime_pda

import android.app.NotificationManager
import android.app.WallpaperManager
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.os.Bundle
import android.provider.Settings
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.github.benderblog.traintime_pda.dnd.ClassDnd
import io.github.benderblog.traintime_pda.widget.classtable.ClassTableWidgetRefresh


class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Enable edge-to-edge display
        WindowCompat.enableEdgeToEdge(window)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WALLPAPER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setWallpaper" -> setWallpaper(
                        call.argument<ByteArray>("bytes"),
                        call.argument<String>("target"),
                        result,
                    )
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DND_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isAccessGranted" -> {
                        val manager =
                            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        result.success(manager.isNotificationPolicyAccessGranted)
                    }
                    "openAccessSettings" -> {
                        startActivity(
                            Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                        result.success(null)
                    }
                    "schedule" -> {
                        val starts = call.argument<List<Number>>("starts")
                            ?.map { it.toLong() } ?: emptyList()
                        val ends = call.argument<List<Number>>("ends")
                            ?.map { it.toLong() } ?: emptyList()
                        ClassDnd.schedule(applicationContext, starts, ends)
                        result.success(null)
                    }
                    "cancel" -> {
                        ClassDnd.cancel(applicationContext)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGET_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "scheduleRefresh" -> {
                        val times = call.argument<List<Number>>("times")
                            ?.map { it.toLong() } ?: emptyList()
                        ClassTableWidgetRefresh.schedule(applicationContext, times)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /// Set the class table image as the lock screen / home screen wallpaper.
    private fun setWallpaper(
        bytes: ByteArray?,
        target: String?,
        result: MethodChannel.Result,
    ) {
        if (bytes == null) {
            result.error("INVALID_ARGUMENT", "Missing image bytes", null)
            return
        }
        try {
            val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                ?: throw IllegalArgumentException("Unable to decode the wallpaper image")
            val flags = when (target) {
                "home" -> WallpaperManager.FLAG_SYSTEM
                "both" -> WallpaperManager.FLAG_SYSTEM or WallpaperManager.FLAG_LOCK
                else -> WallpaperManager.FLAG_LOCK
            }
            WallpaperManager.getInstance(applicationContext)
                .setBitmap(bitmap, null, true, flags)
            bitmap.recycle()
            result.success(null)
        } catch (e: Exception) {
            result.error("SET_WALLPAPER_FAILED", e.message ?: e.toString(), null)
        }
    }

    companion object {
        private const val WALLPAPER_CHANNEL = "io.github.benderblog.traintime_pda/wallpaper"
        private const val DND_CHANNEL = "io.github.benderblog.traintime_pda/dnd"
        private const val WIDGET_CHANNEL = "io.github.benderblog.traintime_pda/widget"
    }
}
