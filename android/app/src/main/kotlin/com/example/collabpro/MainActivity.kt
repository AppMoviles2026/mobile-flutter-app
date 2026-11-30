package com.example.collabpro

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var saveResult: MethodChannel.Result? = null
    private var saveBytes: ByteArray? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "collabpro/private_files")
            .setMethodCallHandler { call, result ->
                if (call.method != "save") {
                    result.notImplemented()
                } else if (saveResult != null) {
                    result.error("SAVE_IN_PROGRESS", "Ya hay un guardado en curso.", null)
                } else {
                    val data = call.argument<ByteArray>("bytes")
                    val name = call.argument<String>("name")
                    val mime = call.argument<String>("mediaType")
                    if (data == null || data.isEmpty() || data.size > 10 * 1024 * 1024 || name.isNullOrBlank()) {
                        result.error("INVALID_FILE", "El archivo no es válido.", null)
                    } else {
                        saveResult = result
                        saveBytes = data
                        try {
                            startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = mime ?: "application/octet-stream"
                                putExtra(Intent.EXTRA_TITLE, name)
                            }, SAVE_DOCUMENT)
                        } catch (_: Exception) {
                            saveResult = null
                            saveBytes = null
                            result.error("SAVE_UNAVAILABLE", "No se pudo abrir el selector de destino.", null)
                        }
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "collabpro/sharing")
            .setMethodCallHandler { call, result ->
                if (call.method != "share") {
                    result.notImplemented()
                } else {
                    val text = call.argument<String>("text")
                    if (text.isNullOrBlank() || text.length > 2048) {
                        result.error("INVALID_TEXT", "El enlace o código no es válido.", null)
                    } else {
                        try {
                            val send = Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, text)
                            }
                            startActivity(Intent.createChooser(send, "Compartir mecanismo"))
                            result.success(null)
                        } catch (_: Exception) {
                            result.error("SHARE_UNAVAILABLE", "No se pudo abrir el menú para compartir.", null)
                        }
                    }
                }
            }

    }

    @Deprecated("Android activity result bridge")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE_DOCUMENT) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = saveResult ?: return
        val bytes = saveBytes
        saveResult = null
        saveBytes = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || bytes == null) {
            result.success(false)
            return
        }
        Thread {
            try {
                val stream = contentResolver.openOutputStream(uri)
                    ?: throw java.io.IOException("Destino no disponible")
                stream.use { it.write(bytes) }
                runOnUiThread { result.success(true) }
            } catch (_: Exception) {
                runOnUiThread { result.error("SAVE_FAILED", "No se pudo guardar el archivo.", null) }
            }
        }.start()
    }

    override fun onDestroy() {
        saveResult?.error("SAVE_INTERRUPTED", "Se interrumpió el guardado.", null)
        saveResult = null
        saveBytes = null
        super.onDestroy()
    }

    companion object { private const val SAVE_DOCUMENT = 4107 }
}
