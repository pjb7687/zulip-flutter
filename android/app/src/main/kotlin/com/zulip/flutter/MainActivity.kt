package com.zulip.flutter

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.view.WindowInsets
import android.view.WindowInsetsAnimation
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
  /** The notification sound playing for the picker, stopped by the next. */
  private var preview: Ringtone? = null

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    installImeInsetsRepair()
  }

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "zulip/clipboard")
    val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
    // The composer offers to paste a file only while the clipboard holds one.
    clipboard.addPrimaryClipChangedListener { channel.invokeMethod("clipChanged", null) }
    channel.setMethodCallHandler { call, result ->
      when (call.method) {
        "copyImage" -> try {
          copyImage(call.argument<ByteArray>("bytes")!!, call.argument<String>("name") ?: "image.png")
          result.success(null)
        } catch (e: Exception) {
          result.error("copy_failed", e.message, null)
        }
        // A message copied: its Markdown as text, its formatting as HTML (lib/ui/rich_clipboard.dart).
        "writeRich" -> {
          val text = call.argument<String>("text") ?: ""
          val html = call.argument<String>("html") ?: ""
          clipboard.setPrimaryClip(ClipData.newHtmlText("message", text, html))
          result.success(null)
        }
        // Rich text to paste, as HTML; null when the clipboard holds none.
        "readHtml" -> result.success(
          clipboard.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.htmlText)
        "hasFile" -> result.success(clipHasFile(clipboard))
        // Reading a big file takes a while: off the main thread.
        "readFile" -> Thread {
          val file = try { readClipFile(clipboard) } catch (e: Exception) { null }
          runOnUiThread { result.success(file) }
        }.start()
        else -> result.notImplemented()
      }
    }
    // The notification sound picker: plays one of res/raw's sounds, as a
    // notification would (at the notification volume).
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "zulip/sound").setMethodCallHandler { call, result ->
      when (call.method) {
        "play" -> {
          playSound(call.arguments as? String)
          result.success(null)
        }
        else -> result.notImplemented()
      }
    }
  }

  private fun playSound(name: String?) {
    preview?.stop()
    preview = null
    if (name == null || !Regex("zulip_[a-z0-9_]{1,56}").matches(name)) return
    @Suppress("DiscouragedApi")
    val id = resources.getIdentifier(name, "raw", packageName)
    if (id == 0) return
    val ringtone = RingtoneManager.getRingtone(this, Uri.parse("android.resource://$packageName/$id")) ?: return
    ringtone.audioAttributes = AudioAttributes.Builder()
      .setUsage(AudioAttributes.USAGE_NOTIFICATION)
      .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
      .build()
    ringtone.play()
    preview = ringtone
  }

  override fun onDestroy() {
    preview?.stop()
    super.onDestroy()
  }

  /**
   * Whether the clipboard holds something other than text: an image or a
   * file, by its description alone, which Android doesn't count as reading
   * the clipboard.
   */
  private fun clipHasFile(clipboard: ClipboardManager): Boolean {
    val description = clipboard.primaryClipDescription ?: return false
    return (0 until description.mimeTypeCount).any { !description.getMimeType(it).startsWith("text/") }
  }

  /** The first file on the clipboard: its bytes, type and name. */
  private fun readClipFile(clipboard: ClipboardManager): Map<String, Any>? {
    val clip = clipboard.primaryClip ?: return null
    for (i in 0 until clip.itemCount) {
      val uri = clip.getItemAt(i).uri ?: continue
      val mime = contentResolver.getType(uri) ?: clip.description.getMimeType(0)
      var name: String? = null
      var size = -1L
      contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use {
        if (it.moveToFirst()) {
          name = it.getString(0)
          if (!it.isNull(1)) size = it.getLong(1)
        }
      }
      // Larger than any server takes: don't hold it in memory.
      if (size > 512L * 1024 * 1024) return null
      val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: continue
      return mapOf("bytes" to bytes, "mime" to mime, "name" to (name ?: ""))
    }
    return null
  }

  /**
   * Puts an image on the clipboard as an image, not a link: Android's
   * clipboard holds a content URI, so the file is served by our
   * FileProvider, and apps that paste it get read access to it.
   */
  private fun copyImage(bytes: ByteArray, name: String) {
    val dir = File(cacheDir, "copied")
    dir.deleteRecursively()
    dir.mkdirs()
    val safe = name.replace(Regex("[^A-Za-z0-9._-]"), "_").ifEmpty { "image.png" }
    val file = File(dir, safe)
    file.writeBytes(bytes)
    val uri = FileProvider.getUriForFile(this, "$packageName.images", file)
    val clip = ClipData.newUri(contentResolver, safe, uri)
    (getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(clip)
  }

  /**
   * Work around stale keyboard insets after returning to the app.
   *
   * If the app goes to the background with the keyboard up, then on return
   * Android may hide the keyboard with an IME animation that delivers no
   * insets of its own.  The engine's ImeSyncDeferringInsetsCallback then
   * re-dispatches, at the end of that animation, the insets it cached from
   * an earlier animation: the keyboard shown.  The app keeps a
   * keyboard-sized gap with no keyboard on screen, and loses the bottom
   * padding for the system navigation bar, on every route, until the
   * keyboard is next shown.
   *
   * Upstream: https://github.com/flutter/flutter/issues/191156, fixed in the
   * engine by https://github.com/flutter/flutter/pull/191453 (in Flutter
   * 3.52 and later, but not 3.50).
   *
   * After each IME animation ends, ask for the current insets again.  The
   * request is posted, so it runs after the engine's own re-dispatch in
   * onEnd and replaces stale insets with the real ones.  When the insets
   * were already right, this only repeats them.
   *
   * TODO(upstream): remove once we build only with a fixed Flutter and the
   *   bug is confirmed gone on a device.
   */
  private fun installImeInsetsRepair() {
    // The engine uses WindowInsetsAnimation, and so has the bug, only on API 30+.
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
    val decorView = window.decorView
    decorView.setWindowInsetsAnimationCallback(
      object : WindowInsetsAnimation.Callback(
        WindowInsetsAnimation.Callback.DISPATCH_MODE_CONTINUE_ON_SUBTREE
      ) {
        override fun onProgress(
          insets: WindowInsets,
          runningAnimations: MutableList<WindowInsetsAnimation>,
        ): WindowInsets = insets

        override fun onEnd(animation: WindowInsetsAnimation) {
          if (animation.typeMask and WindowInsets.Type.ime() == 0) return
          decorView.post { decorView.requestApplyInsets() }
        }
      })
  }
}
