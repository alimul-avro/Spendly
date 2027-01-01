package com.spendly.spendly

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/** The one Flutter engine of the app. It can run without a window, for local sync. */
object AppEngine {
    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var network: ConnectivityManager.NetworkCallback? = null

    /** The window that uses the engine now. */
    var window: Activity? = null

    /** Whether the person sees that window. */
    var visible = false

    fun get(context: Context, inBackground: Boolean = false): FlutterEngine {
        engine?.let { return it }
        val app = context.applicationContext
        val made = FlutterEngine(app)
        engine = made
        channel = MethodChannel(made.dartExecutor.binaryMessenger, "local_sync/background").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "keep" -> result.success(KeepConnected.keep(app, call.arguments as String?))
                    "unrestricted" -> result.success(
                        app.getSystemService(PowerManager::class.java)
                            .isIgnoringBatteryOptimizations(app.packageName)
                    )
                    "allowBackground" -> result.success(allowBackground(app))
                    else -> result.notImplemented()
                }
            }
        }
        watchNetwork(app)
        made.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint.createDefault(),
            if (inBackground) listOf("--background") else emptyList()
        )
        return made
    }

    /** Connects again at once when the phone joins a network. */
    private fun watchNetwork(context: Context) {
        val main = Handler(Looper.getMainLooper())
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                main.post { channel?.invokeMethod("network", null) }
            }
        }
        try {
            context.getSystemService(ConnectivityManager::class.java).registerNetworkCallback(
                NetworkRequest.Builder().addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                    .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET).build(),
                callback
            )
            network = callback
        } catch (_: Exception) {
            // It tries again by itself, only later.
        }
    }

    private fun allowBackground(context: Context): Boolean = try {
        (window ?: context).startActivity(
            Intent(
                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                Uri.parse("package:${context.packageName}")
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        )
        true
    } catch (_: Exception) {
        false
    }

    /** After the last window closed, unless the app stays connected. */
    fun release(context: Context) {
        if (KeepConnected.wanted(context)) return
        network?.let {
            try {
                context.getSystemService(ConnectivityManager::class.java).unregisterNetworkCallback(it)
            } catch (_: Exception) {
            }
        }
        network = null
        channel = null
        engine?.destroy()
        engine = null
    }
}

/** Keeps local sync connected while no window is open. */
class KeepConnected : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(ID, notification(this), ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
            } else {
                startForeground(ID, notification(this))
            }
        } catch (_: Exception) {
            // Android doesn't allow it now. Opening the app connects again.
            stopSelf()
            return START_NOT_STICKY
        }
        running = true
        if (!wanted(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        // After a restart of the phone, the app itself isn't running yet.
        AppEngine.get(this, inBackground = true)
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        super.onDestroy()
    }

    /** After a restart of the phone or an update of the app. */
    class Restart : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action != Intent.ACTION_BOOT_COMPLETED &&
                intent.action != Intent.ACTION_MY_PACKAGE_REPLACED
            ) return
            if (wanted(context)) start(context)
        }
    }

    companion object {
        private const val ID = 21
        private const val CHANNEL = "sync"
        private var running = false
        private var text = "Local sync"

        private fun settings(context: Context) =
            context.getSharedPreferences("keep_connected", Context.MODE_PRIVATE)

        fun wanted(context: Context) = settings(context).getBoolean("on", false)

        /** Stays connected and shows [text], or stops when it is null. */
        fun keep(context: Context, text: String?): Boolean {
            val before = wanted(context)
            settings(context).edit().putBoolean("on", text != null).apply()
            if (text == null) {
                // One that is still starting stops itself.
                if (running) context.stopService(Intent(context, KeepConnected::class.java))
                return true
            }
            this.text = text
            if (running) {
                manager(context).notify(ID, notification(context))
            } else {
                start(context)
            }
            val window = AppEngine.window
            if (!before && window != null && Build.VERSION.SDK_INT >= 33 &&
                window.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                PackageManager.PERMISSION_GRANTED
            ) {
                window.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4712)
            }
            return true
        }

        private fun start(context: Context) {
            try {
                val intent = Intent(context, KeepConnected::class.java)
                if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
            } catch (_: Exception) {
                // Not allowed from the background. The next start of the app does it.
            }
        }

        private fun manager(context: Context) = context.getSystemService(NotificationManager::class.java)

        private fun open(context: Context) = PendingIntent.getActivity(
            context, 1,
            Intent(context, MainActivity::class.java).setAction(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LAUNCHER).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE
        )

        private fun notification(context: Context): Notification {
            val builder = if (Build.VERSION.SDK_INT >= 26) {
                manager(context).createNotificationChannel(
                    NotificationChannel(
                        CHANNEL, "Connection to your devices", NotificationManager.IMPORTANCE_LOW
                    ).apply { setShowBadge(false) }
                )
                Notification.Builder(context, CHANNEL)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context).setPriority(Notification.PRIORITY_LOW)
            }
            if (Build.VERSION.SDK_INT >= 31) {
                builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            }
            return builder
                .setSmallIcon(R.drawable.ic_sync_status)
                .setContentTitle(text)
                .setContentIntent(open(context))
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setShowWhen(false)
                .build()
        }
    }
}
