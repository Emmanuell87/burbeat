// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

package app.burbeat

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel

/**
 * Tells Dart ("burbeat/network") whether the phone is on mobile data: true
 * when no Wi-Fi or Ethernet network is up. Each network is looked at on its
 * own, so a VPN (Tailscale) on top doesn't hide what's under it.
 */
class NetworkWatch(context: Context) : EventChannel.StreamHandler {
    private val cm = context.getSystemService(ConnectivityManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private var last: Boolean? = null

    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) { post() }
        override fun onLost(network: Network) { post() }
        override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) { post() }
    }

    fun attach(messenger: BinaryMessenger) {
        EventChannel(messenger, "burbeat/network").setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
        last = null
        cm.registerNetworkCallback(NetworkRequest.Builder().build(), callback)
        post()
    }

    override fun onCancel(arguments: Any?) {
        sink = null
        runCatching { cm.unregisterNetworkCallback(callback) }
    }

    private fun post() {
        main.post {
            val mobile = onMobileData()
            if (mobile != last) {
                last = mobile
                sink?.success(mobile)
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun onMobileData(): Boolean {
        val local = cm.allNetworks.any { n ->
            val caps = cm.getNetworkCapabilities(n) ?: return@any false
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
                !caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN) &&
                (caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                    caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET))
        }
        return !local
    }
}
