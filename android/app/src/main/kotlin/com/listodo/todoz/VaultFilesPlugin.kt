package com.listodo.todoz

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.Context
import android.net.Uri
import androidx.documentfile.provider.DocumentFile
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Vault file access over the Android Storage Access Framework.
 *
 * The user picks the Obsidian vault folder once via
 * ACTION_OPEN_DOCUMENT_TREE; we take a *persistable* read/write URI
 * permission and then serve plain file operations (list/read/write/delete)
 * for paths relative to the vault root.
 *
 * This is the only way to touch shared storage on privacy-focused Android
 * builds (GrapheneOS has no "All files access" screen at all).
 */
class VaultFilesPlugin : FlutterPlugin {

    companion object {
        const val REQ_OPEN_VAULT = 0x4C1570
        const val CHANNEL = "listodo/vault"
        const val RESULT_CHANNEL = "listodo/vault_result"
        const val RESULT_OPEN_VAULT = "openVaultResult"
    }

    private lateinit var channel: MethodChannel
    private lateinit var resultChannel: MethodChannel
    private var appContext: Context? = null
    private var activity: Activity? = null
    /// A SAF picker was launched and its outcome has not been reported yet.
    private var pickerInFlight = false

    // ------------------------------------------------------------ lifecycle

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL)
        resultChannel = MethodChannel(binding.binaryMessenger, RESULT_CHANNEL)
        channel.setMethodCallHandler { call, result -> handle(call, result) }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        appContext = null
        activity = null
        pickerInFlight = false
    }

    /// Called from MainActivity when it is created with the activity.
    fun setActivity(activity: Activity) {
        this.activity = activity
    }

    /** Handles the ACTION_OPEN_DOCUMENT_TREE result (see MainActivity). */
    fun handleOpenResult(resultCode: Int, data: Intent?) {
        pickerInFlight = false
        val uri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri != null) {
            try {
                val flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                appContext?.contentResolver?.takePersistableUriPermission(uri, flags)
            } catch (e: Exception) {
                // Keep going with the transient grant; the app will notice on
                // next launch via hasAccess and ask to pick again.
            }
        }
        // Push the outcome to Dart instead of replying to a stored
        // MethodChannel.Result. A reply is one-shot, and Android can deliver
        // this activity result after the original reply was already closed
        // (duplicate delivery on some ROMs, engine teardown) — replying again
        // throws "IllegalStateException: Reply already submitted" and kills
        // the app on the main thread.
        try {
            resultChannel.invokeMethod(
                RESULT_OPEN_VAULT,
                mapOf("uri" to (uri?.toString() ?: null))
            )
        } catch (e: Exception) {
            // Dart side is gone (isolate dead, messenger closed) — there is
            // no one to report to.
        }
    }

    // ------------------------------------------------------------------ api

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val ctx = appContext
            ?: run { result.error("no_context", "plugin not attached", null); return }
        try {
            when (call.method) {
                "openVault" -> {
                    val act = activity
                    when {
                        act == null ->
                            result.error("no_activity", "no activity bound", null)
                        pickerInFlight ->
                            // Double-tap: a picker is already on its way.
                            result.success(true)
                        else -> {
                            // Do NOT add CATEGORY_OPENABLE here: it is not
                            // needed for OPEN_DOCUMENT_TREE and breaks intent
                            // resolution on devices whose picker doesn't
                            // declare it (e.g. GrapheneOS DocumentsUI) —
                            // "No activity found to handle intent".
                            val intent =
                                Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                                    addFlags(
                                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                                    )
                                }
                            pickerInFlight = true
                            try {
                                act.startActivityForResult(intent, REQ_OPEN_VAULT)
                            } catch (e: ActivityNotFoundException) {
                                pickerInFlight = false
                                result.error(
                                    "no_picker",
                                    "No system file picker was found on this " +
                                        "device. Enable the built-in 'Files' " +
                                        "app (com.android.documentsui) and " +
                                        "try again.",
                                    null
                                )
                                return
                            }
                            result.success(true)
                        }
                    }
                }
                "hasAccess" -> result.success(hasAccess(ctx, arg(call, "uri")))
                "looksLikeObsidian" ->
                    result.success(looksLikeObsidian(ctx, arg(call, "uri")))
                "ensureDir" -> {
                    ensureDir(ctx, arg(call, "uri"), arg(call, "path"))
                    result.success(true)
                }
                "listDir" ->
                    result.success(listDir(ctx, arg(call, "uri"), arg(call, "path", "")))
                "read" -> result.success(readFile(ctx, arg(call, "uri"), arg(call, "path")))
                "write" -> {
                    writeFile(ctx, arg(call, "uri"), arg(call, "path"), arg(call, "content"))
                    result.success(true)
                }
                "delete" -> {
                    deleteFile(ctx, arg(call, "uri"), arg(call, "path"))
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("io_error", e.message ?: "io error", null)
        }
    }

    private fun arg(call: MethodCall, key: String, default: String? = null): String {
        val v = call.argument<String>(key) ?: default
            ?: throw IllegalArgumentException("missing argument: $key")
        return v
    }

    // ------------------------------------------------------------- helpers

    private fun hasAccess(ctx: Context, uriString: String): Boolean {
        val uri = Uri.parse(uriString)
        return ctx.contentResolver.persistedUriPermissions.any {
            it.uri == uri && it.isReadPermission && it.isWritePermission
        }
    }

    private fun looksLikeObsidian(ctx: Context, uriString: String): Boolean {
        return try {
            val root = DocumentFile.fromTreeUri(ctx, Uri.parse(uriString))
            root?.findFile(".obsidian")?.exists() == true
        } catch (e: Exception) {
            false
        }
    }

    private fun resolveDir(ctx: Context, treeUri: Uri, relPath: String): DocumentFile? {
        val root = DocumentFile.fromTreeUri(ctx, treeUri) ?: return null
        if (relPath.isEmpty()) return root
        var current: DocumentFile? = root
        for (part in relPath.split("/").filter { it.isNotEmpty() }) {
            current = current?.findFile(part)
            if (current == null) break
        }
        return current
    }

    private fun ensureDir(ctx: Context, uriString: String, relPath: String) {
        if (relPath.isEmpty()) return
        val root = DocumentFile.fromTreeUri(ctx, Uri.parse(uriString)) 
            ?: throw IllegalStateException("bad tree uri")
        var current = root
        for (part in relPath.split("/").filter { it.isNotEmpty() }) {
            var next = current.findFile(part)
            if (next == null || !next.isDirectory) {
                next = current.createDirectory(part)
            }
            current = next ?: throw IllegalStateException("could not create folder: $part")
        }
    }

    private fun listDir(ctx: Context, uriString: String, relPath: String): ArrayList<HashMap<String, Any>> {
        val dir = resolveDir(ctx, treeUri = Uri.parse(uriString), relPath)
            ?: throw IllegalStateException("folder not found: $relPath")
        val out = ArrayList<HashMap<String, Any>>()
        val files = dir.listFiles()
        if (files != null) {
            for (file in files) {
                val map = HashMap<String, Any>()
                map["name"] = file.name ?: ""
                map["isDir"] = file.isDirectory
                map["modified"] = file.lastModified()
                out.add(map)
            }
        }
        return out
    }
    
    private fun readFile(ctx: Context, uriString: String, relPath: String): String {
        val root = DocumentFile.fromTreeUri(ctx, Uri.parse(uriString))
            ?: throw IllegalStateException("bad tree uri")
        var target: DocumentFile? = root
        for (part in relPath.split("/").filter { it.isNotEmpty() }) {
            target = target?.findFile(part)
        }
        if (target == null || !target.isFile) throw IllegalStateException("cannot open: $relPath")
        return ctx.contentResolver.openInputStream(target.uri)
            ?.use { it.bufferedReader().use { r -> r.readText() } }
            ?: throw IllegalStateException("cannot open: $relPath")
    }

    private fun writeFile(
        ctx: Context,
        uriString: String,
        relPath: String,
        content: String
    ) {
        val parts = relPath.split("/").filter { it.isNotEmpty() }
        if (parts.isEmpty()) throw IllegalArgumentException("empty path")
        val dirRel = parts.dropLast(1).joinToString("/")
        ensureDir(ctx, uriString, dirRel)
        
        val dir = resolveDir(ctx, Uri.parse(uriString), dirRel)
            ?: throw IllegalStateException("parent directory not found")
        
        val fileName = parts.last()
        var file = dir.findFile(fileName)
        if (file == null || !file.isFile) {
            file = dir.createFile("text/markdown", fileName)
                ?: throw IllegalStateException("could not create file: $fileName")
        }
        
        ctx.contentResolver.openOutputStream(file.uri, "wt")
            ?.use { it.write(content.toByteArray()) }
            ?: throw IllegalStateException("cannot write: $relPath")
    }

    private fun deleteFile(ctx: Context, uriString: String, relPath: String) {
        val root = DocumentFile.fromTreeUri(ctx, Uri.parse(uriString))
            ?: throw IllegalStateException("bad tree uri")
        var target: DocumentFile? = root
        for (part in relPath.split("/").filter { it.isNotEmpty() }) {
            target = target?.findFile(part)
        }
        if (target != null) {
            target.delete()
        }
    }
}