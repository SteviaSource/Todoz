package com.listodo.todoz

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.Context
import android.net.Uri
import android.util.Log
import androidx.documentfile.provider.DocumentFile
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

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
 *
 * Performance notes:
 * - Every DocumentFile operation is a *blocking binder IPC* into
 *   DocumentsProvider (a separate process). They therefore run on a
 *   background [ioExecutor], never on the UI thread — otherwise loading
 *   the vault would freeze input handling and animations.
 * - `readAll` batches the whole vault load into a single channel
 *   round-trip: one directory listing + one open per file, instead of N
 *   round-trips × three `findFile` lookups each.
 */
class VaultFilesPlugin : FlutterPlugin {

    companion object {
        const val TAG = "VaultFilesPlugin"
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

    /**
     * File ops do blocking binder IPC to DocumentsProvider; run them off
     * the UI thread so the platform thread is never held up during vault
     * loads, saves or polling.
     */
    private val ioExecutor = Executors.newFixedThreadPool(2) { r ->
        Thread(r, "listodo-vault-io")
    }

    // ------------------------------------------------------------ lifecycle

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL)
        resultChannel = MethodChannel(binding.binaryMessenger, RESULT_CHANNEL)
        channel.setMethodCallHandler { call, result -> handle(call, result) }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        ioExecutor.shutdownNow()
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

        // openVault and openFile need the activity and must stay on the UI thread;
        // everything else is file IO and goes to the background executor so
        // binder IPC never blocks the platform thread (input, rendering).
        if (call.method == "openVault") {
            handleOpenVault(ctx, result)
            return
        }
        if (call.method == "openFile") {
            handleOpenFile(ctx, call, result)
            return
        }

        ioExecutor.execute {
            try {
                when (call.method) {
                    "hasAccess" ->
                        result.success(hasAccess(ctx, arg(call, "uri")))
                    "looksLikeObsidian" ->
                        result.success(looksLikeObsidian(ctx, arg(call, "uri")))
                    "ensureDir" -> {
                        ensureDir(ctx, arg(call, "uri"), arg(call, "path"))
                        result.success(true)
                    }
                    "listDir" ->
                        result.success(listDir(ctx, arg(call, "uri"), arg(call, "path", "")))
                    "read" ->
                        result.success(readFile(ctx, arg(call, "uri"), arg(call, "path")))
                    "readAll" ->
                        result.success(
                            readAll(
                                ctx,
                                arg(call, "uri"),
                                arg(call, "path", ""),
                                call.argument<List<String>>("names") ?: emptyList()
                            )
                        )
                    "write" -> {
                        writeFile(ctx, arg(call, "uri"), arg(call, "path"), arg(call, "content"))
                        result.success(true)
                    }
                    "delete" -> {
                        deleteFile(ctx, arg(call, "uri"), arg(call, "path"))
                        result.success(true)
                    }
                    "copyFile" -> {
                        copyFile(
                            ctx,
                            arg(call, "uri"),
                            arg(call, "path"),
                            call.argument<ByteArray>("bytes")
                                ?: throw IllegalArgumentException("missing bytes")
                        )
                        result.success(true)
                    }
                    "listAttachments" -> {
                        result.success(listAttachments(
                            ctx,
                            arg(call, "uri"),
                            arg(call, "id"),
                        ))
                    }
                    "readAttachment" -> {
                        result.success(readAttachment(
                            ctx,
                            arg(call, "uri"),
                            arg(call, "id"),
                            arg(call, "fileName"),
                        ))
                    }
                    "deleteAttachment" -> {
                        deleteAttachment(
                            ctx,
                            arg(call, "uri"),
                            arg(call, "id"),
                            arg(call, "fileName"),
                        )
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("io_error", e.message ?: "io error", null)
            }
        }
    }

    /** Open an attachment on the UI thread so startActivity works reliably. */
    private fun handleOpenFile(ctx: Context, call: MethodCall, result: MethodChannel.Result) {
        val act = activity
            ?: run { result.error("no_activity", "no activity bound", null); return }
        try {
            openFile(act, call.argument("uri")!!, call.argument("id")!!, call.argument("fileName")!!)
            result.success(true)
        } catch (e: Exception) {
            result.error("open_failed", e.message ?: "open failed", null)
        }
    }

    private fun handleOpenVault(ctx: Context, result: MethodChannel.Result) {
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

    /**
     * Resolve a relative directory path, looking each segment up in the
     * parent's single [listFiles] result instead of one `findFile` IPC per
     * segment.
     */
    private fun resolveDir(ctx: Context, treeUri: Uri, relPath: String): DocumentFile? {
        val root = DocumentFile.fromTreeUri(ctx, treeUri) ?: return null
        if (relPath.isEmpty()) return root
        var current: DocumentFile? = root
        for (part in relPath.split("/").filter { it.isNotEmpty() }) {
            val parent = current ?: return null
            current = (parent.listFiles() ?: emptyArray())
                .firstOrNull { it.name == part && it.isDirectory }
            if (current == null) return null
        }
        return current
    }

    /**
     * Ensure the relative folder tree exists; returns the final directory.
     * Uses one listing per level instead of repeated `findFile` IPCs.
     */
    private fun ensureDir(ctx: Context, uriString: String, relPath: String): DocumentFile? {
        var current: DocumentFile? = DocumentFile.fromTreeUri(ctx, Uri.parse(uriString))
        for (part in relPath.split("/").filter { it.isNotEmpty() }) {
            val parent = current ?: return null
            var next = (parent.listFiles() ?: emptyArray())
                .firstOrNull { it.name == part && it.isDirectory }
            if (next == null) next = parent.createDirectory(part)
            current = next
        }
        return current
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

    /**
     * Batched read used for the full vault load: one [listFiles] to resolve
     * every requested name, then one open per file. Replaces N channel
     * round-trips (each with 3 `findFile` IPCs) with a single round-trip.
     *
     * Returns a `name -> content` map; unreadable/missing files are absent.
     */
    private fun readAll(
        ctx: Context,
        uriString: String,
        relPath: String,
        names: List<String>
    ): HashMap<String, Any> {
        val out = HashMap<String, Any>()
        if (names.isEmpty()) return out
        val dir = resolveDir(ctx, Uri.parse(uriString), relPath)
            ?: throw IllegalStateException("folder not found: $relPath")
        val byName = HashMap<String, DocumentFile>()
        for (f in dir.listFiles() ?: emptyArray()) {
            val n = f.name
            if (n != null) byName[n] = f
        }
        for (name in names) {
            val file = byName[name] ?: continue
            if (!file.isFile) continue
            val content = ctx.contentResolver.openInputStream(file.uri)
                ?.use { it.bufferedReader().use { r -> r.readText() } }
                ?: throw IllegalStateException("cannot open: $relPath/$name")
            out[name] = content
        }
        return out
    }

    private fun readFile(ctx: Context, uriString: String, relPath: String): String {
        val parts = relPath.split("/").filter { it.isNotEmpty() }
        if (parts.isEmpty()) throw IllegalArgumentException("empty path")
        val dir = resolveDir(
            ctx, Uri.parse(uriString), parts.dropLast(1).joinToString("/")
        ) ?: throw IllegalStateException("cannot open: $relPath")
        val file = (dir.listFiles() ?: emptyArray())
            .firstOrNull { it.name == parts.last() && it.isFile }
            ?: throw IllegalStateException("cannot open: $relPath")
        return ctx.contentResolver.openInputStream(file.uri)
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
        val dir = ensureDir(ctx, uriString, parts.dropLast(1).joinToString("/"))
            ?: throw IllegalStateException("parent directory not found")

        val fileName = parts.last()
        val file = (dir.listFiles() ?: emptyArray())
            .firstOrNull { it.name == fileName && it.isFile }
            ?: dir.createFile("text/markdown", fileName)
                ?: throw IllegalStateException("could not create file: $fileName")

        ctx.contentResolver.openOutputStream(file.uri, "wt")
            ?.use { it.write(content.toByteArray()) }
            ?: throw IllegalStateException("cannot write: $relPath")
    }

    private fun deleteFile(ctx: Context, uriString: String, relPath: String) {
        val parts = relPath.split("/").filter { it.isNotEmpty() }
        if (parts.isEmpty()) return
        val dir = resolveDir(
            ctx, Uri.parse(uriString), parts.dropLast(1).joinToString("/")
        ) ?: return
        val file = (dir.listFiles() ?: emptyArray())
            .firstOrNull { it.name == parts.last() && it.isFile }
        if (file != null) {
            file.delete()
        }
    }

    /**
     * Write binary data (received from Dart) into the vault at the specified
     * relative path.
     */
    private fun copyFile(ctx: Context, uriString: String, relPath: String, bytes: ByteArray) {
        Log.d(TAG, "copyFile: uri=$uriString, path=$relPath, bytes=${bytes.size}")
        val parts = relPath.split("/").filter { it.isNotEmpty() }
        if (parts.isEmpty()) throw IllegalArgumentException("empty path")

        // Ensure parent directory exists
        val parentPath = parts.dropLast(1).joinToString("/")
        val dir = if (parentPath.isEmpty()) {
            DocumentFile.fromTreeUri(ctx, Uri.parse(uriString))
        } else {
            ensureDir(ctx, uriString, parentPath)
        } ?: throw IllegalStateException("parent directory not found: $parentPath")

        Log.d(TAG, "copyFile: parent dir resolved, name=${dir.name}")

        val fileName = parts.last()

        // Create or find the destination file
        val existing = (dir.listFiles() ?: emptyArray())
            .firstOrNull { it.name == fileName && it.isFile }

        val destFile = existing ?: dir.createFile("*/*", fileName)
            ?: throw IllegalStateException("could not create file: $fileName")

        Log.d(TAG, "copyFile: dest file URI=${destFile.uri}")

        // Write binary data to destination
        ctx.contentResolver.openOutputStream(destFile.uri, "wt")?.use { output ->
            output.write(bytes)
            Log.d(TAG, "copyFile: wrote ${bytes.size} bytes successfully")
        } ?: throw IllegalStateException("cannot write to: $relPath")
    }

    /**
     * List all files in the attachments folder for a given todo ID.
     */
    private fun listAttachments(ctx: Context, uriString: String, todoId: String): ArrayList<String> {
        val out = ArrayList<String>()
        val dir = resolveDir(
            ctx, Uri.parse(uriString), "Todoz/attachments/$todoId"
        ) ?: return out
        val files = dir.listFiles() ?: return out
        for (f in files) {
            if (f.isFile) {
                val name = f.name
                if (name != null) out.add(name)
            }
        }
        return out
    }

    /**
     * Read the binary content of an attachment file.
     */
    private fun readAttachment(ctx: Context, uriString: String, todoId: String, fileName: String): ByteArray {
        val dir = resolveDir(
            ctx, Uri.parse(uriString), "Todoz/attachments/$todoId"
        ) ?: throw IllegalStateException("attachments folder not found: $todoId")
        val file = (dir.listFiles() ?: emptyArray())
            .firstOrNull { it.name == fileName && it.isFile }
            ?: throw IllegalStateException("attachment not found: $fileName")
        return ctx.contentResolver.openInputStream(file.uri)
            ?.use { it.readBytes() }
            ?: throw IllegalStateException("cannot read: $fileName")
    }

    /**
     * Open an attachment file with the default system app.
     * Called from the UI thread via handleOpenFile, so ctx is always the Activity.
     */
    private fun openFile(ctx: Context, uriString: String, todoId: String, fileName: String) {
        val dir = resolveDir(
            ctx, Uri.parse(uriString), "Todoz/attachments/$todoId"
        ) ?: throw IllegalStateException("attachments folder not found: $todoId")
        val file = (dir.listFiles() ?: emptyArray())
            .firstOrNull { it.name == fileName && it.isFile }
            ?: throw IllegalStateException("attachment not found: $fileName")

        val mimeType = ctx.contentResolver.getType(file.uri) ?: "*/*"
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(file.uri, mimeType)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        ctx.startActivity(intent)
    }

    /**
     * Delete an attachment file from the vault.
     */
    private fun deleteAttachment(ctx: Context, uriString: String, todoId: String, fileName: String) {
        val dir = resolveDir(
            ctx, Uri.parse(uriString), "Todoz/attachments/$todoId"
        ) ?: return
        val file = (dir.listFiles() ?: emptyArray())
            .firstOrNull { it.name == fileName && it.isFile }
        if (file != null) {
            file.delete()
        }
    }
}
