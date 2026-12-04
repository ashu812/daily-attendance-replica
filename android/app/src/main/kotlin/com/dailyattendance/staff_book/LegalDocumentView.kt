package com.dailyattendance.staff_book

import android.content.Context
import android.net.Uri
import android.view.ViewGroup
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

internal class LegalDocumentViewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val document = (args as? Map<*, *>)?.get("document")
        val path = when (document) {
            "privacy" -> "/laborbook/privacy-policy/"
            "terms" -> "/laborbook/terms/"
            else -> throw IllegalArgumentException("Unknown legal document.")
        }
        return LegalDocumentView(context, path)
    }
}

private class LegalDocumentView(context: Context, path: String) : PlatformView {
    private val webView = WebView(context).apply {
        settings.apply {
            // The owner site decodes its contact links with JavaScript.
            javaScriptEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            useWideViewPort = true
            loadWithOverviewMode = true
        }
        webViewClient = LegalDocumentClient()
        loadUrl("https://hsrapps.com$path")
    }

    override fun getView(): WebView = webView

    override fun dispose() {
        webView.stopLoading()
        (webView.parent as? ViewGroup)?.removeView(webView)
        webView.destroy()
    }
}

private class LegalDocumentClient : WebViewClient() {
    override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean =
        if (request.isForMainFrame) !isLegalDestination(request.url) else request.url.scheme != "https"

    @Deprecated("Required for devices below Android 7.")
    override fun shouldOverrideUrlLoading(view: WebView, url: String): Boolean =
        !isLegalDestination(Uri.parse(url))

    private fun isLegalDestination(uri: Uri): Boolean =
        uri.scheme == "https" && uri.encodedAuthority.orEmpty() in ownerAuthorities &&
            uri.encodedPath.orEmpty().trimEnd('/') in ownerPaths

    private companion object {
        val ownerAuthorities = setOf("hsrapps.com", "hsrapps.com:443")
        val ownerPaths = setOf(
            "/laborbook",
            "/laborbook/privacy-policy",
            "/laborbook/terms",
            "/laborbook/refund-policy",
            "/laborbook/delete-account"
        )
    }
}
