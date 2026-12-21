package com.zulhaco.zulhaco_admin

import android.app.NotificationChannel
import android.app.NotificationManager
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        makeChannels()
    }

    // Phone notifications play the Zulhaco sounds (the website's admin "notify" and "payment" tones). The server
    // names the channel in each message; a channel's sound is fixed once made, so a new sound needs a new id.
    private fun makeChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(NotificationManager::class.java) ?: return
        val audio = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        for ((id, name, about) in listOf(
            Triple("zulhaco", "Work updates", "New requests, tasks, approvals and other work news"),
            Triple("zulhaco_money", "Payments", "Money received"),
        )) {
            val ch = NotificationChannel(id, name, NotificationManager.IMPORTANCE_HIGH)
            ch.description = about
            ch.setSound(Uri.parse("android.resource://$packageName/raw/$id"), audio)
            nm.createNotificationChannel(ch)
        }
    }
}
