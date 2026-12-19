package com.gooseberrydevelopment.pinepods.audio

import android.app.*
import android.content.Intent
import android.media.MediaPlayer
import android.os.*
import android.widget.Toast
import androidx.core.app.NotificationCompat
import androidx.media3.common.Player
import com.gooseberrydevelopment.pinepods.R
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

internal class QuickControls(
    private val service: Service,
    private val player: () -> Player?,
    private val refresh: () -> Unit
) {
    companion object {
        var current = WeakReference<QuickControls>(null)
        const val NOTIFICATION = 814
    }

    private val handler = Handler(Looper.getMainLooper())
    private val notifications = service.getSystemService(NotificationManager::class.java)
    var channel: MethodChannel? = null
    var token: String? = null
        private set
    val active get() = token != null
    var sparkle = false
    var editing = false
    private var sound = "off"
    private var skip = 0
    private var previous = -1L
    private var breaks = listOf<Long>()
    private var cue: MediaPlayer? = null
    private val clear = Runnable { sparkle = false; refresh() }

    fun cancelCue() {
        cue?.release()
        cue = null
    }

    fun reset() {
        token = null
        editing = false
        previous = -1
        sound = "off"
        skip = 0
        breaks = emptyList()
        cue?.release()
        cue = null
        sparkle = false
        handler.removeCallbacks(clear)
        notifications.cancel(NOTIFICATION)
        refresh()
    }

    fun attach(id: String?) {
        reset()
        token = id ?: return
        current = WeakReference(this)
        refresh()
        load()
    }

    fun load() {
        call("quickProfile") { data ->
            if (data == null) return@call
            skip = (data?.get("skip") as? Int) ?: 30
            sound = data?.get("sound") as? String ?: "off"
            breaks = (data?.get("breaks") as? List<*>)?.mapNotNull { (it as? Number)?.toLong() } ?: emptyList()
        }
    }

    fun call(name: String, fields: Map<String, Any> = emptyMap(), reply: (Map<*, *>?) -> Unit) {
        val id = token
        val bridge = channel
        if (id == null || bridge == null) return reply(null)
        bridge.invokeMethod(name, fields + ("token" to id), object : MethodChannel.Result {
            override fun success(result: Any?) = reply(if (id == token) result as? Map<*, *> else null)
            override fun error(code: String, message: String?, details: Any?) = reply(null)
            override fun notImplemented() = reply(null)
        })
    }

    fun sweep(): Boolean {
        val p = player() ?: return false
        if (!active || p.currentMediaItem == null || editing) return false
        val ms = p.currentPosition
        if (skip > 0 && p.isCurrentMediaItemSeekable) {
            val target = ms + skip * 1000L
            p.seekTo(if (p.duration > 0) target.coerceAtMost(p.duration) else target)
        }
        sparkle = true
        refresh()
        handler.removeCallbacks(clear)
        handler.postDelayed(clear, 1400)
        call("quickSweep", mapOf("ms" to ms)) {
            val message = if (it?.get("ok") == true) "Thanks for helping clean this up!" else "Ad report failed. Please retry."
            Toast.makeText(service, message, Toast.LENGTH_SHORT).show()
        }
        return true
    }

    fun playback(): Player? = player()
    fun open() {
        val id = token ?: return
        val intent = Intent(service, QuickNoteActivity::class.java)
            .putExtra("token", id).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        // System UI can decline a direct launch from a background session command.
        runCatching { service.startActivity(intent) }
        handler.postDelayed({
            if (editing || token != id) return@postDelayed
            if (!notifications.areNotificationsEnabled()) {
                Toast.makeText(service, "Enable notifications in Cleanroom settings for quick notes", Toast.LENGTH_LONG).show()
                return@postDelayed
            }
            val name = "quick_notes"
            if (Build.VERSION.SDK_INT >= 26) notifications.createNotificationChannel(
                NotificationChannel(name, "Quick notes", NotificationManager.IMPORTANCE_HIGH))
            val tap = PendingIntent.getActivity(service, NOTIFICATION, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val notification = NotificationCompat.Builder(service, name)
                .setSmallIcon(R.drawable.ic_quick_note).setContentTitle("Take a quick note")
                .setContentText("Tap to pause and write at this moment")
                .setContentIntent(tap).setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setAutoCancel(true).setTimeoutAfter(30000).build()
            runCatching { notifications.notify(NOTIFICATION, notification) }
        }, 850)
    }

    // Only play a cue when normal playback crosses a cut. Never seek the podcast clock.
    fun tick() {
        val p = player() ?: return
        val now = p.currentPosition
        val from = previous
        previous = now
        if (!p.isPlaying || sound == "off" || cue != null || editing || from < 0 ||
            now - from !in 1..4000 || breaks.none { it > from && it <= now }) return
        val sample = runCatching {
            MediaPlayer.create(service, if (sound == "chime") R.raw.chime else R.raw.breathe)
        }.getOrNull() ?: return
        cue = sample
        p.pause()
        val pausedAt = p.currentPosition
        fun finish() {
            if (cue !== sample) return
            cue = null
            sample.release()
            if (active && !editing && kotlin.math.abs(p.currentPosition - pausedAt) <= 100 && !p.playWhenReady) p.play()
        }
        sample.setOnCompletionListener { finish() }
        sample.setOnErrorListener { _, _, _ -> finish(); true }
        runCatching { sample.start() }.onFailure { finish() }
    }
}
