package app.rememberyou.remember_you

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.print.PrintAttributes
import android.print.PrintManager
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** What a list's menu asks of Android: sharing, printing and home screen icons. */
class ListActions(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "remember_you/lists")

    /** Kept until the page is handed over, or it could be cleared away half way. */
    private var printing: WebView? = null

    init {
        channel.setMethodCallHandler(::handle)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "share" -> {
                    share(call.text("title"), call.text("text"))
                    result.success(null)
                }
                "print" -> printPage(call.text("name"), call.text("html"), result)
                "pin" -> result.success(
                    pin(call.text("list"), call.text("label"), requireNotNull(call.argument<ByteArray>("icon"))),
                )
                "launchedWith" -> result.success(takeList(activity.intent))
                else -> result.notImplemented()
            }
        } catch (_: Exception) {
            result.error("list_failed", "Android could not do that with the list.", null)
        }
    }

    private fun MethodCall.text(key: String) = requireNotNull(argument<String>(key))

    /** Tells the app which list to show when its icon is tapped while the app is open. */
    fun opened(intent: Intent) {
        takeList(intent)?.let { channel.invokeMethod("open", it) }
    }

    /** The list an icon asks for, once. Coming back from recent apps doesn't count. */
    private fun takeList(intent: Intent?): String? {
        val list = intent?.getStringExtra(LIST) ?: return null
        intent.removeExtra(LIST)
        val fromRecents = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        return if (fromRecents) null else list
    }

    private fun share(title: String, text: String) {
        val send = Intent(Intent.ACTION_SEND)
            .setType("text/plain")
            .putExtra(Intent.EXTRA_SUBJECT, title)
            .putExtra(Intent.EXTRA_TEXT, text)
        activity.startActivity(Intent.createChooser(send, title))
    }

    private fun printPage(name: String, html: String, result: MethodChannel.Result) {
        val page = WebView(activity)
        // It only ever shows the list, so it can't run anything or go anywhere.
        page.settings.javaScriptEnabled = false
        page.settings.blockNetworkLoads = true
        printing = page
        page.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) = true

            override fun onPageFinished(view: WebView, url: String?) {
                if (printing !== view) return
                printing = null
                try {
                    val printer = activity.getSystemService(Context.PRINT_SERVICE) as PrintManager
                    printer.print(
                        name,
                        view.createPrintDocumentAdapter(name),
                        PrintAttributes.Builder().setMediaSize(PrintAttributes.MediaSize.ISO_A4).build(),
                    )
                    result.success(null)
                } catch (_: Exception) {
                    result.error("print_failed", "Could not open printing.", null)
                }
            }
        }
        page.loadDataWithBaseURL("file:///android_asset/", html, "text/html", "utf-8", null)
    }

    /** False when the home screen doesn't take icons from apps. */
    private fun pin(list: String, label: String, icon: ByteArray): Boolean {
        if (!ShortcutManagerCompat.isRequestPinShortcutSupported(activity)) return false
        val picture = requireNotNull(BitmapFactory.decodeByteArray(icon, 0, icon.size))
        val open = Intent(activity, MainActivity::class.java)
            .setAction(Intent.ACTION_VIEW)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra(LIST, list)
        val shortcut = ShortcutInfoCompat.Builder(activity, "list-$list")
            .setShortLabel(label)
            .setIcon(IconCompat.createWithAdaptiveBitmap(picture))
            .setIntent(open)
            .build()
        return ShortcutManagerCompat.requestPinShortcut(activity, shortcut, null)
    }

    private companion object {
        const val LIST = "app.rememberyou.LIST"
    }
}
