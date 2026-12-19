package com.rjvibe.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.AlarmManager
import android.app.PendingIntent
import android.app.PictureInPictureParams
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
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
import androidx.core.content.FileProvider
import com.chaquo.python.Python
import com.chaquo.python.android.AndroidPlatform
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import java.io.File

/** Foreground service that keeps download work alive while the app is in
 *  the background, with an ongoing progress notification. The Dart side
 *  owns the actual downloading; this service only hosts the notification. */
class DownloadService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val title = intent?.getStringExtra("title") ?: "RJ Video downloading"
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

/** Fired by AlarmManager at a scheduled download's due time: brings the
 *  app to the front so its queue pump can start the download. */
class ScheduledReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        try {
            val launch = Intent(context, MainActivity::class.java)
            launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            context.startActivity(launch)
        } catch (e: Exception) {
        }
    }
}

/** After reboot, re-arms alarms for still-queued scheduled downloads by
 *  reading the persisted task list from Flutter SharedPreferences. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != Intent.ACTION_BOOT_COMPLETED) return
        try {
            val prefsFile = File(
                context.filesDir.parent,
                "shared_prefs/FlutterSharedPreferences.xml"
            )
            if (!prefsFile.exists()) return
            val text = prefsFile.readText()
            val marker = "flutter.rjv_downloads\">"
            val idx = text.indexOf(marker)
            if (idx < 0) return
            val contentStart = idx + marker.length
            val end = text.indexOf("</string>", contentStart)
            if (end < 0 || contentStart >= end) return
            var json = text.substring(contentStart, end)
            json = json
                .replace("&quot;", "\"")
                .replace("&apos;", "'")
                .replace("&lt;", "<")
                .replace("&gt;", ">")
                .replace("&amp;", "&")
            val arr = JSONArray(json)
            val mgr = context.getSystemService(AlarmManager::class.java)
            val now = System.currentTimeMillis()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val at = obj.optLong("scheduledAtMs", 0)
                val status = obj.optString("status", "")
                val id = obj.optString("id", "schedule$i")
                if (at > now && status == "queued") {
                    val piIntent = Intent(context, ScheduledReceiver::class.java)
                    val pi = PendingIntent.getBroadcast(
                        context,
                        id.hashCode(),
                        piIntent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                    try {
                        mgr.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
                    } catch (e: SecurityException) {
                        mgr.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
                    }
                }
            }
        } catch (e: Exception) {
        }
    }
}

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        try {
            if (!Python.isStarted()) {
                Python.start(AndroidPlatform(this))
            }
        } catch (e: Exception) {
        }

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
                                call.argument<String>("title") ?: "RJ Video downloading"
                            )
                            intent.putExtra("text", call.argument<String>("text") ?: "")
                            intent.putExtra("progress", call.argument<Int>("progress") ?: -1)
                            ContextCompat.startForegroundService(this, intent)
                            result.success(true)
                        }
                        "scheduleAlarm" -> {
                            val at = call.argument<Long>("at") ?: 0L
                            val idStr = call.argument<String>("id") ?: "schedule"
                            if (at > 0) {
                                val mgr = getSystemService(AlarmManager::class.java)
                                val intent = Intent(this, ScheduledReceiver::class.java)
                                val pi = PendingIntent.getBroadcast(
                                    this,
                                    idStr.hashCode(),
                                    intent,
                                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                                )
                                try {
                                    mgr.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
                                } catch (e: SecurityException) {
                                    mgr.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
                                }
                                result.success(true)
                            } else {
                                result.success(false)
                            }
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

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rjvibe/ytdlp")
            .setMethodCallHandler { call, result ->
                if (call.method != "extract" &&
                    call.method != "playlist" &&
                    call.method != "comments" &&
                    call.method != "search"
                ) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val method = call.method
                val url = call.argument<String>("url") ?: ""
                val cookie = call.argument<String>("cookie")
                val limit = call.argument<Int>("limit") ?: 0
                Thread {
                    try {
                        if (!Python.isStarted()) {
                            Python.start(AndroidPlatform(this@MainActivity))
                        }
                        val py = Python.getInstance()
                        val module = py.getModule("yt_extract")
                        val out = when (method) {
                            "playlist" -> module.callAttr(
                                "playlist",
                                url,
                                cookie,
                                if (limit > 0) limit else 100,
                            )
                            "comments" -> module.callAttr(
                                "comments",
                                url,
                                cookie,
                                if (limit > 0) limit else 5,
                            )
                            "search" -> module.callAttr(
                                "search",
                                url,
                                cookie,
                                if (limit > 0) limit else 20,
                            )
                            else -> module.callAttr("extract", url, cookie)
                        }
                        val json = out.toString()
                        runOnUiThread { result.success(json) }
                    } catch (e: Exception) {
                        runOnUiThread {
                            result.success("{" + "\"error\":\"" + (e.message ?: "python error").replace("\"", "'") + "\"}")
                        }
                    }
                }.start()
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rjvibe/share")
            .setMethodCallHandler { call, result ->
                if (call.method == "shareText") {
                    try {
                        val title = call.argument<String>("title") ?: ""
                        val url = call.argument<String>("url") ?: ""
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_SUBJECT, title)
                            putExtra(
                                Intent.EXTRA_TEXT,
                                if (url.isNotEmpty()) "$title\n$url" else title
                            )
                        }
                        startActivity(Intent.createChooser(send, "Share"))
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rjvibe/update")
            .setMethodCallHandler { call, result ->
                try {
                    if (call.method == "installApk") {
                        val path = call.argument<String>("path") ?: ""
                        val file = File(path)
                        if (!file.exists()) {
                            result.success(false)
                        } else {
                            val uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.updatefileprovider",
                                file
                            )
                            val intent = Intent(Intent.ACTION_VIEW)
                            intent.setDataAndType(
                                uri,
                                "application/vnd.android.package-archive"
                            )
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            startActivity(intent)
                            result.success(true)
                        }
                    } else {
                        result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.success(false)
                }
            }
    }
}
