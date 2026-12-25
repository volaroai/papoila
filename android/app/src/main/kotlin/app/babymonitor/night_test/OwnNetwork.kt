package app.babymonitor.night_test

import android.annotation.SuppressLint
import android.content.Context
import android.net.wifi.WifiManager
import android.net.wifi.p2p.WifiP2pConfig
import android.net.wifi.p2p.WifiP2pManager
import android.os.Handler
import android.os.Looper

/**
 * A small Wi-Fi that the nursery phone makes itself, for a place without one.
 * It leads nowhere but to this phone.
 *
 * Made with Wi-Fi Direct, where other phones can join as if it were a router.
 * Unlike Android's local hotspot, it lets the app choose the name and the
 * password. They stay the same, so a parent phone finds its way back on the
 * next night. See docs/without-wifi.md.
 */
@SuppressLint("MissingPermission") // Asked for in MainActivity, before this.
object OwnNetwork {
    /** How long it may be gone before this notices. The alarm waits for 45 s. */
    private const val LOOK_EVERY = 5_000L
    private const val TRIES = 4
    private const val RETRY_AFTER = 1_500L

    private class Wanted(val name: String, val password: String)

    private val main = Handler(Looper.getMainLooper())
    private var wanted: Wanted? = null
    private var channel: WifiP2pManager.Channel? = null
    private var isUp = false

    /** Answers "ready", "wifiOff" or "failed". Then it stays until [close]. */
    fun open(app: Context, name: String, password: String, answer: (String) -> Unit) {
        close(app)
        val manager = app.getSystemService(WifiP2pManager::class.java)
        if (manager == null) return answer("failed")
        if (!app.getSystemService(WifiManager::class.java).isWifiEnabled) return answer("wifiOff")
        val mine = Wanted(name, password)
        wanted = mine
        make(app, manager, mine, TRIES) { made ->
            if (made) {
                main.postDelayed({ watch(app, manager, mine) }, LOOK_EVERY)
            } else if (wanted === mine) {
                close(app)
            }
            answer(if (made) "ready" else "failed")
        }
    }

    fun close(app: Context) {
        val manager = app.getSystemService(WifiP2pManager::class.java)
        val old = channel
        channel = null
        isUp = false
        if (wanted == null) return
        wanted = null
        if (manager == null || old == null) return
        manager.removeGroup(old, whenDone { old.close() })
        NightLog.write(app, "own_network", mapOf("up" to false, "cause" to "closed"))
    }

    private fun make(
        app: Context,
        manager: WifiP2pManager,
        mine: Wanted,
        tries: Int,
        done: (Boolean) -> Unit,
    ) {
        if (wanted !== mine) return done(false)
        fun again() {
            if (tries <= 1) return done(false)
            main.postDelayed({ make(app, manager, mine, tries - 1, done) }, RETRY_AFTER)
        }
        val line = channel ?: manager.initialize(app, Looper.getMainLooper()) {
            // The system's Wi-Fi restarted, and [watch] makes it again.
            channel = null
        }
        // Null on a phone without Wi-Fi Direct.
        if (line == null) return again()
        channel = line
        manager.requestGroupInfo(line) { group ->
            when {
                wanted !== mine -> done(false)
                // Left behind when the app was closed by force.
                group != null && group.isGroupOwner && group.networkName == mine.name ->
                    whenItHasAnAddress(app, manager, line, mine, tries = 20) { ok ->
                        if (ok) done(true) else again()
                    }
                group != null -> manager.removeGroup(line, whenDone { again() })
                else -> manager.createGroup(
                    line,
                    config(mine, longRange = tries > TRIES / 2),
                    object : WifiP2pManager.ActionListener {
                        override fun onSuccess() =
                            whenItHasAnAddress(app, manager, line, mine, tries = 20) { ok ->
                                if (ok) done(true) else again()
                            }

                        override fun onFailure(reason: Int) {
                            NightLog.write(app, "own_network_error", mapOf("reason" to reason))
                            again()
                        }
                    },
                )
            }
        }
    }

    /**
     * 2.4 GHz gets through more walls. A phone that is on a 5 GHz Wi-Fi at the
     * same time may only be able to use that band.
     */
    private fun config(mine: Wanted, longRange: Boolean) = WifiP2pConfig.Builder()
        .setNetworkName(mine.name)
        .setPassphrase(mine.password)
        .setGroupOperatingBand(
            if (longRange) {
                WifiP2pConfig.GROUP_OWNER_BAND_2GHZ
            } else {
                WifiP2pConfig.GROUP_OWNER_BAND_AUTO
            },
        )
        .build()

    private fun whenItHasAnAddress(
        app: Context,
        manager: WifiP2pManager,
        line: WifiP2pManager.Channel,
        mine: Wanted,
        tries: Int,
        done: (Boolean) -> Unit,
    ) {
        manager.requestConnectionInfo(line) { info ->
            when {
                wanted !== mine -> done(false)
                info != null && info.groupFormed && info.isGroupOwner &&
                    LocalNetworks.ownInterface() != null -> {
                    if (!isUp) NightLog.write(app, "own_network", mapOf("up" to true))
                    isUp = true
                    done(true)
                }
                tries <= 1 -> done(false)
                else -> main.postDelayed(
                    { whenItHasAnAddress(app, manager, line, mine, tries - 1, done) },
                    500,
                )
            }
        }
    }

    /** Makes it again if the system takes it away during the night. */
    private fun watch(app: Context, manager: WifiP2pManager, mine: Wanted) {
        if (wanted !== mine) return
        fun later() {
            main.postDelayed({ watch(app, manager, mine) }, LOOK_EVERY)
        }

        fun restore() {
            if (isUp) NightLog.write(app, "own_network", mapOf("up" to false, "cause" to "lost"))
            isUp = false
            make(app, manager, mine, TRIES) { later() }
        }
        val line = channel ?: return restore()
        manager.requestConnectionInfo(line) { info ->
            if (info != null && info.groupFormed && info.isGroupOwner) later() else restore()
        }
    }

    private fun whenDone(next: () -> Unit) = object : WifiP2pManager.ActionListener {
        override fun onSuccess() = next()
        override fun onFailure(reason: Int) = next()
    }
}
