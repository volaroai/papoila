package app.babymonitor.night_test

import android.content.Context
import android.net.ConnectivityManager
import android.net.LinkProperties
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSpecifier
import android.os.Build
import android.os.Handler
import android.os.Looper
import java.net.Inet4Address

/**
 * The parent phone's place on the nursery phone's [OwnNetwork].
 *
 * The first time, Android asks the person whether to connect. After that it
 * remembers the network's name for this app. Only this app uses the network:
 * the rest of the phone keeps its mobile data or its other Wi-Fi.
 */
object JoinedNetwork {
    /** Long enough for a person to read Android's question and find the button. */
    private const val PATIENCE = 120_000
    private const val AGAIN_AFTER = 5_000L

    private class Wanted(val name: String, val password: String)

    private val main = Handler(Looper.getMainLooper())
    private var wanted: Wanted? = null
    private var asking: ConnectivityManager.NetworkCallback? = null

    @Volatile
    var network: Network? = null
        private set

    /**
     * Answers "ready" with the nursery phone's address, "wifiOff" or "failed".
     * Once ready, it comes back by itself after every loss, until [leave].
     */
    fun join(
        app: Context,
        name: String,
        password: String,
        answer: (String, address: String?) -> Unit,
    ) {
        leave(app)
        if (!app.getSystemService(WifiManager::class.java).isWifiEnabled) {
            return answer("wifiOff", null)
        }
        val mine = Wanted(name, password)
        wanted = mine
        ask(app, mine, answer)
    }

    fun leave(app: Context) {
        wanted = null
        stopAsking(app)
    }

    private fun stopAsking(app: Context) {
        val connectivity = app.getSystemService(ConnectivityManager::class.java)
        asking?.let { connectivity.unregisterNetworkCallback(it) }
        asking = null
        letGo(connectivity)
    }

    private fun letGo(connectivity: ConnectivityManager) {
        if (network == null) return
        network = null
        connectivity.bindProcessToNetwork(null)
        LocalNetworks.changed()
    }

    /** [first] is told once. Later attempts have nobody waiting for them. */
    private fun ask(app: Context, mine: Wanted, first: ((String, String?) -> Unit)?) {
        val connectivity = app.getSystemService(ConnectivityManager::class.java)
        var waiting = first
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onLinkPropertiesChanged(joined: Network, properties: LinkProperties) {
                if (asking !== this || properties.linkAddresses.none { it.address is Inet4Address }) {
                    return
                }
                if (network != joined) {
                    // Android would send the app's calls over mobile data,
                    // because this network has no internet.
                    connectivity.bindProcessToNetwork(joined)
                    network = joined
                    NightLog.write(app, "joined_network", mapOf("up" to true))
                }
                LocalNetworks.changed()
                waiting?.invoke("ready", nurseryIn(properties))
                waiting = null
            }

            override fun onLost(lost: Network) {
                if (asking !== this) return
                NightLog.write(app, "joined_network", mapOf("up" to false))
                askLater()
            }

            override fun onUnavailable() {
                if (asking !== this) return
                val answer = waiting
                if (answer == null) return askLater()
                // Refused, not found, or a wrong password. Android won't say.
                NightLog.write(app, "joined_network_error")
                leave(app)
                answer("failed", null)
            }

            private fun askLater() {
                stopAsking(app)
                main.postDelayed({ if (wanted === mine) ask(app, mine, waiting) }, AGAIN_AFTER)
            }
        }
        asking = callback
        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .setNetworkSpecifier(
                WifiNetworkSpecifier.Builder()
                    .setSsid(mine.name)
                    .setWpa2Passphrase(mine.password)
                    .build(),
            )
            .build()
        connectivity.requestNetwork(request, callback, main, PATIENCE)
    }

    /** The phone that makes the network also hands out its addresses. */
    private fun nurseryIn(properties: LinkProperties): String? {
        val server = if (Build.VERSION.SDK_INT >= 30) properties.dhcpServerAddress else null
        val gateway = properties.routes.map { it.gateway }
            .firstOrNull { it is Inet4Address && !it.isAnyLocalAddress }
        return (server ?: gateway)?.hostAddress
    }
}
