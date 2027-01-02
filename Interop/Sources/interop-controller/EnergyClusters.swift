import Matter
import MatterClusters

/// Reads the clusters of energy, and returns those that are there.
func readEnergyClusters(of node: MatterNode) async throws -> Set<ClusterID> {
    var reader = ClusterReader(reports: Array(try await node.read([AttributePath()])))
    try reader.read(
        ElectricalPowerMeasurement.self, ElectricalPowerMeasurement.powerMode,
        ElectricalPowerMeasurement.numberOfMeasurementTypes, ElectricalPowerMeasurement.accuracy,
        ElectricalPowerMeasurement.ranges, ElectricalPowerMeasurement.voltage, ElectricalPowerMeasurement.activeCurrent,
        ElectricalPowerMeasurement.reactiveCurrent, ElectricalPowerMeasurement.apparentCurrent,
        ElectricalPowerMeasurement.activePower, ElectricalPowerMeasurement.reactivePower,
        ElectricalPowerMeasurement.apparentPower, ElectricalPowerMeasurement.rmsVoltage,
        ElectricalPowerMeasurement.rmsCurrent, ElectricalPowerMeasurement.rmsPower,
        ElectricalPowerMeasurement.frequency, ElectricalPowerMeasurement.harmonicCurrents,
        ElectricalPowerMeasurement.harmonicPhases, ElectricalPowerMeasurement.powerFactor,
        ElectricalPowerMeasurement.neutralCurrent)
    try reader.read(
        ElectricalEnergyMeasurement.self, ElectricalEnergyMeasurement.accuracy,
        ElectricalEnergyMeasurement.cumulativeEnergyImported, ElectricalEnergyMeasurement.cumulativeEnergyExported,
        ElectricalEnergyMeasurement.periodicEnergyImported, ElectricalEnergyMeasurement.periodicEnergyExported,
        ElectricalEnergyMeasurement.cumulativeEnergyReset)
    try reader.read(
        EnergyEvse.self, EnergyEvse.state, EnergyEvse.supplyState, EnergyEvse.faultState,
        EnergyEvse.chargingEnabledUntil, EnergyEvse.dischargingEnabledUntil, EnergyEvse.circuitCapacity,
        EnergyEvse.minimumChargeCurrent, EnergyEvse.maximumChargeCurrent, EnergyEvse.maximumDischargeCurrent,
        EnergyEvse.userMaximumChargeCurrent, EnergyEvse.randomizationDelayWindow, EnergyEvse.nextChargeStartTime,
        EnergyEvse.nextChargeTargetTime, EnergyEvse.nextChargeRequiredEnergy, EnergyEvse.nextChargeTargetSoC,
        EnergyEvse.approximateEVEfficiency, EnergyEvse.stateOfCharge, EnergyEvse.batteryCapacity, EnergyEvse.vehicleID,
        EnergyEvse.sessionID, EnergyEvse.sessionDuration, EnergyEvse.sessionEnergyCharged,
        EnergyEvse.sessionEnergyDischarged)
    try reader.read(
        WaterHeaterManagement.self, WaterHeaterManagement.heaterTypes, WaterHeaterManagement.heatDemand,
        WaterHeaterManagement.tankVolume, WaterHeaterManagement.estimatedHeatRequired,
        WaterHeaterManagement.tankPercentage, WaterHeaterManagement.boostState)
    try reader.read(
        DeviceEnergyManagement.self, DeviceEnergyManagement.esaType, DeviceEnergyManagement.esaCanGenerate,
        DeviceEnergyManagement.esaState, DeviceEnergyManagement.absMinPower, DeviceEnergyManagement.absMaxPower,
        DeviceEnergyManagement.powerAdjustmentCapability, DeviceEnergyManagement.forecast,
        DeviceEnergyManagement.optOutState, DeviceEnergyManagement.powerRangeAdjustment)
    try reader.read(
        EnergyPreference.self, EnergyPreference.energyBalances, EnergyPreference.currentEnergyBalance,
        EnergyPreference.energyPriorities, EnergyPreference.lowPowerModeSensitivities,
        EnergyPreference.currentLowPowerModeSensitivity)
    try reader.read(
        PowerTopology.self, PowerTopology.availableEndpoints, PowerTopology.activeEndpoints,
        PowerTopology.electricalCircuitNodes)
    try reader.read(
        ElectricalGridConditions.self, ElectricalGridConditions.localGenerationAvailable,
        ElectricalGridConditions.currentConditions, ElectricalGridConditions.forecastConditions)
    try reader.read(
        CommodityPrice.self, CommodityPrice.tariffUnit, CommodityPrice.currency, CommodityPrice.currentPrice,
        CommodityPrice.priceForecast)
    try reader.read(
        CommodityTariff.self, CommodityTariff.tariffInfo, CommodityTariff.tariffUnit, CommodityTariff.startDate,
        CommodityTariff.dayEntries, CommodityTariff.dayPatterns, CommodityTariff.calendarPeriods,
        CommodityTariff.individualDays, CommodityTariff.currentDay, CommodityTariff.nextDay,
        CommodityTariff.currentDayEntry, CommodityTariff.currentDayEntryDate, CommodityTariff.nextDayEntry,
        CommodityTariff.nextDayEntryDate, CommodityTariff.tariffComponents, CommodityTariff.tariffPeriods,
        CommodityTariff.currentTariffComponents, CommodityTariff.nextTariffComponents,
        CommodityTariff.defaultRandomizationOffset, CommodityTariff.defaultRandomizationType)
    try reader.read(
        CommodityMetering.self, CommodityMetering.meteredQuantity, CommodityMetering.meteredQuantityTimestamp,
        CommodityMetering.tariffUnit, CommodityMetering.maximumMeteredQuantities)
    try reader.read(
        MeterIdentification.self, MeterIdentification.meterType, MeterIdentification.pointOfDelivery,
        MeterIdentification.meterSerialNumber, MeterIdentification.protocolVersion, MeterIdentification.powerThreshold)
    try reader.readMode(EnergyEvseMode.self)
    try reader.readMode(WaterHeaterMode.self)
    try reader.readMode(DeviceEnergyManagementMode.self)
    return reader.found
}

/// What an app of the SDK must have, and what to do with it.
struct Scenario {
    var clusters: Set<ClusterID>
    var drive: @Sendable (MatterNode) async throws -> Void = { _ in }

    static let all: [String: Scenario] = [
        "car": Scenario(
            clusters: [
                ElectricalPowerMeasurement.id, ElectricalEnergyMeasurement.id, DeviceEnergyManagement.id, EnergyEvse.id,
                PowerTopology.id, EnergyEvseMode.id, DeviceEnergyManagementMode.id,
            ], drive: chargeACar),
        "water": Scenario(
            clusters: [
                ElectricalPowerMeasurement.id, ElectricalEnergyMeasurement.id, WaterHeaterManagement.id,
                DeviceEnergyManagement.id, PowerTopology.id, WaterHeaterMode.id, DeviceEnergyManagementMode.id,
            ], drive: heatWater),
        "grid": Scenario(
            clusters: [
                CommodityPrice.id, ElectricalGridConditions.id, CommodityTariff.id, MeterIdentification.id,
                CommodityMetering.id,
            ], drive: askForPrices),
        "closure": Scenario(clusters: [ClosureControl.id, ClosureDimension.id], drive: openAClosure),
        "sensor": Scenario(clusters: [AmbientContextSensing.id]),
    ]

    static func named(_ name: String) -> Scenario? { all[name] ?? media[name] }

    func run(on node: MatterNode) async throws {
        let found = try await readHomeClusters(of: node)
            .union(readEnergyClusters(of: node)).union(readMediaClusters(of: node))
        let lacking = clusters.subtracting(found)
        guard lacking.isEmpty else { throw Failure(step: "find \(lacking)") }
        print("ok name all that it has: \(try await nameEverything(of: node)) attributes")
        try await drive(node)
    }
}

private func chargeACar(_ node: MatterNode) async throws {
    let station: EndpointID = 1
    try await node.invoke(EnergyEvse.Disable(), endpoint: station)
    try check(try await node.read(EnergyEvse.supplyState, endpoint: station) == .disabled, "disable the station")
    try await node.invoke(
        EnergyEvse.EnableCharging(minimumChargeCurrent: .amperes(6), maximumChargeCurrent: .amperes(16)),
        endpoint: station)
    try check(
        try await node.read(EnergyEvse.supplyState, endpoint: station) == .chargingEnabled, "let a vehicle charge")
    try check(
        try await node.read(EnergyEvse.minimumChargeCurrent, endpoint: station) == .amperes(6), "read a current")

    let targets: [EnergyEvse.ChargingTargetSchedule] = [
        .init(
            days: [.monday, .friday],
            chargingTargets: [
                .init(targetTimeMinutesPastMidnight: 7 * 60, targetSoC: 80, addedEnergy: .kilowattHours(20))
            ])
    ]
    try await node.invoke(EnergyEvse.SetTargets(chargingTargetSchedules: targets), endpoint: station)
    let stored = try await node.invoke(EnergyEvse.GetTargets(), endpoint: station).chargingTargetSchedules
    try check(stored == targets, "store the targets of a user")
    try await node.invoke(EnergyEvse.ClearTargets(), endpoint: station)
    try check(
        try await node.invoke(EnergyEvse.GetTargets(), endpoint: station).chargingTargetSchedules.isEmpty,
        "remove them")

    do {
        try await node.invoke(EnergyEvse.StartDiagnostics(), endpoint: station)
        throw Failure(step: "refuse to test a station that isn't disabled")
    } catch NodeError.refused { print("ok refuse to test a station that isn't disabled") }
    try await node.invoke(EnergyEvse.Disable(), endpoint: station)
    try await node.invoke(EnergyEvse.StartDiagnostics(), endpoint: station)
    try check(
        try await node.read(EnergyEvse.supplyState, endpoint: station) == .disabledDiagnostics, "test the station")
}

private func heatWater(_ node: MatterNode) async throws {
    let heater: EndpointID = 1
    try await node.invoke(
        WaterHeaterManagement.Boost(boostInfo: .init(duration: .seconds(600), temporarySetpoint: .celsius(60))),
        endpoint: heater)
    try check(try await node.read(WaterHeaterManagement.boostState, endpoint: heater) == .active, "boost")
    let events = try await node.readEvents([.event(WaterHeaterManagement.BoostStarted.self, endpoint: heater)])
    let started = try events.last?.result.get().value(as: WaterHeaterManagement.BoostStarted.self)
    try check(started?.boostInfo.temporarySetpoint == .celsius(60), "read how it boosts")
    try await node.invoke(WaterHeaterManagement.CancelBoost(), endpoint: heater)
    try check(try await node.read(WaterHeaterManagement.boostState, endpoint: heater) == .inactive, "stop it")
}

private func askForPrices(_ node: MatterNode) async throws {
    let gateway: EndpointID = 1
    let details: CommodityPrice.PriceDetail = [.description, .components]
    _ = try await node.invoke(CommodityPrice.GetDetailedPriceRequest(details: details), endpoint: gateway)
    _ = try await node.invoke(CommodityPrice.GetDetailedForecastRequest(details: details), endpoint: gateway)
    print("ok ask for the prices")
}

private func openAClosure(_ node: MatterNode) async throws {
    let door: EndpointID = 1
    try await node.invoke(ClosureControl.MoveTo(position: .moveToFullyOpen, latch: false), endpoint: door)
    let target = try await node.read(ClosureControl.overallTargetState, endpoint: door)
    try check(target?.position == .moveToFullyOpen, "open a closure")
}
