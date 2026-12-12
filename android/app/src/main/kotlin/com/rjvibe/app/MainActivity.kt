package com.rjvibe.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PictureInPictureParams
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.IBinder
import android.provider.Settings
import android.util.Rational
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Foreground service that keeps download work alive while the app is in
 *  the background, with an ongoing progress notification. The Dart side
 *  owns the actual downloading; this service only hosts the notification. */
class DownloadService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val title = intent?.getStringExtra("title") ?: "RJ Vibe downloading"
        val text = intent?.getStringExtra("text") ?: ""
        val progress = intent?.getIntExtra("progress", -1) ?: -1

        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "rjvibe_downloads",
                "Downloads",
                NotificationManager.IMPORTANCE_LOW
            )
            manager.createNotificationChannel(channel)
        }

        val builder = NotificationCompat.Builder(this, "rjvibe_downloads")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(title)
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
        if (progress >= 0) {
            builder.setProgress(100, progress, false)
        }
        val notification: Notification = builder.build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(1, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(1, notification)
        }
        return START_STICKY
    }
}

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rjvibe/pip")
            .setMethodCallHandler { call, result ->
                if (call.method == "enterPip") {
                    var ok = false
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val params = PictureInPictureParams.Builder()
                                .setAspectRatio(Rational(16, 9))
                                .build()
                            ok = enterPictureInPictureMode(params)
                        }
                    } catch (e: Exception) {
                        ok = false
                    }
                    result.success(ok)
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rjvibe/downloadService")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "start", "update" -> {
                            val intent = Intent(this, DownloadService::class.java)
                            intent.putExtra(
                                "title",
                                call.argument<String>("title") ?: "RJ Vibe downloading"
                            )
                            intent.putExtra("text", call.argument<String>("text") ?: "")
                            intent.putExtra("progress", call.argument<Int>("progress") ?: -1)
                            ContextCompat.startForegroundService(this, intent)
                            result.success(true)
                        }
                        "stop" -> {
                            stopService(Intent(this, DownloadService::class.java))
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.success(false)
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rjvibe/storage")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "isAllFilesGranted" -> {
                            val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                                Environment.isExternalStorageManager()
                            } else {
                                false
                            }
                            result.success(granted)
                        }
                        "openAllFilesSettings" -> {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                                Uri.parse("package:$packageName")
                            )
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.success(false)
                }
            }
    }
}
