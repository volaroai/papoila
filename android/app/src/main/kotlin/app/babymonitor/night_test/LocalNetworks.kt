package app.babymonitor.night_test

import android.content.Context
import android.net.ConnectivityManager
import android.net.LinkProperties
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Handler
import android.os.Looper
import org.webrtc.NetworkChangeDetector
import org.webrtc.NetworkChangeDetector.ConnectionType
import org.webrtc.NetworkChangeDetector.IPAddress
import org.webrtc.NetworkChangeDetector.NetworkInformation
import org.webrtc.NetworkChangeDetector.NetworkSlice
import org.webrtc.NetworkMonitor
import java.net.Inet4Address
import java.net.NetworkInterface

/**
 * Tells WebRTC which networks this phone has.
 *
 * WebRTC's own list leaves out two that matter here: a network this phone makes
 * itself, by [OwnNetwork] or its hotspot, and one without internet, such as
 * [JoinedNetwork]. It would then only try mobile data, and no sound would
 * arrive. It would also keep mobile data awake all night beside the Wi-Fi.
 */
class LocalNetworks private constructor(
    private val observer: NetworkChangeDetector.Observer,
    context: Context,
) : NetworkChangeDetector {
    private val connectivity = context.getSystemService(ConnectivityManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private var own: NetworkInformation? = null

    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onLinkPropertiesChanged(network: Network, properties: LinkProperties) {
            describe(network)?.let(observer::onNetworkConnect)
        }

        override fun onLost(network: Network) = observer.onNetworkDisconnect(network.networkHandle)
    }

    /** Android announces no change to a network that this phone makes. */
    private val look = object : Runnable {
        override fun run() {
            refresh()
            main.postDelayed(this, LOOK_EVERY)
        }
    }

    init {
        connectivity.registerNetworkCallback(
            NetworkRequest.Builder()
                .removeCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
                .removeCapability(NetworkCapabilities.NET_CAPABILITY_TRUSTED)
                .build(),
            callback,
        )
        own = ownNetwork()
        current = this
        main.postDelayed(look, LOOK_EVERY)
    }

    private fun refresh() {
        JoinedNetwork.network?.let(::describe)?.let(observer::onNetworkConnect)
        val now = ownNetwork()
        val before = own
        if (sameAs(before, now)) return
        own = now
        if (now != null) {
            observer.onNetworkConnect(now)
        } else {
            observer.onNetworkDisconnect(OWN_HANDLE)
        }
    }

    private fun sameAs(a: NetworkInformation?, b: NetworkInformation?) =
        a?.name == b?.name && a?.addresses() == b?.addresses()

    private fun NetworkInformation.addresses() = ipAddresses.map { it.address.toList() }

    @Suppress("DEPRECATION") // The list is needed at once, not as it comes in.
    private fun known(): List<NetworkInformation> =
        (connectivity.allNetworks.toList() + listOfNotNull(JoinedNetwork.network))
            .distinct().mapNotNull(::describe)

    private fun describe(network: Network): NetworkInformation? {
        val properties = connectivity.getLinkProperties(network) ?: return null
        val name = properties.interfaceName ?: return null
        return NetworkInformation(
            name,
            typeOf(connectivity.getNetworkCapabilities(network)),
            ConnectionType.CONNECTION_NONE,
            network.networkHandle,
            properties.linkAddresses.map { IPAddress(it.address.address) }.toTypedArray(),
            NetworkSlice.NO_SLICE,
        )
    }

    private fun typeOf(capabilities: NetworkCapabilities?) = when {
        capabilities == null -> ConnectionType.CONNECTION_UNKNOWN
        capabilities.hasTransport(NetworkCapabilities.TRANSPORT_VPN) ->
            ConnectionType.CONNECTION_VPN
        capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ->
            ConnectionType.CONNECTION_WIFI
        capabilities.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) ->
            ConnectionType.CONNECTION_ETHERNET
        capabilities.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) ->
            ConnectionType.CONNECTION_UNKNOWN_CELLULAR
        else -> ConnectionType.CONNECTION_UNKNOWN
    }

    private fun ownNetwork(): NetworkInformation? {
        val taken = known().map { it.name }
        val found = ownInterface(taken) ?: return null
        return NetworkInformation(
            found.name,
            ConnectionType.CONNECTION_WIFI,
            ConnectionType.CONNECTION_NONE,
            OWN_HANDLE,
            arrayOf(IPAddress(found.address!!.address)),
            NetworkSlice.NO_SLICE,
        )
    }

    override fun getCurrentConnectionType() =
        connectivity.activeNetwork?.let(::describe)?.type
            ?: if (own != null) ConnectionType.CONNECTION_WIFI else ConnectionType.CONNECTION_NONE

    override fun supportNetworkCallback() = true

    override fun getActiveNetworkList() = known() + listOfNotNull(own)

    override fun destroy() {
        main.removeCallbacks(look)
        if (current === this) current = null
        connectivity.unregisterNetworkCallback(callback)
    }

    companion object {
        /** Stands for "no network in particular", as for WebRTC itself. */
        private const val OWN_HANDLE = 0L
        private const val LOOK_EVERY = 5_000L

        /** What phones call the network they make: Wi-Fi Direct or a hotspot. */
        private val OWN = Regex("^(p2p|ap|swlan|softap|wlan).*")

        @Volatile
        private var current: LocalNetworks? = null

        /** Before the first call, because WebRTC asks once and keeps it. */
        fun install() = NetworkMonitor.getInstance()
            .setNetworkChangeDetectorFactory { observer, context -> LocalNetworks(observer, context) }

        fun changed() {
            current?.run { main.post { if (current === this) refresh() } }
        }

        /** The network this phone makes, unless its name is one of [others]. */
        fun ownInterface(others: List<String> = emptyList()): NetworkInterface? =
            NetworkInterface.getNetworkInterfaces()?.toList().orEmpty()
                .filter { it.name !in others && OWN.matches(it.name) && it.address != null }
                .minByOrNull { if (it.name.startsWith("p2p")) 0 else 1 }

        private val NetworkInterface.address
            get() = inetAddresses.toList().firstOrNull { it is Inet4Address && it.isSiteLocalAddress }
    }
}
