package app.babymonitor.night_test

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.media.AudioManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.Process
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val main = Handler(Looper.getMainLooper())

    /**
     * The engine outlives this screen. Otherwise swiping the app away would
     * end the audio link while the service kept claiming to listen.
     */
    override fun provideFlutterEngine(context: Context): FlutterEngine {
        val cache = FlutterEngineCache.getInstance()
        return cache.get(ENGINE)
            ?: FlutterEngine(context.applicationContext).also { cache.put(ENGINE, it) }
    }

    /**
     * Someone who opens the app to stop the backup alarm would otherwise find
     * a start screen that knows nothing about the noise.
     */
    override fun onStart() {
        super.onStart()
        if (MonitorService.isRunning) return
        val ringing = getSystemService(NotificationManager::class.java)
            .activeNotifications.any { it.id == Ringer.NOTIFICATION }
        if (ringing) startActivity(Intent(this, AlarmActivity::class.java))
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        LocalNetworks.install()
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "night_test/host")
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "makeNetwork" -> makeNetwork(call, result)
                    "joinNetwork" -> JoinedNetwork.join(
                        applicationContext,
                        call.argument("name")!!,
                        call.argument("password")!!,
                    ) { answer, address ->
                        result.success(mapOf("answer" to answer, "address" to address))
                    }
                    else -> result.success(handle(call))
                }
            } catch (error: Exception) {
                result.error("host", error.toString(), null)
            }
        }
        NightLog.listener = { entry -> main.post { channel.invokeMethod("event", entry) } }
    }

    // The application context, because this also runs with no screen left.
    private fun handle(call: MethodCall): Any? {
        val app = applicationContext
        when (call.method) {
            "startNursery" -> MonitorService.startNursery(app, call.argument("camera")!!)
            "startParent" -> MonitorService.startParent(
                app,
                appAlarm = call.argument("appAlarm")!!,
                deadMan = call.argument("deadMan")!!,
                rearm = call.argument("rearm")!!,
            )
            "stop" -> MonitorService.stop(app)
            "card" -> MonitorService.show(StatusCard.Content.from(call))
            "beat" -> MonitorService.beat()
            "acknowledge" -> MonitorService.silence(app)
            "testAlarm" -> {
                LastContact.forget(app)
                DeadManAlarm.arm(app, 5)
            }
            "fault" -> scheduleFault(call.argument("kind")!!, call.argument("after")!!)
            "checks" -> return checks(app)
            "fixCheck" -> fix(call.argument("name")!!)
            "openWifi" -> openSettings(Intent(Settings.ACTION_WIFI_SETTINGS))
            "networkQuestion" -> return networkQuestion(app)
            "leaveNetwork" -> {
                OwnNetwork.close(app)
                JoinedNetwork.leave(app)
            }
            "battery" -> return battery(app)
            "phoneName" ->
                return Settings.Global.getString(app.contentResolver, Settings.Global.DEVICE_NAME)
                    ?: Build.MODEL
            "appVersion" ->
                return app.packageManager.getPackageInfo(app.packageName, 0).versionName
            "openWebPage" -> openWebPage(call.argument("address")!!)
            "captureAnswer" -> return captureAnswer(app, permission(call))
            "askToCapture" ->
                askToCapture(permission(call), refused = call.argument("refused")!!)
            "raiseAlarmVolume" -> return raiseAlarmVolume(app)
            "setLanguage" -> Words.choose(app, call.argument("code"))
            "flashLevels" ->
                return NurseryCamera.flashLevels(app, rearFilms = call.argument("rearFilms")!!)
            "torch" -> NurseryCamera.torch(app, call.argument("level"))
            "film" -> NurseryCamera.film(
                app,
                call.argument("track")!!,
                flash = call.argument("flash"),
                night = call.argument("night")!!,
            )
            "brighten" -> NightPicture.brighten(app, call.argument("track"))
            "spotCrying" -> CryDetector.listen(app, call.argument("track"))
            "cryScore" -> return CryDetector.score()
            "screenLight" -> screenLight(call.argument("level"))
            "log" -> NightLog.append(app, call.argument("event")!!, call.argument("data")!!)
            "logPath" -> return NightLog.file(app).path
            "clearLog" -> NightLog.file(app).writeText("")
            else -> throw IllegalArgumentException("Unknown call ${call.method}")
        }
        return null
    }

    /**
     * Null hands the screen back. Lighting it also wakes it, because the
     * parent may ask for light after the nursery screen has gone dark.
     */
    private fun screenLight(level: Double?) {
        setShowWhenLocked(level != null)
        setTurnScreenOn(level != null)
        window.attributes = window.attributes.apply {
            screenBrightness = level?.toFloat()?.coerceAtLeast(0.01f)
                ?: WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
        }
        if (level == null) {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            return
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        @Suppress("DEPRECATION") // The replacement only works on a new screen.
        getSystemService(PowerManager::class.java).newWakeLock(
            PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP,
            "night_test:light",
        ).acquire(3000)
    }

    private fun scheduleFault(kind: String, seconds: Int) {
        val app = applicationContext
        NightLog.write(app, "fault_planned", mapOf("kind" to kind, "after" to seconds))
        main.postDelayed({
            NightLog.write(app, "fault", mapOf("kind" to kind))
            when (kind) {
                "kill" -> Process.killProcess(Process.myPid())
                "freeze" -> while (true) Thread.sleep(60_000)
            }
        }, seconds * 1000L)
    }

    private fun checks(app: Context): Map<String, Boolean> {
        val notifications = app.getSystemService(NotificationManager::class.java)
        val alarms = app.getSystemService(AlarmManager::class.java)
        val audio = app.getSystemService(AudioManager::class.java)
        val power = app.getSystemService(PowerManager::class.java)
        val loudEnough = audio.getStreamMaxVolume(AudioManager.STREAM_ALARM) / 2
        return linkedMapOf(
            NOTIFICATIONS to notifications.areNotificationsEnabled(),
            EXACT_ALARMS to (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()),
            FULL_SCREEN to (Build.VERSION.SDK_INT < 34 || notifications.canUseFullScreenIntent()),
            BATTERY to power.isIgnoringBatteryOptimizations(app.packageName),
            VOLUME to (audio.getStreamVolume(AudioManager.STREAM_ALARM) >= loudEnough),
            DISTURB to (
                notifications.currentInterruptionFilter !=
                    NotificationManager.INTERRUPTION_FILTER_NONE
            ),
        )
    }

    private fun fix(name: String) {
        val app = Uri.parse("package:$packageName")
        val settings = when (name) {
            NOTIFICATIONS ->
                if (Build.VERSION.SDK_INT >= 33 &&
                    checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                    PackageManager.PERMISSION_GRANTED &&
                    !askedForNotifications
                ) {
                    askedForNotifications = true
                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 0)
                    return
                } else {
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                }
            EXACT_ALARMS ->
                if (Build.VERSION.SDK_INT >= 31) {
                    Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, app)
                } else {
                    return
                }
            FULL_SCREEN ->
                if (Build.VERSION.SDK_INT >= 34) {
                    Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, app)
                } else {
                    return
                }
            BATTERY -> Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, app)
            VOLUME -> Intent(Settings.ACTION_SOUND_SETTINGS)
            DISTURB -> Intent(Settings.ACTION_ZEN_MODE_PRIORITY_SETTINGS)
            else -> throw IllegalArgumentException("Unknown check $name")
        }
        openSettings(settings)
    }

    /** Not every phone has every page. The first page of all is on each one. */
    private fun openSettings(page: Intent) {
        try {
            startActivity(page)
        } catch (_: ActivityNotFoundException) {
            startActivity(Intent(Settings.ACTION_SETTINGS))
        }
    }

    /** What Android asks before a phone may make a network of its own. */
    private val networkPermissions = when {
        Build.VERSION.SDK_INT >= 33 -> arrayOf(Manifest.permission.NEARBY_WIFI_DEVICES)
        // From Android 12 on, the exact one is only given together with the other.
        else -> arrayOf(
            Manifest.permission.ACCESS_FINE_LOCATION,
            Manifest.permission.ACCESS_COARSE_LOCATION,
        )
    }

    /** Null when it was allowed already. */
    private fun networkQuestion(app: Context) = when {
        app.checkSelfPermission(networkPermissions[0]) == PackageManager.PERMISSION_GRANTED -> null
        Build.VERSION.SDK_INT >= 33 -> "nearby"
        else -> "location"
    }

    private var whenAnswered: (() -> Unit)? = null

    private fun makeNetwork(call: MethodCall, result: MethodChannel.Result) {
        val app = applicationContext
        val open = {
            OwnNetwork.open(app, call.argument("name")!!, call.argument("password")!!) {
                result.success(it)
            }
        }
        val permission = networkPermissions[0]
        if (networkQuestion(app) == null) return open()
        if (call.argument<Boolean>("mayAsk") == false) return result.success("notAllowed")
        if (captureAnswer(app, permission) == "refused") {
            // Opens the settings, which don't say when the person is done.
            askToCapture(permission, refused = false)
            return result.success("notAllowed")
        }
        asked(app).edit().putBoolean(permission, true).apply()
        // Another question that is still open would never get its answer.
        whenAnswered?.invoke()
        whenAnswered = {
            if (networkQuestion(app) == null) open() else result.success("notAllowed")
        }
        requestPermissions(networkPermissions, NETWORK_REQUEST)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != NETWORK_REQUEST) return
        val next = whenAnswered
        whenAnswered = null
        next?.invoke()
    }

    private fun openWebPage(address: String) {
        try {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(address)))
        } catch (_: ActivityNotFoundException) {
            // No browser on this phone, so there is nowhere to go.
        }
    }

    private fun permission(call: MethodCall) = when (val name = call.argument<String>("name")) {
        "microphone" -> Manifest.permission.RECORD_AUDIO
        "camera" -> Manifest.permission.CAMERA
        else -> throw IllegalArgumentException("Unknown capture $name")
    }

    private fun captureAnswer(app: Context, permission: String) = when {
        app.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED -> "granted"
        // Android gives the same answer before the first question and after the
        // last, so the app has to remember that it asked.
        !asked(app).getBoolean(permission, false) -> "notAsked"
        shouldShowRequestPermissionRationale(permission) -> "notAsked"
        else -> "refused"
    }

    private fun askToCapture(permission: String, refused: Boolean) {
        // The code scanner asks by itself. Without this, a refusal it was given
        // for good would be asked again, and Android would show nothing.
        if (refused) asked(applicationContext).edit().putBoolean(permission, true).apply()
        if (captureAnswer(applicationContext, permission) == "refused") {
            openSettings(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:$packageName"),
                ),
            )
            return
        }
        asked(applicationContext).edit().putBoolean(permission, true).apply()
        requestPermissions(arrayOf(permission), 0)
    }

    private fun asked(app: Context) = app.getSharedPreferences("asked", Context.MODE_PRIVATE)

    /** False when it is already as loud as it goes. */
    private fun raiseAlarmVolume(app: Context): Boolean {
        val audio = app.getSystemService(AudioManager::class.java)
        val volume = audio.getStreamVolume(AudioManager.STREAM_ALARM)
        if (volume >= audio.getStreamMaxVolume(AudioManager.STREAM_ALARM)) return false
        audio.setStreamVolume(AudioManager.STREAM_ALARM, volume + 1, 0)
        return true
    }

    private fun battery(app: Context): Map<String, Any?> {
        val status = app.registerReceiver(
            null, IntentFilter(Intent.ACTION_BATTERY_CHANGED),
        )!!
        return mapOf(
            "level" to status.getIntExtra(BatteryManager.EXTRA_LEVEL, -1),
            "charging" to (status.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0),
            "tempC" to status.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) / 10.0,
            "thermal" to app.getSystemService(PowerManager::class.java).currentThermalStatus,
        )
    }

    companion object {
        private const val ENGINE = "main"
        private const val NETWORK_REQUEST = 41
        private const val NOTIFICATIONS = "Notifications allowed"
        private const val EXACT_ALARMS = "Exact alarms allowed"
        private const val FULL_SCREEN = "Full-screen alarm allowed"
        private const val BATTERY = "Battery use unrestricted"
        private const val VOLUME = "Alarm volume at least half"
        private const val DISTURB = "Do Not Disturb lets alarms through"
        private var askedForNotifications = false
    }
}
