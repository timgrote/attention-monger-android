package com.gooseberrydevelopment.pinepods.audio

import android.app.Activity
import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.text.InputFilter
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.inputmethod.InputMethodManager
import android.widget.*
import java.util.UUID

/** Isolated, write-only composer. No account secrets, prior notes or app navigation. */
class QuickNoteActivity : Activity() {
    private val controls get() = QuickControls.current.get()
    private val token get() = intent.getStringExtra("token")
    private var resumeAudio = false
    private var submitted = false
    private val requestId = UUID.randomUUID().toString()
    private val mint = Color.rgb(150,239,215)
    private val navy = Color.rgb(16,29,48)
    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
    private fun pill(color: Int) = GradientDrawable().apply { setColor(color); cornerRadius = dp(28).toFloat() }
    private fun label(value: String, size: Float) = TextView(this).apply {
        text = value; textSize = size; setTextColor(Color.WHITE)
    }
    private fun button(title: String) = Button(this).apply {
        text = title; isAllCaps = false; minHeight = dp(48); setTextColor(Color.WHITE)
        background = pill(Color.rgb(36,54,76)); setPadding(dp(10),0,dp(10),0)
    }
    private fun row(vararg views: View) = LinearLayout(this).apply {
        views.forEach { addView(it, LinearLayout.LayoutParams(0,dp(50),1f).apply { setMargins(dp(3),0,dp(3),0) }) }
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val c = controls
        val p = c?.playback()
        if (c == null || p == null || token == null || c.token != token || p.currentMediaItem == null) {
            finish(); return
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        if (android.os.Build.VERSION.SDK_INT >= 27) setShowWhenLocked(true)
        else window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED)
        c.editing = true
        getSystemService(NotificationManager::class.java).cancel(QuickControls.NOTIFICATION)
        val ms = p.currentPosition
        resumeAudio = p.playWhenReady
        p.pause()
        val pad = dp(20)
        val body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad,pad,pad,pad)
        }
        val scroll = ScrollView(this).apply {
            setBackgroundColor(navy)
            addView(body)
            setOnApplyWindowInsetsListener { v, ins ->
                v.setPadding(0,ins.systemWindowInsetTop,0,ins.systemWindowInsetBottom)
                ins
            }
        }
        body.addView(label("Quick note",24f).apply { setTypeface(null,Typeface.BOLD) })
        body.addView(label("Paused at %d:%02d".format(ms/60000,ms/1000%60),15f).apply { setTextColor(mint) })
        val input = EditText(this).apply {
            hint = "What caught your attention?"
            setHintTextColor(Color.LTGRAY); setTextColor(Color.WHITE); textSize = 18f
            gravity = Gravity.TOP; minLines = 3; maxLines = 6
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE or InputType.TYPE_TEXT_FLAG_CAP_SENTENCES
            filters = arrayOf(InputFilter.LengthFilter(4000))
            isSaveEnabled = false
            if (android.os.Build.VERSION.SDK_INT >= 26) {
                importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
                imeOptions = imeOptions or android.view.inputmethod.EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING
            }
        }
        body.addView(input)
        val everyone = button("Everyone")
        val mine = button("Only me")
        val hint = label("Checking your note settings…",14f).apply { setPadding(0,dp(10),0,dp(14)) }
        val send = button("Save & resume")
        val cancel = button("Cancel")
        body.addView(row(everyone,mine)); body.addView(hint); body.addView(row(cancel,send))
        setContentView(scroll)
        var shared = false
        val keyguard = getSystemService(KeyguardManager::class.java)
        var allow = false
        fun canShare() = allow || !keyguard.isKeyguardLocked
        fun choose(public: Boolean) {
            shared = public && canShare()
            for (b in listOf(everyone,mine)) {
                val selected = (b === everyone) == shared
                b.background = pill(if (selected) mint else Color.rgb(36,54,76))
                b.setTextColor(if (selected) navy else Color.WHITE)
                b.isSelected = selected
            }
            send.text = if (shared) "Share & resume" else "Save & resume"
            hint.text = if (shared) "Everyone on this server can read and reply."
                else if (canShare()) "Only you can see this note." else "Only you · Sharing while locked is off in Settings."
        }
        fun enable(on: Boolean) {
            send.isEnabled = on; everyone.isEnabled = on && canShare(); mine.isEnabled = on
            everyone.alpha = if (everyone.isEnabled) 1f else .45f
        }
        enable(false)
        everyone.setOnClickListener { choose(true) }
        mine.setOnClickListener { choose(false) }
        cancel.setOnClickListener { finish() }
        fun load() {
            c.call("quickProfile") { data ->
                if (isFinishing || isDestroyed) return@call
                if (data == null) {
                    hint.text = "Couldn’t load note settings. Check your connection."
                    send.text = "Retry"; send.isEnabled = true
                    send.setOnClickListener { enable(false); load() }
                    return@call
                }
                allow = data["allow"] == true
                choose(data["visibility"] == "public")
                enable(true)
                send.background = pill(mint); send.setTextColor(navy)
                send.setOnClickListener {
                    val text = input.text.toString().trim()
                    if (text.isBlank()) { input.error = "Enter a note"; return@setOnClickListener }
                    if (shared && !canShare()) { choose(false); return@setOnClickListener }
                    if (c.token != token) { hint.text = "The episode changed. Close and try again."; return@setOnClickListener }
                    enable(false); input.isEnabled = false; cancel.isEnabled = false; submitted = true
                    hint.text = "Saving…"
                    c.call("quickSave", mapOf("id" to requestId, "ms" to ms, "text" to text,
                        "visibility" to if (shared) "public" else "private")) { response ->
                        if (isDestroyed) return@call
                        if (response?.get("ok") == true) {
                            Toast.makeText(this, if (shared) "Shared with everyone" else "Saved just for you", Toast.LENGTH_SHORT).show()
                            finish()
                        } else {
                            submitted = false
                            cancel.isEnabled = true; send.isEnabled = true
                            hint.text = "Couldn’t confirm delivery. Retry the same note or cancel."
                        }
                    }
                }
            }
        }
        load()
        input.requestFocus()
        input.postDelayed({ getSystemService(InputMethodManager::class.java).showSoftInput(input,InputMethodManager.SHOW_IMPLICIT) },180)
    }

    override fun onDestroy() {
        controls?.let { c ->
            if (token == c.token) {
                c.editing = false
                if (resumeAudio && isFinishing) c.playback()?.play()
            }
        }
        super.onDestroy()
    }
}
