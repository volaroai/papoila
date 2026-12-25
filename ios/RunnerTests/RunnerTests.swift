import Testing

@testable import Runner

struct WatchdogTests {
  var watchdog = Watchdog(appAlarmAfter: 45, rearmEvery: 60, now: 0)

  @Test mutating func ringsOnceUntilBeatsReturn() {
    _ = watchdog.beat(now: 5)
    #expect(watchdog.tick(now: 49.9) == nil)
    #expect(watchdog.tick(now: 50) == 45)
    #expect(watchdog.tick(now: 51) == nil)
    _ = watchdog.beat(now: 60)
    #expect(watchdog.tick(now: 105) == 45)
  }

  @Test mutating func ringsWhenNoBeatEverArrives() {
    #expect(watchdog.tick(now: 45) == 45)
  }

  @Test mutating func postponesAtMostOncePerInterval() {
    let first = watchdog.beat(now: 0)
    let early = watchdog.beat(now: 59.9)
    let due = watchdog.beat(now: 60)
    watchdog.disarmed()
    let afterDisarm = watchdog.beat(now: 61)
    #expect([first, early, due, afterDisarm] == [true, false, true, true])
  }
}
