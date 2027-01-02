import Matter
import MatterClusters
import MatterTesting
import Testing

/// The clusters of energy, and their units.
@Suite("Energy clusters")
struct EnergyClusterTests {
    @Test func aMeasureTellsItsUnit() {
        #expect(Voltage.volts(230.5).rawValue == 230_500 && Voltage(rawValue: -1_500).volts == -1.5)
        #expect(ElectricCurrent.amperes(16).rawValue == 16_000 && ElectricCurrent(rawValue: 1).amperes == 0.001)
        #expect(Frequency.hertz(50).rawValue == 50_000)
        #expect(Power.watts(-2_000).rawValue == -2_000_000 && Power.watts(1) < .watts(2))
        #expect(Energy.kilowattHours(1.5) == .wattHours(1_500) && Energy(rawValue: 2_000_000).kilowattHours == 2)
        #expect(ReactivePower.voltAmperesReactive(3).voltAmperesReactive == 3)
        #expect(ApparentPower.voltAmperes(3).voltAmperes == 3)
        #expect(ReactiveEnergy.voltAmpereReactiveHours(3).voltAmpereReactiveHours == 3)
        #expect(ApparentEnergy.voltAmpereHours(3).voltAmpereHours == 3)
        #expect(BatteryCapacity.ampereHours(2.4).rawValue == 2_400)
    }

    @Test func aMeasureStaysInItsLimits() {
        #expect(SupplyVoltage.volts(-1).rawValue == 0 && SupplyVoltage.volts(1e9).rawValue == .max)
        #expect(Power.watts(.infinity).rawValue == .max && Power.watts(.nan).rawValue == .min)
    }

    /// The SDK refuses a signed integer where it expects an unsigned one, and the other way around.
    @Test func aSourceOfPowerSendsUnsignedNumbers() throws {
        #expect(SupplyVoltage.volts(3).tlv == .uint(3_000))
        #expect(Voltage.volts(3).tlv == .int(3_000))
        #expect(throws: TLVError.unexpectedValue) { try SupplyVoltage(tlv: .int(3_000)) }
        #expect(throws: TLVError.unexpectedValue) { try Voltage(tlv: .uint(3_000)) }
    }

    @Test(arguments: [(UInt8(0), 2_315.0), (2, 23.15), (4, 0.2315), (255, 0)])
    func aCurrencySaysWhereTheDecimalPointIs(decimalPoints: UInt8, amount: Double) {
        let currency = CommodityPrice.Currency(code: 978, decimalPoints: decimalPoints)
        #expect(abs(Money(rawValue: 2_315).amount(in: currency) - amount) < 1e-12)
        #expect(Money(rawValue: -2_315).amount(in: currency) <= 0)
    }

    @Test func aStationKeepsTheTargetsOfItsUser() async throws {
        // Given
        let targets: [EnergyEvse.ChargingTargetSchedule] = [
            .init(
                days: [.monday, .friday],
                chargingTargets: [.init(targetTimeMinutesPastMidnight: 420, addedEnergy: .kilowattHours(20))])
        ]
        let received = Received()
        let station = ClusterServer(EnergyEvse.self, revision: 3, features: [.chargingPreferences]) { cluster in
            cluster.add(EnergyEvse.maximumChargeCurrent, .amperes(0))
            cluster.on(EnergyEvse.SetTargets.self) { command, _ in
                await received.set(command.chargingTargetSchedules)
                return .init()
            }
            cluster.on(EnergyEvse.GetTargets.self) { _, _ in
                .init(chargingTargetSchedules: await received.targets)
            }
            cluster.on(EnergyEvse.EnableCharging.self) { command, context in
                try await context.set(EnergyEvse.maximumChargeCurrent, to: command.maximumChargeCurrent)
                return .init()
            }
        }
        let home = Home()
        _ = try await home.device(
            endpoints: [.init(id: 1, deviceTypes: [.init(id: 0x050c, revision: 2)], clusters: [station])])
        let node = try await home.controller().commission(code: code(), attestation: policy)

        // When
        try await node.invoke(EnergyEvse.SetTargets(chargingTargetSchedules: targets), endpoint: 1)
        try await node.invoke(
            EnergyEvse.EnableCharging(minimumChargeCurrent: .amperes(6), maximumChargeCurrent: .amperes(16)),
            endpoint: 1)

        // Then
        #expect(try await node.invoke(EnergyEvse.GetTargets(), endpoint: 1).chargingTargetSchedules == targets)
        #expect(try await node.read(EnergyEvse.maximumChargeCurrent, endpoint: 1) == .amperes(16))
    }

    private actor Received {
        private(set) var targets: [EnergyEvse.ChargingTargetSchedule] = []
        func set(_ targets: [EnergyEvse.ChargingTargetSchedule]) { self.targets = targets }
    }

    /// The numbers are those of the SDK's description.
    @Test func aTariffKeepsWhatIsUnknownApartFromWhatIsAbsent() throws {
        // Given
        let component = CommodityTariff.TariffComponent(
            tariffComponentID: 7, price: .some(.init(priceType: .standard, price: Money(rawValue: 2_315))),
            powerThreshold: .init(powerThreshold: .watts(6_000), powerThresholdSource: .contract),
            threshold: nil, label: .some(nil))

        // When
        let tlv = component.tlv

        // Then
        #expect(
            tlv
                == .fields([
                    0: .uint(7), 1: .fields([0: .uint(0), 1: .int(2_315)]),
                    5: .fields([0: .int(6_000_000), 2: .uint(0)]), 6: .null, 7: .null,
                ]))
        #expect(try CommodityTariff.TariffComponent(tlv: tlv) == component)
        #expect(component.label == .some(nil) && component.externalID == nil)
    }

    @Test func aPreferenceIsAStepBetweenTwoOpposites() throws {
        let balance = EnergyPreference.Balance(step: 50, label: "Balanced")
        #expect(balance.tlv == .fields([0: .uint(50), 1: .string("Balanced")]))
        #expect(try EnergyPreference.Balance(tlv: balance.tlv) == balance)
        #expect(EnergyPreference.id == 0x009b && EnergyPreference.currentEnergyBalance.id == 1)
        #expect(EnergyPreference.EnergyPriority.waterConsumption.rawValue == 3)
    }
}
