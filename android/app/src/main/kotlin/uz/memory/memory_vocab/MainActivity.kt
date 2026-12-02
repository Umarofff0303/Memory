package uz.memory.memory_vocab

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong
import java.util.concurrent.atomic.AtomicReference

class MainActivity : FlutterActivity() {
    private val channelName = "memory/live_audio"
    private val mainHandler = Handler(Looper.getMainLooper())
    private val audioExecutor = Executors.newSingleThreadExecutor()
    private val generation = AtomicInteger(0)
    private val queuedBytesRef = AtomicReference(AtomicLong(0))
    private val maxQueuedAudioBytes = 192_000L // 4 seconds of 24 kHz mono PCM16.

    private var methodChannel: MethodChannel? = null
    // Accessed exclusively on audioExecutor to avoid cross-thread AudioTrack races.
    private var audioTrack: AudioTrack? = null
    @Volatile private var isStarted = false
    @Volatile private var destroyed = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> startAudio(result)
                "feed" -> feedAudio(call.arguments as? ByteArray, result)
                "clear" -> {
                    clearAudio()
                    result.success(null)
                }
                "stop" -> {
                    stopAudio()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun startAudio(result: MethodChannel.Result) {
        if (destroyed) {
            result.error("AUDIO_DESTROYED", "Activity yakunlangan", null)
            return
        }
        val gen = generation.incrementAndGet()
        queuedBytesRef.set(AtomicLong(0))
        isStarted = true
        try {
            audioExecutor.execute {
                releaseTrack()
                if (destroyed || generation.get() != gen) {
                    mainHandler.post { result.success(null) }
                    return@execute
                }
                try {
                    val sampleRate = 24000
                    val minBuffer = AudioTrack.getMinBufferSize(
                        sampleRate,
                        AudioFormat.CHANNEL_OUT_MONO,
                        AudioFormat.ENCODING_PCM_16BIT,
                    )
                    val track = AudioTrack.Builder()
                        .setAudioAttributes(
                            AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_MEDIA)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                                .build(),
                        )
                        .setAudioFormat(
                            AudioFormat.Builder()
                                .setSampleRate(sampleRate)
                                .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                                .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                                .build(),
                        )
                        .setBufferSizeInBytes(maxOf(minBuffer, sampleRate))
                        .setTransferMode(AudioTrack.MODE_STREAM)
                        .build()
                    if (track.state != AudioTrack.STATE_INITIALIZED) {
                        track.release()
                        isStarted = false
                        mainHandler.post {
                            result.error("AUDIO_INIT", "AudioTrack ishga tushmadi", null)
                        }
                        return@execute
                    }
                    audioTrack = track
                    track.play()
                    mainHandler.post { result.success(null) }
                } catch (error: Exception) {
                    isStarted = false
                    mainHandler.post {
                        result.error("AUDIO_INIT", error.message, null)
                    }
                }
            }
        } catch (error: Exception) {
            isStarted = false
            result.error("AUDIO_INIT", error.message, null)
        }
    }

    private fun feedAudio(bytes: ByteArray?, result: MethodChannel.Result) {
        if (destroyed || bytes == null || !isStarted) {
            result.error("AUDIO_NOT_READY", "AudioTrack tayyor emas", null)
            return
        }
        val bucket = queuedBytesRef.get()
        val queuedBytes = bucket.addAndGet(bytes.size.toLong())
        if (queuedBytes > maxQueuedAudioBytes) {
            bucket.addAndGet(-bytes.size.toLong())
            // Keep the native audio queue bounded during a slow or interrupted
            // speaker, instead of retaining an unlimited stream of PCM chunks.
            result.success(null)
            return
        }
        val currentGeneration = generation.get()
        try {
            audioExecutor.execute {
                try {
                    val track = audioTrack ?: return@execute
                    var offset = 0
                    while (
                        offset < bytes.size &&
                        !destroyed &&
                        generation.get() == currentGeneration
                    ) {
                        val written = track.write(
                            bytes,
                            offset,
                            bytes.size - offset,
                            AudioTrack.WRITE_NON_BLOCKING,
                        )
                        if (written < 0) break
                        if (written == 0) {
                            Thread.sleep(5)
                            continue
                        }
                        offset += written
                    }
                } catch (_: Exception) {
                    // The player may be stopped or flushed while writing a chunk.
                } finally {
                    bucket.addAndGet(-bytes.size.toLong())
                }
            }
        } catch (_: Exception) {
            bucket.addAndGet(-bytes.size.toLong())
        }
        result.success(null)
    }

    private fun clearAudio() {
        if (destroyed || !isStarted) return
        val gen = generation.incrementAndGet()
        queuedBytesRef.set(AtomicLong(0))
        try {
            audioExecutor.execute {
                if (destroyed || generation.get() != gen) return@execute
                val track = audioTrack ?: return@execute
                try {
                    track.pause()
                    track.flush()
                    track.play()
                } catch (_: Exception) {
                }
            }
        } catch (_: Exception) {
        }
    }

    private fun stopAudio() {
        isStarted = false
        generation.incrementAndGet()
        queuedBytesRef.set(AtomicLong(0))
        if (destroyed) return
        try {
            audioExecutor.execute { releaseTrack() }
        } catch (_: Exception) {
        }
    }

    private fun releaseTrack() {
        val track = audioTrack
        audioTrack = null
        if (track != null) {
            try {
                track.pause()
                track.flush()
                track.stop()
            } catch (_: Exception) {
            } finally {
                track.release()
            }
        }
    }

    override fun onDestroy() {
        destroyed = true
        isStarted = false
        generation.incrementAndGet()
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        try {
            audioExecutor.execute { releaseTrack() }
        } catch (_: Exception) {
        }
        audioExecutor.shutdown()
        super.onDestroy()
    }
}
