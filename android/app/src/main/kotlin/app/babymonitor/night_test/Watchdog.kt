package app.babymonitor.night_test

/**
 * Decides when the app itself must ring, and when to postpone the backup
 * alarm. Times are in milliseconds on a clock that keeps running in sleep.
 */
class Watchdog(
    private val appAlarmAfter: Long,
    private val rearmEvery: Long,
    now: Long,
) {
    private var lastBeat = now
    private var lastArm: Long? = null
    private var alarmed = false

    /** True if the backup alarm should be postponed now. */
    @Synchronized
    fun beat(now: Long): Boolean {
        lastBeat = now
        alarmed = false
        val due = lastArm?.let { now - it >= rearmEvery } ?: true
        if (due) lastArm = now
        return due
    }

    /** Milliseconds of silence if the app must start ringing now, else null. */
    @Synchronized
    fun tick(now: Long): Long? {
        val silence = now - lastBeat
        if (alarmed || silence < appAlarmAfter) return null
        alarmed = true
        return silence
    }

    /** The backup alarm was cancelled, so the next beat must set a new one. */
    @Synchronized
    fun disarmed() {
        lastArm = null
    }
}
