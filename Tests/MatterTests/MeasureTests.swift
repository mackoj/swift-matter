import Testing

@testable import Matter

@Suite struct MeasureTests {
    @Test(
        arguments: [
            (21.5, 2150), (-0.005, -1), (-40, -4000), (1_000, .max), (-1_000, .min), (.infinity, .max),
        ] as [(Double, Int16)])
    func aTemperatureIsTheNearestOne(degrees: Double, rawValue: Int16) {
        #expect(Temperature.celsius(degrees).rawValue == rawValue)
    }

    @Test func aMeasureTellsItsUnit() {
        #expect(Temperature(rawValue: 2150).celsius == 21.5)
        #expect(Percentage.percent(45.67).rawValue == 4567)
        #expect(Percentage(rawValue: 4567).percent == 45.67)
        #expect(Percentage.percent(-1).rawValue == 0)
        #expect(Percentage.percent(.nan).rawValue == 0)
    }

    /// 65 535 tenths mean something else than a time.
    @Test(
        arguments: [
            (.milliseconds(1_540), 15), (.zero, 0), (.seconds(-1), 0), (.seconds(6_553.5), 0xfffe),
            (.seconds(100_000), 0xfffe),
        ] as [(Duration, UInt16)])
    func aFadeIsInTenthsOfASecond(duration: Duration, rawValue: UInt16) {
        #expect(TenthsOfSecond(duration).rawValue == rawValue)
    }

    @Test func timesGiveADuration() {
        #expect(TenthsOfSecond.seconds(1.5).duration == .milliseconds(1_500))
        #expect(WholeSeconds(.seconds(90)).rawValue == 90)
        #expect(WholeSeconds.seconds(90).duration == .seconds(90))
    }

    @Test func aCertificateCountsFrom2000() {
        #expect(MatterDate(epochSeconds: 0).since1970 == .seconds(946_684_800))
        #expect(MatterDate(epochSeconds: 1) > MatterDate(epochSeconds: 0))
    }

    @Test func aDateOfTheProtocolComesBack() {
        let date = MatterDate(since1970: .seconds(1_798_848_000) + .microseconds(250_001))
        #expect(EpochMicroseconds(date).date == date)
        #expect(EpochMicroseconds(rawValue: 1).date.since1970 == .seconds(946_684_800) + .microseconds(1))
        #expect(EpochSeconds(date).date == MatterDate(since1970: .seconds(1_798_848_000)))
        // The protocol counts from 2000, and no further than its numbers go.
        let old = MatterDate(since1970: .zero)
        #expect(EpochMicroseconds(old).rawValue == 0)
        #expect(EpochSeconds(old).rawValue == 0)
        #expect(EpochSeconds(MatterDate(since1970: .seconds(1 << 40))).rawValue == .max)
        #expect(EpochMicroseconds(rawValue: .max).date > date)
    }
}
