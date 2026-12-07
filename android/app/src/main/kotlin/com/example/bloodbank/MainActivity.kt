package com.example.bloodbank

import android.app.NotificationChannel
import android.app.NotificationManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannels()
    }

    /**
     * Android 8+ notification channels used by the server push
     * (functions/src/triggers/notifications.ts sends `android.notification.channelId`):
     *  - `sos`: urgent SOS alerts — high importance (heads-up), alarm-like sound, vibration.
     *  - `default`: everything else (requests, chat, updates, missed calls).
     * The incoming-call channel is created by flutter_callkit_incoming itself.
     * Idempotent: re-creating an existing channel only updates its name/description.
     */
    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return

        val alarmSound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        val sos = NotificationChannel(
            CHANNEL_SOS,
            getString(R.string.channel_sos_name),
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = getString(R.string.channel_sos_description)
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 600, 300, 600, 300, 600)
            enableLights(true)
            setSound(
                alarmSound,
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
        }
        val general = NotificationChannel(
            CHANNEL_DEFAULT,
            getString(R.string.channel_default_name),
            NotificationManager.IMPORTANCE_DEFAULT,
        ).apply {
            description = getString(R.string.channel_default_description)
        }
        manager.createNotificationChannel(sos)
        manager.createNotificationChannel(general)
    }

    companion object {
        const val CHANNEL_SOS = "sos"
        const val CHANNEL_DEFAULT = "default"
    }
}
