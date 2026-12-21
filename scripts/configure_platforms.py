#!/usr/bin/env python3
"""
Configures iOS and Android platform files after `flutter create`.
Safe to run repeatedly (idempotent).
"""
import plistlib
import re
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def configure_ios() -> None:
    ios_runner = ROOT / "ios" / "Runner"
    info_plist_path = ios_runner / "Info.plist"
    if not info_plist_path.exists():
        print("[iOS] Info.plist not found, skipping iOS config.")
        return

    with info_plist_path.open("rb") as f:
        plist = plistlib.load(f)

    plist["CFBundleDisplayName"] = "SAKI Mobile"
    plist["CFBundleName"] = "SAKI Mobile"
    plist["NSPhotoLibraryUsageDescription"] = (
        "SAKI Mobile 需要访问您的相册，以便向事项条目附带图片。"
    )
    plist["NSMicrophoneUsageDescription"] = (
        "SAKI Mobile 需要访问您的麦克风，以便长按录制语音附件及进行语音指令识别。"
    )
    plist["NSSpeechRecognitionUsageDescription"] = (
        "SAKI Mobile 需要使用语音识别功能，以便通过口述自动创建提醒事项与闹钟。"
    )
    plist["NSFaceIDUsageDescription"] = (
        "SAKI Mobile 使用面容 ID 保护您的私人记事本终端。"
    )
    plist["UIStatusBarStyle"] = "UIStatusBarStyleLightContent"
    plist["UIViewControllerBasedStatusBarAppearance"] = False
    plist["LSSupportsOpeningDocumentsInPlace"] = True

    with info_plist_path.open("wb") as f:
        plistlib.dump(plist, f)
    print("[iOS] Updated Info.plist")

    # Copy unmodified skynet.png into LaunchImage.imageset
    launch_img_dir = ios_runner / "Assets.xcassets" / "LaunchImage.imageset"
    src_logo = ROOT / "assets" / "icon" / "skynet.png"
    if launch_img_dir.exists() and src_logo.exists():
        for name in ("LaunchImage.png", "LaunchImage@2x.png", "LaunchImage@3x.png"):
            shutil.copyfile(src_logo, launch_img_dir / name)
        print("[iOS] Updated LaunchImage.imageset with unmodified skynet.png")

    # Configure dark near-black LaunchScreen.storyboard with logo + Japanese tagline
    storyboard_path = ios_runner / "Base.lproj" / "LaunchScreen.storyboard"
    if storyboard_path.exists():
        storyboard_xml = """<?xml version="1.0" encoding="UTF-8"?>
<document type="com.apple.InterfaceBuilder3.CocoaTouch.Storyboard.XIB" version="3.0" toolsVersion="21507" targetRuntime="iOS.CocoaTouch" propertyAccessControl="none" useAutolayout="YES" launchScreen="YES" useTraitCollections="YES" colorMatched="YES" initialViewController="01J-lp-oVM">
    <device id="retina6_1" orientation="portrait" appearance="dark"/>
    <dependencies>
        <deployment identifier="iOS"/>
        <plugIn identifier="com.apple.InterfaceBuilder.IBCocoaTouchPlugin" version="21505"/>
        <capability name="documents saved in the Xcode 8 format" minToolsVersion="8.0"/>
    </dependencies>
    <scenes>
        <scene sceneID="EHf-IW-A2E">
            <objects>
                <viewController id="01J-lp-oVM" sceneMemberID="viewController">
                    <layoutGuides>
                        <viewControllerLayoutGuide type="top" id="Ydg-fD-yQy"/>
                        <viewControllerLayoutGuide type="bottom" id="xbc-2k-c8Z"/>
                    </layoutGuides>
                    <view key="view" contentMode="scaleToFill" id="Ze5-6b-2t3">
                        <rect key="frame" x="0.0" y="0.0" width="414" height="896"/>
                        <autoresizingMask key="autoresizingMask" widthSizable="YES" heightSizable="YES"/>
                        <subviews>
                            <imageView opaque="NO" clipsSubviews="YES" multipleTouchEnabled="YES" contentMode="scaleAspectFit" image="LaunchImage" translatesAutoresizingMaskIntoConstraints="NO" id="YRO-k0-Ey4">
                                <rect key="frame" x="87" y="348" width="240" height="150"/>
                                <constraints>
                                    <constraint firstAttribute="width" constant="240" id="img-w"/>
                                    <constraint firstAttribute="height" constant="150" id="img-h"/>
                                </constraints>
                            </imageView>
                            <label opaque="NO" userInteractionEnabled="NO" contentMode="left" horizontalHuggingPriority="251" verticalHuggingPriority="251" text="我、忘却を恐れるなかれ" textAlignment="center" lineBreakMode="tailTruncation" baselineAdjustment="alignBaselines" adjustsFontSizeToFit="NO" translatesAutoresizingMaskIntoConstraints="NO" id="saki-lbl-1">
                                <rect key="frame" x="20" y="522" width="374" height="24"/>
                                <fontDescription key="fontDescription" type="system" pointSize="16"/>
                                <color key="textColor" red="0.0" green="0.89803921568627454" blue="1.0" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>
                                <nil key="highlightedColor"/>
                            </label>
                        </subviews>
                        <color key="backgroundColor" red="0.019607843137254902" green="0.031372549019607843" blue="0.050980392156862744" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>
                        <constraints>
                            <constraint firstItem="YRO-k0-Ey4" firstAttribute="centerX" secondItem="Ze5-6b-2t3" secondAttribute="centerX" id="c-x"/>
                            <constraint firstItem="YRO-k0-Ey4" firstAttribute="centerY" secondItem="Ze5-6b-2t3" secondAttribute="centerY" constant="-25" id="c-y"/>
                            <constraint firstItem="saki-lbl-1" firstAttribute="top" secondItem="YRO-k0-Ey4" secondAttribute="bottom" constant="24" id="l-top"/>
                            <constraint firstItem="saki-lbl-1" firstAttribute="leading" secondItem="Ze5-6b-2t3" secondAttribute="leading" constant="20" id="l-lead"/>
                            <constraint firstAttribute="trailing" secondItem="saki-lbl-1" secondAttribute="trailing" constant="20" id="l-trail"/>
                        </constraints>
                    </view>
                </viewController>
                <placeholder placeholderIdentifier="IBFirstResponder" id="iYj-Kq-Ea1" userLabel="First Responder" sceneMemberID="firstResponder"/>
            </objects>
            <point key="canvasLocation" x="53" y="375"/>
        </scene>
    </scenes>
    <resources>
        <image name="LaunchImage" width="512" height="256"/>
    </resources>
</document>
"""
        storyboard_path.write_text(storyboard_xml, encoding="utf-8")
        print("[iOS] Updated LaunchScreen.storyboard")


def configure_android_widget(android_main: Path) -> None:
    """Adds Android-only sci-fi Home Screen Widget + FlutterFragmentActivity."""
    kt_files = list((android_main / "kotlin").rglob("MainActivity.kt"))
    if not kt_files:
        print("[Android] MainActivity.kt not found, skipping widget setup.")
        return

    main_activity = kt_files[0]
    src_text = main_activity.read_text(encoding="utf-8")
    pkg_match = re.search(r"^package\s+([^\s]+)", src_text, re.M)
    pkg_name = pkg_match.group(1) if pkg_match else "com.saki.saki_mobile"

    # 1. MainActivity.kt (FlutterFragmentActivity + Widget channel + Native Alarm channel)
    main_activity_kt = f"""package {pkg_name}

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {{
    private val widgetChannel = "com.saki.mobile/widget"
    private val alarmChannel = "com.saki.mobile/alarm"
    private var pendingAction: String? = null

    override fun onResume() {{
        super.onResume()
        // If user opens/returns to the app while alarm is ringing, stop ringing smoothly
        // only when launched from notification tap.
        if (intent?.getBooleanExtra("saki_stop_alarm", false) == true) {{
            SakiAlarmPlayer.stop(this)
            intent?.removeExtra("saki_stop_alarm")
        }}
    }}

    override fun onNewIntent(intent: Intent) {{
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.getBooleanExtra("saki_stop_alarm", false)) {{
            SakiAlarmPlayer.stop(this)
        }}
        intent.getStringExtra("saki_action")?.let {{
            pendingAction = it
        }}
    }}

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {{
        super.configureFlutterEngine(flutterEngine)
        if (intent?.getBooleanExtra("saki_stop_alarm", false) == true) {{
            SakiAlarmPlayer.stop(this)
        }}
        intent?.getStringExtra("saki_action")?.let {{
            pendingAction = it
        }}

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, widgetChannel)
            .setMethodCallHandler {{ call, result ->
                when (call.method) {{
                    "updateWidget" -> {{
                        val title = call.argument<String>("title") ?: "暂无已开启闹钟"
                        val time = call.argument<String>("time") ?: "--:--"
                        val count = call.argument<Int>("count") ?: 0

                        val prefs = getSharedPreferences("saki_widget_prefs", Context.MODE_PRIVATE)
                        prefs.edit()
                            .putString("widget_title", title)
                            .putString("widget_time", time)
                            .putInt("widget_count", count)
                            .apply()

                        val mgr = AppWidgetManager.getInstance(this)
                        val cn = ComponentName(this, SakiWidgetProvider::class.java)
                        val ids = mgr.getAppWidgetIds(cn)
                        if (ids.isNotEmpty()) {{
                            val updateIntent = Intent(this, SakiWidgetProvider::class.java).apply {{
                                action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                                putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
                            }}
                            sendBroadcast(updateIntent)
                        }}
                        result.success(null)
                    }}
                    "consumeLaunchAction" -> {{
                        val act = pendingAction
                        pendingAction = null
                        result.success(act)
                    }}
                    else -> result.notImplemented()
                }}
            }}

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, alarmChannel)
            .setMethodCallHandler {{ call, result ->
                when (call.method) {{
                    "triggerTestAlarm" -> {{
                        val title = call.argument<String>("title") ?: "SAKI Mobile 响铃测试"
                        val useSystem = call.argument<Boolean>("useSystem") ?: false
                        val status = SakiAlarmPlayer.start(this, title, "点击通知或应用内停止按钮结束响铃", useSystem)
                        result.success(status)
                    }}
                    "stopAlarm" -> {{
                        SakiAlarmPlayer.stop(this)
                        result.success(null)
                    }}
                    "scheduleNativeAlarm" -> {{
                        val id = call.argument<Int>("id") ?: 0
                        val triggerAtMillis = call.argument<Number>("triggerAtMillis")?.toLong() ?: 0L
                        val title = call.argument<String>("title") ?: "SAKI Mobile 提醒"
                        val body = call.argument<String>("body") ?: "事项闹钟提醒"
                        val useSystem = call.argument<Boolean>("useSystem") ?: false
                        val repeatIntervalMillis = call.argument<Number>("repeatIntervalMillis")?.toLong() ?: 0L

                        scheduleNativeAlarmInternal(id, triggerAtMillis, title, body, useSystem, repeatIntervalMillis)
                        result.success(null)
                    }}
                    "cancelNativeAlarm" -> {{
                        val id = call.argument<Int>("id") ?: 0
                        val mgr = getSystemService(Context.ALARM_SERVICE) as AlarmManager
                        val intent = Intent(this, SakiAlarmReceiver::class.java).apply {{
                            action = SakiAlarmReceiver.ACTION_TRIGGER
                        }}
                        val pi = PendingIntent.getBroadcast(
                            this,
                            id,
                            intent,
                            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                        )
                        mgr.cancel(pi)
                        result.success(null)
                    }}
                    else -> result.notImplemented()
                }}
            }}
    }}

    private fun scheduleNativeAlarmInternal(
        id: Int,
        triggerAtMillis: Long,
        title: String,
        body: String,
        useSystem: Boolean,
        repeatIntervalMillis: Long
    ) {{
        val mgr = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(this, SakiAlarmReceiver::class.java).apply {{
            action = SakiAlarmReceiver.ACTION_TRIGGER
            putExtra("id", id)
            putExtra("title", title)
            putExtra("body", body)
            putExtra("useSystem", useSystem)
            putExtra("repeatIntervalMillis", repeatIntervalMillis)
        }}
        val pi = PendingIntent.getBroadcast(
            this,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val showIntent = Intent(this, MainActivity::class.java).apply {{
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("saki_stop_alarm", true)
        }}
        val showPi = PendingIntent.getActivity(
            this,
            id + 50000,
            showIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        try {{
            val info = AlarmManager.AlarmClockInfo(triggerAtMillis, showPi)
            mgr.setAlarmClock(info, pi)
        }} catch (_: SecurityException) {{
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {{
                mgr.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pi)
            }} else {{
                mgr.set(AlarmManager.RTC_WAKEUP, triggerAtMillis, pi)
            }}
        }}
    }}
}}
"""
    main_activity.write_text(main_activity_kt, encoding="utf-8")

    # 1b. SakiAlarmPlayer.kt — USAGE_MEDIA MediaPlayer + Handler OneShot Vibrator loop
    alarm_player_kt = f"""package {pkg_name}

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.NotificationCompat

object SakiAlarmPlayer {{
    private const val CHANNEL_ID = "saki_native_alarm_v2"
    private const val NOTIF_ID = 88001

    private var mediaPlayer: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var autoStopRunnable: Runnable? = null
    private var vibLoopRunnable: Runnable? = null

    fun start(context: Context, title: String, body: String, useSystem: Boolean): String {{
        stop(context)
        val appCtx = context.applicationContext
        var audioStatus = "audio:skip"
        var vibStatus = "vib:skip"

        // 1. Direct hardware audio playback via USAGE_MEDIA (reliably bridged by HarmonyOS & Android)
        try {{
            val mp = MediaPlayer()
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build()
            mp.setAudioAttributes(attrs)

            var prepared = false
            if (useSystem) {{
                val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                    ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                if (uri != null) {{
                    try {{
                        mp.setDataSource(appCtx, uri)
                        mp.isLooping = true
                        mp.prepare()
                        prepared = true
                        audioStatus = "audio:OK(sys)"
                    }} catch (_: Exception) {{}}
                }}
            }}
            if (!prepared) {{
                val afd = appCtx.resources.openRawResourceFd(R.raw.saki_alarm)
                mp.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                afd.close()
                mp.isLooping = true
                mp.prepare()
                audioStatus = "audio:OK(saki_alarm)"
            }}
            mp.setVolume(1.0f, 1.0f)
            mp.start()
            mediaPlayer = mp
        }} catch (e: Exception) {{
            audioStatus = "audio:ERR(${{e.javaClass.simpleName}})"
        }}

        // 2. Repeated OneShot vibration via Handler (works even on container HALs that ignore repeating waveforms)
        try {{
            val vib = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {{
                val vm = appCtx.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                vm.defaultVibrator
            }} else {{
                @Suppress("DEPRECATION")
                appCtx.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            }}
            vibrator = vib
            if (!vib.hasVibrator()) {{
                vibStatus = "vib:NO_HW"
            }} else {{
                val amp = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && vib.hasAmplitudeControl()) 255 else VibrationEffect.DEFAULT_AMPLITUDE
                val pulse = object : Runnable {{
                    override fun run() {{
                        try {{
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {{
                                val effect = VibrationEffect.createOneShot(850, amp)
                                val vAttrs = VibrationAttributes.Builder()
                                    .setUsage(VibrationAttributes.USAGE_ALARM)
                                    .build()
                                vib.vibrate(effect, vAttrs)
                            }} else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
                                val effect = VibrationEffect.createOneShot(850, amp)
                                @Suppress("DEPRECATION")
                                val aAttrs = AudioAttributes.Builder()
                                    .setUsage(AudioAttributes.USAGE_ALARM)
                                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                                    .build()
                                @Suppress("DEPRECATION")
                                vib.vibrate(effect, aAttrs)
                            }} else {{
                                @Suppress("DEPRECATION")
                                vib.vibrate(850)
                            }}
                        }} catch (_: Exception) {{}}
                        mainHandler.postDelayed(this, 1100L)
                    }}
                }}
                vibLoopRunnable = pulse
                mainHandler.post(pulse)
                vibStatus = "vib:OK(max255-loop)"
            }}
        }} catch (e: Exception) {{
            vibStatus = "vib:ERR(${{e.javaClass.simpleName}})"
        }}

        // 3. Post notification with "停止响铃" button
        showAlarmNotification(appCtx, title, body)

        // Safety auto-stop after 30 seconds
        val r = Runnable {{ stop(appCtx) }}
        autoStopRunnable = r
        mainHandler.postDelayed(r, 30_000L)

        return "$audioStatus | $vibStatus"
    }}

    fun stop(context: Context) {{
        autoStopRunnable?.let {{ mainHandler.removeCallbacks(it) }}
        autoStopRunnable = null
        vibLoopRunnable?.let {{ mainHandler.removeCallbacks(it) }}
        vibLoopRunnable = null

        try {{
            mediaPlayer?.stop()
            mediaPlayer?.release()
        }} catch (_: Exception) {{}}
        mediaPlayer = null

        try {{
            vibrator?.cancel()
        }} catch (_: Exception) {{}}
        vibrator = null

        try {{
            val nm = context.applicationContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancel(NOTIF_ID)
        }} catch (_: Exception) {{}}
    }}

    private fun showAlarmNotification(context: Context, title: String, body: String) {{
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
            val ch = NotificationChannel(
                CHANNEL_ID,
                "SAKI 强提醒闹钟",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {{
                description = "SAKI Mobile 事项闹钟提醒"
                setSound(null, null)
                enableVibration(false)
            }}
            nm.createNotificationChannel(ch)
        }}

        val openIntent = Intent(context, MainActivity::class.java).apply {{
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("saki_stop_alarm", true)
        }}
        val openPi = PendingIntent.getActivity(
            context,
            88002,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val stopIntent = Intent(context, SakiAlarmReceiver::class.java).apply {{
            action = SakiAlarmReceiver.ACTION_STOP
        }}
        val stopPi = PendingIntent.getBroadcast(
            context,
            88003,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val notif = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setAutoCancel(true)
            .setContentIntent(openPi)
            .setDeleteIntent(stopPi)
            .addAction(0, "停止响铃", stopPi)
            .build()

        nm.notify(NOTIF_ID, notif)
    }}
}}
"""
    (main_activity.parent / "SakiAlarmPlayer.kt").write_text(
        alarm_player_kt, encoding="utf-8"
    )

    # 1c. SakiAlarmReceiver.kt — handles AlarmManager.setAlarmClock & Stop button
    alarm_receiver_kt = f"""package {pkg_name}

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

class SakiAlarmReceiver : BroadcastReceiver() {{
    companion object {{
        const val ACTION_TRIGGER = "com.saki.mobile.ACTION_TRIGGER_ALARM"
        const val ACTION_STOP = "com.saki.mobile.ACTION_STOP_ALARM"
    }}

    override fun onReceive(context: Context, intent: Intent) {{
        when (intent.action) {{
            ACTION_STOP -> {{
                SakiAlarmPlayer.stop(context)
            }}
            ACTION_TRIGGER -> {{
                val id = intent.getIntExtra("id", 0)
                val title = intent.getStringExtra("title") ?: "SAKI Mobile 提醒"
                val body = intent.getStringExtra("body") ?: "事项闹钟提醒"
                val useSystem = intent.getBooleanExtra("useSystem", false)
                val repeatInterval = intent.getLongExtra("repeatIntervalMillis", 0L)

                SakiAlarmPlayer.start(context, title, body, useSystem)

                // Re-schedule next occurrence for daily/weekly repeating alarms
                if (repeatInterval > 0L) {{
                    val nextTime = System.currentTimeMillis() + repeatInterval
                    val mgr = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
                    val nextIntent = Intent(context, SakiAlarmReceiver::class.java).apply {{
                        action = ACTION_TRIGGER
                        putExtra("id", id)
                        putExtra("title", title)
                        putExtra("body", body)
                        putExtra("useSystem", useSystem)
                        putExtra("repeatIntervalMillis", repeatInterval)
                    }}
                    val pi = PendingIntent.getBroadcast(
                        context,
                        id,
                        nextIntent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                    val showIntent = Intent(context, MainActivity::class.java).apply {{
                        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                        putExtra("saki_stop_alarm", true)
                    }}
                    val showPi = PendingIntent.getActivity(
                        context,
                        id + 50000,
                        showIntent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                    try {{
                        mgr.setAlarmClock(AlarmManager.AlarmClockInfo(nextTime, showPi), pi)
                    }} catch (_: SecurityException) {{
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {{
                            mgr.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, nextTime, pi)
                        }}
                    }}
                }}
            }}
        }}
    }}
}}
"""
    (main_activity.parent / "SakiAlarmReceiver.kt").write_text(
        alarm_receiver_kt, encoding="utf-8"
    )

    # 2. SakiWidgetProvider.kt
    widget_provider_kt = f"""package {pkg_name}

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

class SakiWidgetProvider : AppWidgetProvider() {{
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {{
        val prefs = context.getSharedPreferences("saki_widget_prefs", Context.MODE_PRIVATE)
        val title = prefs.getString("widget_title", "暂无已开启闹钟") ?: "暂无已开启闹钟"
        val time = prefs.getString("widget_time", "--:--") ?: "--:--"
        val count = prefs.getInt("widget_count", 0)

        for (appWidgetId in appWidgetIds) {{
            val views = RemoteViews(context.packageName, R.layout.saki_widget)
            views.setTextViewText(R.id.widget_header, "SAKI MOBILE  //  TOTAL: $count")
            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewText(R.id.widget_time, time)

            val openIntent = Intent(context, MainActivity::class.java).apply {{
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }}
            val openPending = PendingIntent.getActivity(
                context,
                1001,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, openPending)

            val newIntent = Intent(context, MainActivity::class.java).apply {{
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra("saki_action", "new_note")
            }}
            val newPending = PendingIntent.getActivity(
                context,
                1002,
                newIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_add_btn, newPending)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }}
    }}
}}
"""
    (main_activity.parent / "SakiWidgetProvider.kt").write_text(
        widget_provider_kt, encoding="utf-8"
    )

    # 3. Drawables, Layout, and Widget Provider XML
    res_dir = android_main / "res"
    (res_dir / "drawable").mkdir(parents=True, exist_ok=True)
    (res_dir / "layout").mkdir(parents=True, exist_ok=True)
    (res_dir / "xml").mkdir(parents=True, exist_ok=True)

    (res_dir / "drawable" / "saki_widget_bg.xml").write_text(
        """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#05080D" />
    <stroke android:width="1.5dp" android:color="#00E5FF" />
    <corners android:radius="8dp" />
</shape>
""",
        encoding="utf-8",
    )

    (res_dir / "drawable" / "saki_widget_btn.xml").write_text(
        """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#0A121C" />
    <stroke android:width="1.2dp" android:color="#00E5FF" />
    <corners android:radius="4dp" />
</shape>
""",
        encoding="utf-8",
    )

    (res_dir / "layout" / "saki_widget.xml").write_text(
        """<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/widget_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/saki_widget_bg"
    android:orientation="vertical"
    android:padding="12dp">

    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:gravity="center_vertical"
        android:orientation="horizontal">

        <TextView
            android:id="@+id/widget_header"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_weight="1"
            android:ellipsize="end"
            android:maxLines="1"
            android:text="SAKI MOBILE"
            android:textColor="#00E5FF"
            android:textSize="11sp"
            android:textStyle="bold" />

        <TextView
            android:id="@+id/widget_add_btn"
            android:layout_width="28dp"
            android:layout_height="24dp"
            android:background="@drawable/saki_widget_btn"
            android:gravity="center"
            android:text="+"
            android:textColor="#00E5FF"
            android:textSize="16sp"
            android:textStyle="bold" />
    </LinearLayout>

    <TextView
        android:id="@+id/widget_title"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="8dp"
        android:ellipsize="end"
        android:maxLines="1"
        android:text="暂无已开启闹钟"
        android:textColor="#FFFFFF"
        android:textSize="14sp" />

    <TextView
        android:id="@+id/widget_time"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="4dp"
        android:ellipsize="end"
        android:maxLines="1"
        android:text="--:--"
        android:textColor="#00E5FF"
        android:textSize="12sp" />
</LinearLayout>
""",
        encoding="utf-8",
    )

    (res_dir / "xml" / "saki_widget_info.xml").write_text(
        """<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:initialLayout="@layout/saki_widget"
    android:minHeight="72dp"
    android:minWidth="180dp"
    android:resizeMode="horizontal|vertical"
    android:targetCellWidth="3"
    android:targetCellHeight="1"
    android:updatePeriodMillis="1800000"
    android:widgetCategory="home_screen" />
""",
        encoding="utf-8",
    )
    print("[Android] Configured SakiWidgetProvider and sci-fi widget resources")


def configure_android() -> None:
    android_main = ROOT / "android" / "app" / "src" / "main"
    manifest_path = android_main / "AndroidManifest.xml"
    if not manifest_path.exists():
        print("[Android] AndroidManifest.xml not found, skipping Android config.")
        return

    manifest = manifest_path.read_text(encoding="utf-8")
    manifest = re.sub(
        r'android:label="[^"]*"',
        'android:label="SAKI Mobile"',
        manifest,
        count=1,
    )

    permissions = [
        "android.permission.RECORD_AUDIO",
        "android.permission.POST_NOTIFICATIONS",
        "android.permission.SCHEDULE_EXACT_ALARM",
        "android.permission.USE_EXACT_ALARM",
        "android.permission.RECEIVE_BOOT_COMPLETED",
        "android.permission.VIBRATE",
        "android.permission.WAKE_LOCK",
        "android.permission.USE_BIOMETRIC",
    ]
    perm_lines = []
    for perm in permissions:
        if perm not in manifest:
            perm_lines.append(f'    <uses-permission android:name="{perm}"/>')
    if perm_lines:
        manifest = manifest.replace(
            "<application",
            "\n".join(perm_lines) + "\n    <application",
            1,
        )

    if "ScheduledNotificationReceiver" not in manifest:
        receivers = """        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
        <receiver android:name=".SakiWidgetProvider" android:exported="true">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/saki_widget_info" />
        </receiver>
        <receiver android:name=".SakiAlarmReceiver" android:exported="false" />
    </application>"""
        manifest = manifest.replace("</application>", receivers, 1)

    manifest_path.write_text(manifest, encoding="utf-8")
    print("[Android] Updated AndroidManifest.xml")

    configure_android_widget(android_main)

    # Copy alarm sound to res/raw/saki_alarm.wav and keep it from R8 resource shrinking
    raw_dir = android_main / "res" / "raw"
    raw_dir.mkdir(parents=True, exist_ok=True)
    src_sound = ROOT / "assets" / "sounds" / "saki_alarm.wav"
    if src_sound.exists():
        shutil.copyfile(src_sound, raw_dir / "saki_alarm.wav")
        keep_xml = (
            '<?xml version="1.0" encoding="utf-8"?>\n'
            '<resources xmlns:tools="http://schemas.android.com/tools"\n'
            '    tools:keep="@raw/saki_alarm" />\n'
        )
        (raw_dir / "keep.xml").write_text(keep_xml, encoding="utf-8")
        print("[Android] Copied saki_alarm.wav and wrote res/raw/keep.xml")

    # ProGuard / R8 keep rules for flutter_local_notifications + Gson + Widget
    proguard_path = ROOT / "android" / "app" / "proguard-rules.pro"
    proguard_rules = (
        "-keepattributes Signature\n"
        "-keepattributes *Annotation*\n"
        "-keepattributes EnclosingMethod\n"
        "-keepattributes InnerClasses\n"
        "-keep class com.dexterous.** { *; }\n"
        "-keep class com.google.gson.** { *; }\n"
        "-keep class * extends com.google.gson.TypeAdapter\n"
        "-keep class * extends com.google.gson.reflect.TypeToken\n"
        "-keep class com.saki.** { *; }\n"
    )
    proguard_path.write_text(proguard_rules, encoding="utf-8")
    print("[Android] Wrote proguard-rules.pro")

    gradle_kts = ROOT / "android" / "app" / "build.gradle.kts"
    gradle_groovy = ROOT / "android" / "app" / "build.gradle"

    if gradle_kts.exists():
        txt = gradle_kts.read_text(encoding="utf-8")
        txt = txt.replace("minSdk = flutter.minSdkVersion", "minSdk = 23")
        if "sakiKeyPropsFile" not in txt:
            imports_header = (
                "import java.io.FileInputStream\n"
                "import java.util.Properties\n\n"
            )
            txt = imports_header + txt
            signing_block = """android {
    val sakiKeyPropsFile = rootProject.file("key.properties")
    val sakiKeyProps = Properties()
    if (sakiKeyPropsFile.exists()) {
        sakiKeyProps.load(FileInputStream(sakiKeyPropsFile))
    }

    signingConfigs {
        if (sakiKeyPropsFile.exists()) {
            create("release") {
                storeFile = file(sakiKeyProps.getProperty("storeFile"))
                storePassword = sakiKeyProps.getProperty("storePassword")
                keyAlias = sakiKeyProps.getProperty("keyAlias")
                keyPassword = sakiKeyProps.getProperty("keyPassword")
            }
        }
    }
"""
            txt = txt.replace("android {", signing_block, 1)
            txt = txt.replace(
                'signingConfig = signingConfigs.getByName("debug")',
                'signingConfig = if (sakiKeyPropsFile.exists()) signingConfigs.getByName("release") else signingConfigs.getByName("debug")',
                1,
            )
        if "proguard-rules.pro" not in txt:
            txt = txt.replace(
                "release {",
                'release {\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
                1,
            )
        if "isCoreLibraryDesugaringEnabled" not in txt:
            txt = txt.replace(
                "compileOptions {",
                "compileOptions {\n        isCoreLibraryDesugaringEnabled = true",
                1,
            )
            txt += (
                '\ndependencies {\n'
                '    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n'
                '}\n'
            )
        gradle_kts.write_text(txt, encoding="utf-8")
        print("[Android] Configured fixed release signing and build.gradle.kts")
    elif gradle_groovy.exists():
        txt = gradle_groovy.read_text(encoding="utf-8")
        txt = txt.replace("minSdk = flutter.minSdkVersion", "minSdk = 23")
        txt = txt.replace("minSdkVersion flutter.minSdkVersion", "minSdkVersion 23")
        if "proguard-rules.pro" not in txt:
            txt = txt.replace(
                "release {",
                'release {\n            proguardFiles getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro"',
                1,
            )
        if "coreLibraryDesugaringEnabled" not in txt:
            txt = txt.replace(
                "compileOptions {",
                "compileOptions {\n        coreLibraryDesugaringEnabled true",
                1,
            )
            txt += (
                '\ndependencies {\n'
                '    coreLibraryDesugaring "com.android.tools:desugar_jdk_libs:2.1.4"\n'
                '}\n'
            )
        gradle_groovy.write_text(txt, encoding="utf-8")
        print("[Android] Configured build.gradle")


if __name__ == "__main__":
    configure_ios()
    configure_android()
    print("Platform configuration complete.")
