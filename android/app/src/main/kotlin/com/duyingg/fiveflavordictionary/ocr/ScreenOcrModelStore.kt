package com.duyingg.fiveflavordictionary

import android.content.Context
import android.os.Build
import java.io.File
import java.security.MessageDigest

/** Private, non-backed-up runtime copies. Canonical weights remain bundled for offline use. */
internal object ScreenOcrModelStore {
    val models = linkedMapOf(
        "ch_PP-OCRv5_rec_mobile.onnx" to "5825fc7ebf84ae7a412be049820b4d86d77620f204a041697b0494669b1742c5",
        "PP-OCRv6_rec_small.onnx" to "6f327246b50388f3c176ae304bd95767ea6dc0c9ae92153ef8cbe210b3c14884",
    )
    data class Location(val models: File, val graphCache: File)

    fun prepare(context: Context): Location {
        val directory = File(context.noBackupFilesDir, "screen-ocr/weights-v1")
        check(directory.isDirectory || directory.mkdirs()) { "Cannot prepare OCR storage" }
        for ((name, expected) in models) {
            val destination = File(directory, name)
            if (destination.isFile && digest(destination) == expected) continue
            val pending = File(directory, "$name.pending")
            try {
                context.assets.open("ocr/$name").use { input ->
                    pending.outputStream().buffered().use { output -> input.copyTo(output, 65536) }
                }
                check(digest(pending) == expected) { "OCR asset checksum mismatch: $name" }
                if (destination.exists()) check(destination.delete())
                check(pending.renameTo(destination)) { "Cannot install OCR model: $name" }
            } finally { pending.delete() }
        }
        val fingerprint = MessageDigest.getInstance("SHA-256").digest(Build.FINGERPRINT.toByteArray())
            .take(8).joinToString("") { "%02x".format(it) }
        val abi = Build.SUPPORTED_ABIS.firstOrNull() ?: "unknown"
        val weights = MessageDigest.getInstance("SHA-256").digest(models.values.joinToString().toByteArray())
            .take(8).joinToString("") { "%02x".format(it) }
        // Optimized graphs are disposable; Android can reclaim them under storage pressure.
        return Location(directory, File(context.cacheDir, "screen-ocr/ort-1.23.2/$weights/$abi/$fingerprint"))
    }

    private fun digest(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().buffered().use { input ->
            val buffer = ByteArray(65536)
            while (true) { val count = input.read(buffer); if (count < 0) break; digest.update(buffer, 0, count) }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
}
