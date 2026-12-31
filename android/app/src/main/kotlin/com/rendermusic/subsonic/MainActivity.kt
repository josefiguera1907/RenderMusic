package com.rendermusic.subsonic

import android.os.Handler
import android.os.Looper
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLException
import com.yausername.youtubedl_android.YoutubeDLRequest
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import kotlin.concurrent.thread

class MainActivity : AudioServiceActivity() {
    private val main = Handler(Looper.getMainLooper())
    private val ffmpegProcesses = ConcurrentHashMap<String, Process>()

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        val messenger = engine.dartExecutor.binaryMessenger
        val ytdl = MethodChannel(messenger, "rendermusic/ytdl")
        val ffmpeg = MethodChannel(messenger, "rendermusic/ffmpeg")

        ytdl.setMethodCallHandler { call, result ->
            when (call.method) {
                "init" -> thread {
                    try {
                        YoutubeDL.init(applicationContext)
                        FFmpeg.init(applicationContext)
                        main.post { result.success(true) }
                    } catch (e: Exception) {
                        main.post { result.error("init", e.message ?: "init failed", null) }
                    }
                }
                "run" -> runYtdl(ytdl, call, result)
                "cancel" -> {
                    call.argument<String>("id")?.let { YoutubeDL.destroyProcessById(it) }
                    result.success(true)
                }
                "version" -> result.success(YoutubeDL.versionName(applicationContext))
                else -> result.notImplemented()
            }
        }

        ffmpeg.setMethodCallHandler { call, result ->
            when (call.method) {
                "run" -> runFfmpeg(ffmpeg, call, result)
                "cancel" -> {
                    call.argument<String>("id")?.let { ffmpegProcesses.remove(it)?.destroy() }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun arguments(call: MethodCall): List<String> =
        call.argument<List<String>>("args") ?: emptyList()

    private fun emitLine(channel: MethodChannel, id: String, line: String) {
        main.post { channel.invokeMethod("line", mapOf("id" to id, "line" to line)) }
    }

    private fun runYtdl(channel: MethodChannel, call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id") ?: ""
        val args = arguments(call)
        if (args.isEmpty()) {
            result.error("args", "no arguments", null)
            return
        }
        thread {
            try {
                val request = YoutubeDLRequest(listOf(args.last())).addCommands(args.dropLast(1))
                val response = YoutubeDL.execute(request, id) { _, _, line -> emitLine(channel, id, line) }
                val err = response.err
                main.post { result.success(mapOf("exit" to response.exitCode, "err" to err)) }
            } catch (e: YoutubeDL.CanceledException) {
                main.post { result.success(mapOf("exit" to -1, "err" to "cancelled")) }
            } catch (e: YoutubeDLException) {
                val message = e.message ?: ""
                main.post { result.success(mapOf("exit" to 1, "err" to message)) }
            } catch (e: Exception) {
                main.post { result.error("run", e.message ?: "yt-dlp failed", null) }
            }
        }
    }

    private fun runFfmpeg(channel: MethodChannel, call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id") ?: ""
        val args = arguments(call)
        thread {
            try {
                val binary = File(applicationInfo.nativeLibraryDir, "libffmpeg.so")
                val builder = ProcessBuilder(listOf(binary.absolutePath) + args)
                builder.environment().putAll(toolEnvironment())
                val process = builder.start()
                ffmpegProcesses[id] = process
                val output = process.errorStream.bufferedReader(Charsets.UTF_8).use { it.readText() } +
                    process.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
                val exit = process.waitFor()
                ffmpegProcesses.remove(id)
                main.post { result.success(mapOf("exit" to exit, "err" to output)) }
            } catch (e: Exception) {
                main.post { result.error("run", e.message ?: "ffmpeg failed", null) }
            }
        }
    }

    private fun toolEnvironment(): Map<String, String> {
        val packages = File(noBackupFilesDir, "youtubedl-android/packages")
        val python = File(packages, "python/usr").absolutePath
        val libs = listOf("python", "ffmpeg", "aria2c")
            .joinToString(":") { File(packages, "$it/usr/lib").absolutePath }
        return mapOf(
            "LD_LIBRARY_PATH" to libs,
            "SSL_CERT_FILE" to "$python/etc/tls/cert.pem",
            "PATH" to (System.getenv("PATH") + ":" + applicationInfo.nativeLibraryDir),
            "PYTHONHOME" to python,
            "HOME" to python,
            "TMPDIR" to cacheDir.absolutePath,
        )
    }

    override fun onDestroy() {
        ffmpegProcesses.values.forEach { it.destroy() }
        super.onDestroy()
    }
}
