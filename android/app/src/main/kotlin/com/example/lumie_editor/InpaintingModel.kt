package com.example.lumie_editor

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import java.io.File
import java.net.URL
import java.nio.FloatBuffer
import java.security.MessageDigest
import javax.net.ssl.HttpsURLConnection

internal object InpaintingModel {
    private const val side = 512L
    private const val modelSize = 62_074_990L
    private val environment by lazy { OrtEnvironment.getEnvironment() }
    private var session: OrtSession? = null
    private var activeDigest: String? = null

    @Synchronized
    fun predict(context: Context, input: FloatArray, url: String, sha256: String): FloatArray {
        require(input.size.toLong() == 4 * side * side)
        if (session == null || activeDigest != sha256) {
            require(sha256.matches(Regex("[0-9a-f]{64}")))
            val path = downloadModel(context, url, sha256)
            val loaded = OrtSession.SessionOptions().use { options ->
                options.setIntraOpNumThreads(Runtime.getRuntime().availableProcessors().coerceIn(1, 4))
                environment.createSession(path.absolutePath, options)
            }
            session?.close()
            session = loaded
            activeDigest = sha256
        }
        return OnnxTensor.createTensor(
            environment, FloatBuffer.wrap(input), longArrayOf(1, 4, side, side),
        ).use { tensor ->
            requireNotNull(session).run(mapOf("input" to tensor)).use { result ->
                val output = result.get("output").orElse(null) as OnnxTensor
                val buffer = output.floatBuffer
                FloatArray(buffer.remaining()).also { buffer.get(it) }
            }
        }
    }

    private fun downloadModel(context: Context, url: String, sha256: String): File {
        val destination = File(context.cacheDir, "lama-$sha256.onnx")
        if (destination.length() == modelSize) return destination

        val temporary = File.createTempFile("lama-", ".part", context.cacheDir)
        val connection = URL(url).openConnection() as HttpsURLConnection
        connection.connectTimeout = 15_000
        connection.readTimeout = 30_000
        try {
            check(connection.responseCode == HttpsURLConnection.HTTP_OK) {
                "Model download failed (HTTP ${connection.responseCode})"
            }
            val digest = MessageDigest.getInstance("SHA-256")
            var size = 0L
            connection.inputStream.buffered().use { source ->
                temporary.outputStream().buffered().use { target ->
                    val buffer = ByteArray(128 * 1024)
                    while (true) {
                        val count = source.read(buffer)
                        if (count == -1) break
                        size += count
                        check(size <= modelSize) { "Unexpected model size" }
                        digest.update(buffer, 0, count)
                        target.write(buffer, 0, count)
                    }
                }
            }
            val actual = digest.digest().joinToString("") { "%02x".format(it) }
            check(size == modelSize && actual == sha256) { "Model checksum mismatch" }
            check(temporary.renameTo(destination)) { "Could not cache the model" }
            return destination
        } finally {
            connection.disconnect()
            temporary.delete()
        }
    }
}
