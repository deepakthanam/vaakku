package com.vaakku.app

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import java.util.ArrayDeque
import kotlin.concurrent.thread

/**
 * PCM16 24 kHz playback tagged as voice communication, on the same audio mode as the
 * VOICE_COMMUNICATION microphone, so the platform echo canceller has it as its reference.
 * [flush] holds the same lock as the writer: once it returns, no older audio can reach the track.
 */
class VoicePlayer(context: Context) {
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val lock = Object()
    private val queue = ArrayDeque<ByteArray>()
    private var offset = 0
    private var track: AudioTrack? = null
    private var running = false
    private var savedMode = AudioManager.MODE_NORMAL

    fun start(rate: Int, speaker: Boolean) {
        stop()
        savedMode = audio.mode
        audio.mode = AudioManager.MODE_IN_COMMUNICATION
        setSpeaker(speaker)
        val min = AudioTrack.getMinBufferSize(rate, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
        val format = AudioFormat.Builder()
            .setSampleRate(rate)
            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .build()
        val builder = AudioTrack.Builder().setAudioAttributes(attrs).setAudioFormat(format)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .setBufferSizeInBytes(maxOf(min, rate / 5 * 2)) // at least 200 ms
        if (Build.VERSION.SDK_INT >= 26) builder.setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
        val t = builder.build()
        synchronized(lock) {
            track = t
            running = true
        }
        t.play()
        thread(name = "vaakku-play", isDaemon = true) { writer(t) }
    }

    private fun writer(t: AudioTrack) {
        while (true) {
            synchronized(lock) {
                if (!running || track !== t) return
                val head = queue.peekFirst()
                if (head == null) {
                    lock.wait(100)
                } else {
                    val n = t.write(head, offset, head.size - offset, AudioTrack.WRITE_NON_BLOCKING)
                    if (n < 0) {
                        queue.clear()
                        offset = 0
                        return
                    }
                    offset += n
                    if (offset >= head.size) {
                        queue.pollFirst()
                        offset = 0
                    } else {
                        lock.wait(10) // the track is full; let it drain, and let flush in
                    }
                }
            }
        }
    }

    fun play(bytes: ByteArray) {
        if (bytes.isEmpty()) return
        synchronized(lock) {
            if (!running) return
            queue.addLast(bytes)
            lock.notifyAll()
        }
    }

    fun flush() {
        synchronized(lock) {
            queue.clear()
            offset = 0
            track?.run {
                pause()
                flush()
                play()
            }
        }
    }

    fun stop() {
        synchronized(lock) {
            if (!running) return
            running = false
            queue.clear()
            offset = 0
            track?.run {
                pause()
                flush()
                release()
            }
            track = null
            lock.notifyAll()
        }
        if (Build.VERSION.SDK_INT >= 31) audio.clearCommunicationDevice()
        else @Suppress("DEPRECATION") run { audio.isSpeakerphoneOn = false }
        audio.mode = savedMode
    }

    fun setSpeaker(on: Boolean) {
        if (Build.VERSION.SDK_INT >= 31) {
            val wanted = if (on) AudioDeviceInfo.TYPE_BUILTIN_SPEAKER else AudioDeviceInfo.TYPE_BUILTIN_EARPIECE
            val device = audio.availableCommunicationDevices.firstOrNull { it.type == wanted }
            if (device != null) audio.setCommunicationDevice(device) else audio.clearCommunicationDevice()
        } else {
            @Suppress("DEPRECATION")
            audio.isSpeakerphoneOn = on
        }
    }
}
