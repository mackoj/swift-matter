import Matter
import MatterClusters

// One function for each family.
extension ClusterReader {
    fileprivate mutating func readMode<C: ModeCluster>(_ cluster: C.Type) throws {
        try read(cluster, C.supportedModes, C.currentMode)
    }

    fileprivate mutating func readState<C: OperationalStateCluster>(_ cluster: C.Type) throws {
        try read(
            cluster, C.phaseList, C.currentPhase, C.countdownTime, C.operationalStateList, C.operationalState,
            C.operationalError)
    }

    fileprivate mutating func readResource<C: ResourceMonitoringCluster>(_ cluster: C.Type) throws {
        try read(
            cluster, C.condition, C.degradationDirection, C.changeIndication, C.inPlaceIndicator, C.lastChangedTime,
            C.replacementProductList)
    }

    fileprivate mutating func readConcentration<C: ConcentrationMeasurementCluster>(_ cluster: C.Type) throws {
        try read(
            cluster, C.measuredValue, C.minMeasuredValue, C.maxMeasuredValue, C.peakMeasuredValue,
            C.peakMeasuredValueWindow, C.averageMeasuredValue, C.averageMeasuredValueWindow, C.uncertainty,
            C.measurementUnit, C.measurementMedium, C.levelValue)
    }
}

/// Reads the clusters of sensors, closures, climate and appliances, and returns those that are there.
func readHomeClusters(of node: MatterNode) async throws -> Set<ClusterID> {
    var reader = ClusterReader(reports: Array(try await node.read([AttributePath()])))
    try reader.readResource(ActivatedCarbonFilterMonitoring.self)
    try reader.read(AirQuality.self, AirQuality.airQuality)
    try reader.read(
        AmbientContextSensing.self, AmbientContextSensing.humanActivityDetected, AmbientContextSensing.objectIdentified,
        AmbientContextSensing.audioContextDetected, AmbientContextSensing.ambientContextType,
        AmbientContextSensing.ambientContextTypeSupported, AmbientContextSensing.objectCountThresholdReached,
        AmbientContextSensing.objectCountConfig, AmbientContextSensing.objectCount,
        AmbientContextSensing.simultaneousDetectionLimit, AmbientContextSensing.holdTime,
        AmbientContextSensing.holdTimeLimits, AmbientContextSensing.predictedActivity,
        AmbientContextSensing.sensorFusionSupported)
    try reader.read(
        BooleanStateConfiguration.self, BooleanStateConfiguration.currentSensitivityLevel,
        BooleanStateConfiguration.supportedSensitivityLevels, BooleanStateConfiguration.defaultSensitivityLevel,
        BooleanStateConfiguration.alarmsActive, BooleanStateConfiguration.alarmsSuppressed,
        BooleanStateConfiguration.alarmsEnabled, BooleanStateConfiguration.alarmsSupported,
        BooleanStateConfiguration.sensorFault)
    try reader.readConcentration(CarbonDioxideConcentrationMeasurement.self)
    try reader.readConcentration(CarbonMonoxideConcentrationMeasurement.self)
    try reader.read(
        ClosureControl.self, ClosureControl.countdownTime, ClosureControl.mainState, ClosureControl.currentErrorList,
        ClosureControl.overallCurrentState, ClosureControl.overallTargetState, ClosureControl.latchControlModes)
    try reader.read(
        ClosureDimension.self, ClosureDimension.currentState, ClosureDimension.targetState, ClosureDimension.resolution,
        ClosureDimension.stepValue, ClosureDimension.unit, ClosureDimension.unitRange, ClosureDimension.limitRange,
        ClosureDimension.translationDirection, ClosureDimension.rotationAxis, ClosureDimension.overflow,
        ClosureDimension.modulationType, ClosureDimension.latchControlModes)
    try reader.read(
        DishwasherAlarm.self, DishwasherAlarm.mask, DishwasherAlarm.state, DishwasherAlarm.supported,
        DishwasherAlarm.latch)
    try reader.readMode(DishwasherMode.self)
    try reader.read(
        DoorLock.self, DoorLock.lockState, DoorLock.lockType, DoorLock.actuatorEnabled, DoorLock.doorState,
        DoorLock.doorOpenEvents, DoorLock.doorClosedEvents, DoorLock.openPeriod, DoorLock.numberOfTotalUsersSupported,
        DoorLock.numberOfPINUsersSupported, DoorLock.numberOfRFIDUsersSupported,
        DoorLock.numberOfWeekDaySchedulesSupportedPerUser, DoorLock.numberOfYearDaySchedulesSupportedPerUser,
        DoorLock.numberOfHolidaySchedulesSupported, DoorLock.maxPINCodeLength, DoorLock.minPINCodeLength,
        DoorLock.maxRFIDCodeLength, DoorLock.minRFIDCodeLength, DoorLock.credentialRulesSupport,
        DoorLock.numberOfCredentialsSupportedPerUser, DoorLock.language, DoorLock.ledSettings, DoorLock.autoRelockTime,
        DoorLock.soundVolume, DoorLock.operatingMode, DoorLock.unsupportedOperatingModes,
        DoorLock.defaultConfigurationRegister, DoorLock.enableLocalProgramming, DoorLock.enableOneTouchLocking,
        DoorLock.enableInsideStatusLED, DoorLock.enablePrivacyModeButton, DoorLock.localProgrammingFeatures,
        DoorLock.wrongCodeEntryLimit, DoorLock.userCodeTemporaryDisableTime, DoorLock.sendPINOverTheAir,
        DoorLock.requiresPINForRemoteOperation, DoorLock.expiringUserTimeout, DoorLock.aliroReaderVerificationKey,
        DoorLock.aliroReaderGroupIdentifier, DoorLock.aliroReaderGroupSubIdentifier,
        DoorLock.aliroExpeditedTransactionSupportedProtocolVersions, DoorLock.aliroGroupResolvingKey,
        DoorLock.aliroSupportedBLEUWBProtocolVersions, DoorLock.aliroBLEAdvertisingVersion,
        DoorLock.numberOfAliroCredentialIssuerKeysSupported, DoorLock.numberOfAliroEndpointKeysSupported)
    try reader.read(
        FanControl.self, FanControl.fanMode, FanControl.fanModeSequence, FanControl.percentSetting,
        FanControl.percentCurrent, FanControl.speedMax, FanControl.speedSetting, FanControl.speedCurrent,
        FanControl.rockSupport, FanControl.rockSetting, FanControl.windSupport, FanControl.windSetting,
        FanControl.airflowDirection)
    try reader.read(
        FlowMeasurement.self, FlowMeasurement.measuredValue, FlowMeasurement.minMeasuredValue,
        FlowMeasurement.maxMeasuredValue, FlowMeasurement.tolerance)
    try reader.readConcentration(FormaldehydeConcentrationMeasurement.self)
    try reader.readResource(HepaFilterMonitoring.self)
    try reader.read(
        IlluminanceMeasurement.self, IlluminanceMeasurement.measuredValue, IlluminanceMeasurement.minMeasuredValue,
        IlluminanceMeasurement.maxMeasuredValue, IlluminanceMeasurement.tolerance,
        IlluminanceMeasurement.lightSensorType)
    try reader.read(
        LaundryDryerControls.self, LaundryDryerControls.supportedDrynessLevels,
        LaundryDryerControls.selectedDrynessLevel)
    try reader.read(
        LaundryWasherControls.self, LaundryWasherControls.spinSpeeds, LaundryWasherControls.spinSpeedCurrent,
        LaundryWasherControls.numberOfRinses, LaundryWasherControls.supportedRinses)
    try reader.readMode(LaundryWasherMode.self)
    try reader.read(
        MicrowaveOvenControl.self, MicrowaveOvenControl.cookTime, MicrowaveOvenControl.maxCookTime,
        MicrowaveOvenControl.powerSetting, MicrowaveOvenControl.minPower, MicrowaveOvenControl.maxPower,
        MicrowaveOvenControl.powerStep, MicrowaveOvenControl.supportedWatts, MicrowaveOvenControl.selectedWattIndex,
        MicrowaveOvenControl.wattRating)
    try reader.readMode(MicrowaveOvenMode.self)
    try reader.read(
        ModeSelect.self, ModeSelect.description, ModeSelect.standardNamespace, ModeSelect.supportedModes,
        ModeSelect.currentMode, ModeSelect.startUpMode, ModeSelect.onMode)
    try reader.readConcentration(NitrogenDioxideConcentrationMeasurement.self)
    try reader.readState(OperationalState.self)
    try reader.readState(OvenCavityOperationalState.self)
    try reader.readMode(OvenMode.self)
    try reader.readConcentration(OzoneConcentrationMeasurement.self)
    try reader.readConcentration(Pm10ConcentrationMeasurement.self)
    try reader.readConcentration(Pm1ConcentrationMeasurement.self)
    try reader.readConcentration(Pm25ConcentrationMeasurement.self)
    try reader.read(
        PressureMeasurement.self, PressureMeasurement.measuredValue, PressureMeasurement.minMeasuredValue,
        PressureMeasurement.maxMeasuredValue, PressureMeasurement.tolerance, PressureMeasurement.scaledValue,
        PressureMeasurement.minScaledValue, PressureMeasurement.maxScaledValue, PressureMeasurement.scaledTolerance,
        PressureMeasurement.scale)
    try reader.read(
        PumpConfigurationAndControl.self, PumpConfigurationAndControl.maxPressure, PumpConfigurationAndControl.maxSpeed,
        PumpConfigurationAndControl.maxFlow, PumpConfigurationAndControl.minConstPressure,
        PumpConfigurationAndControl.maxConstPressure, PumpConfigurationAndControl.minCompPressure,
        PumpConfigurationAndControl.maxCompPressure, PumpConfigurationAndControl.minConstSpeed,
        PumpConfigurationAndControl.maxConstSpeed, PumpConfigurationAndControl.minConstFlow,
        PumpConfigurationAndControl.maxConstFlow, PumpConfigurationAndControl.minConstTemp,
        PumpConfigurationAndControl.maxConstTemp, PumpConfigurationAndControl.pumpStatus,
        PumpConfigurationAndControl.effectiveOperationMode, PumpConfigurationAndControl.effectiveControlMode,
        PumpConfigurationAndControl.capacity, PumpConfigurationAndControl.speed,
        PumpConfigurationAndControl.lifetimeRunningHours, PumpConfigurationAndControl.power,
        PumpConfigurationAndControl.lifetimeEnergyConsumed, PumpConfigurationAndControl.operationMode,
        PumpConfigurationAndControl.controlMode)
    try reader.readConcentration(RadonConcentrationMeasurement.self)
    try reader.read(
        RefrigeratorAlarm.self, RefrigeratorAlarm.mask, RefrigeratorAlarm.state, RefrigeratorAlarm.supported)
    try reader.readMode(RefrigeratorAndTemperatureControlledCabinetMode.self)
    try reader.readMode(RvcCleanMode.self)
    try reader.readState(RvcOperationalState.self)
    try reader.readMode(RvcRunMode.self)
    try reader.read(
        ServiceArea.self, ServiceArea.supportedAreas, ServiceArea.supportedMaps, ServiceArea.selectedAreas,
        ServiceArea.currentArea, ServiceArea.estimatedEndTime, ServiceArea.progress)
    try reader.read(
        SmokeCoAlarm.self, SmokeCoAlarm.expressedState, SmokeCoAlarm.smokeState, SmokeCoAlarm.coState,
        SmokeCoAlarm.batteryAlert, SmokeCoAlarm.deviceMuted, SmokeCoAlarm.testInProgress,
        SmokeCoAlarm.hardwareFaultAlert, SmokeCoAlarm.endOfServiceAlert, SmokeCoAlarm.interconnectSmokeAlarm,
        SmokeCoAlarm.interconnectCOAlarm, SmokeCoAlarm.contaminationState, SmokeCoAlarm.smokeSensitivityLevel,
        SmokeCoAlarm.expiryDate, SmokeCoAlarm.unmounted)
    try reader.read(
        SoilMeasurement.self, SoilMeasurement.soilMoistureMeasurementLimits, SoilMeasurement.soilMoistureMeasuredValue)
    try reader.read(Switch.self, Switch.numberOfPositions, Switch.currentPosition, Switch.multiPressMax)
    try reader.read(
        TemperatureAlarm.self, TemperatureAlarm.mask, TemperatureAlarm.state, TemperatureAlarm.supported,
        TemperatureAlarm.latch, TemperatureAlarm.criticalOverTemperatureThreshold,
        TemperatureAlarm.majorOverTemperatureThreshold, TemperatureAlarm.minorOverTemperatureThreshold,
        TemperatureAlarm.minorUnderTemperatureThreshold, TemperatureAlarm.majorUnderTemperatureThreshold,
        TemperatureAlarm.criticalUnderTemperatureThreshold)
    try reader.read(
        TemperatureControl.self, TemperatureControl.temperatureSetpoint, TemperatureControl.minTemperature,
        TemperatureControl.maxTemperature, TemperatureControl.step, TemperatureControl.selectedTemperatureLevel,
        TemperatureControl.supportedTemperatureLevels)
    try reader.read(
        Thermostat.self, Thermostat.localTemperature, Thermostat.outdoorTemperature, Thermostat.occupancy,
        Thermostat.absMinHeatSetpointLimit, Thermostat.absMaxHeatSetpointLimit, Thermostat.absMinCoolSetpointLimit,
        Thermostat.absMaxCoolSetpointLimit, Thermostat.piCoolingDemand, Thermostat.piHeatingDemand,
        Thermostat.hvacSystemTypeConfiguration, Thermostat.localTemperatureCalibration,
        Thermostat.occupiedCoolingSetpoint, Thermostat.occupiedHeatingSetpoint, Thermostat.unoccupiedCoolingSetpoint,
        Thermostat.unoccupiedHeatingSetpoint, Thermostat.minHeatSetpointLimit, Thermostat.maxHeatSetpointLimit,
        Thermostat.minCoolSetpointLimit, Thermostat.maxCoolSetpointLimit, Thermostat.minSetpointDeadBand,
        Thermostat.remoteSensing, Thermostat.controlSequenceOfOperation, Thermostat.systemMode,
        Thermostat.thermostatRunningMode, Thermostat.startOfWeek, Thermostat.numberOfWeeklyTransitions,
        Thermostat.numberOfDailyTransitions, Thermostat.temperatureSetpointHold,
        Thermostat.temperatureSetpointHoldDuration, Thermostat.thermostatProgrammingOperationMode,
        Thermostat.thermostatRunningState, Thermostat.setpointChangeSource, Thermostat.setpointChangeAmount,
        Thermostat.setpointChangeSourceTimestamp, Thermostat.occupiedSetback, Thermostat.occupiedSetbackMin,
        Thermostat.occupiedSetbackMax, Thermostat.unoccupiedSetback, Thermostat.unoccupiedSetbackMin,
        Thermostat.unoccupiedSetbackMax, Thermostat.emergencyHeatDelta, Thermostat.acType, Thermostat.acCapacity,
        Thermostat.acRefrigerantType, Thermostat.acCompressorType, Thermostat.acErrorCode, Thermostat.acLouverPosition,
        Thermostat.acCoilTemperature, Thermostat.acCapacityFormat, Thermostat.presetTypes, Thermostat.scheduleTypes,
        Thermostat.numberOfPresets, Thermostat.numberOfSchedules, Thermostat.numberOfScheduleTransitions,
        Thermostat.numberOfScheduleTransitionPerDay, Thermostat.activePresetHandle, Thermostat.activeScheduleHandle,
        Thermostat.presets, Thermostat.schedules, Thermostat.setpointHoldExpiryTimestamp,
        Thermostat.maxThermostatSuggestions, Thermostat.thermostatSuggestions, Thermostat.currentThermostatSuggestion,
        Thermostat.thermostatSuggestionNotFollowingReason)
    try reader.read(
        ThermostatUserInterfaceConfiguration.self, ThermostatUserInterfaceConfiguration.temperatureDisplayMode,
        ThermostatUserInterfaceConfiguration.keypadLockout,
        ThermostatUserInterfaceConfiguration.scheduleProgrammingVisibility)
    try reader.readConcentration(TotalVolatileOrganicCompoundsConcentrationMeasurement.self)
    try reader.read(
        ValveConfigurationAndControl.self, ValveConfigurationAndControl.openDuration,
        ValveConfigurationAndControl.defaultOpenDuration, ValveConfigurationAndControl.autoCloseTime,
        ValveConfigurationAndControl.remainingDuration, ValveConfigurationAndControl.currentState,
        ValveConfigurationAndControl.targetState, ValveConfigurationAndControl.currentLevel,
        ValveConfigurationAndControl.targetLevel, ValveConfigurationAndControl.defaultOpenLevel,
        ValveConfigurationAndControl.valveFault, ValveConfigurationAndControl.levelStep)
    try reader.readResource(WaterTankLevelMonitoring.self)
    try reader.read(
        WindowCovering.self, WindowCovering.type, WindowCovering.physicalClosedLimitLift,
        WindowCovering.physicalClosedLimitTilt, WindowCovering.currentPositionLift, WindowCovering.currentPositionTilt,
        WindowCovering.numberOfActuationsLift, WindowCovering.numberOfActuationsTilt, WindowCovering.configStatus,
        WindowCovering.currentPositionLiftPercentage, WindowCovering.currentPositionTiltPercentage,
        WindowCovering.operationalStatus, WindowCovering.targetPositionLiftPercent100ths,
        WindowCovering.targetPositionTiltPercent100ths, WindowCovering.endProductType,
        WindowCovering.currentPositionLiftPercent100ths, WindowCovering.currentPositionTiltPercent100ths,
        WindowCovering.installedOpenLimitLift, WindowCovering.installedClosedLimitLift,
        WindowCovering.installedOpenLimitTilt, WindowCovering.installedClosedLimitTilt, WindowCovering.mode,
        WindowCovering.safetyStatus)
    return reader.found
}

/// Those of the SDK's app that has nearly all of them. Its lock, its oven and its robot have the rest. No
/// program of the SDK has the closures, the ambient sensor or the alarm of temperatures.
let clustersOfAHome: Set<ClusterID> = [
    ActivatedCarbonFilterMonitoring.id, AirQuality.id, BooleanStateConfiguration.id,
    CarbonDioxideConcentrationMeasurement.id, CarbonMonoxideConcentrationMeasurement.id, DishwasherAlarm.id,
    DishwasherMode.id, FanControl.id, FlowMeasurement.id, FormaldehydeConcentrationMeasurement.id,
    HepaFilterMonitoring.id, IlluminanceMeasurement.id, LaundryDryerControls.id, LaundryWasherControls.id,
    LaundryWasherMode.id, MicrowaveOvenMode.id, ModeSelect.id, NitrogenDioxideConcentrationMeasurement.id,
    OperationalState.id, OvenCavityOperationalState.id, OvenMode.id, OzoneConcentrationMeasurement.id,
    Pm10ConcentrationMeasurement.id, Pm1ConcentrationMeasurement.id, Pm25ConcentrationMeasurement.id,
    PressureMeasurement.id, PumpConfigurationAndControl.id, RadonConcentrationMeasurement.id, RefrigeratorAlarm.id,
    RefrigeratorAndTemperatureControlledCabinetMode.id, RvcCleanMode.id, RvcOperationalState.id, RvcRunMode.id,
    SmokeCoAlarm.id, SoilMeasurement.id, Switch.id, TemperatureControl.id, Thermostat.id,
    ThermostatUserInterfaceConfiguration.id, TotalVolatileOrganicCompoundsConcentrationMeasurement.id,
    ValveConfigurationAndControl.id, WaterTankLevelMonitoring.id, WindowCovering.id,
]

/// Gives a user a code, and opens the door with it.
func driveLock(_ node: MatterNode) async throws {
    let door: EndpointID = 1
    let code = OctetString(Array("135790".utf8))
    try await node.invoke(
        DoorLock.SetUser(
            operationType: .add, userIndex: 1, userName: "Ada", userUniqueID: nil, userStatus: nil, userType: nil,
            credentialRule: nil),
        endpoint: door)
    let stored = try await node.invoke(
        DoorLock.SetCredential(
            operationType: .add, credential: .init(type: .pin, index: 1), credentialData: code, userIndex: 1,
            userStatus: nil, userType: nil),
        endpoint: door)
    try check(stored.status == .success, "store a code")
    let user = try await node.invoke(DoorLock.GetUser(userIndex: 1), endpoint: door)
    try check(
        user.userName == "Ada" && user.credentials == [.init(type: .pin, index: 1)], "read the user of the code")

    var states = node.values(of: DoorLock.lockState, endpoint: door).makeAsyncIterator()
    _ = try await states.next()
    try await node.invoke(DoorLock.LockDoor(pinCode: code), endpoint: door)
    try check(try await node.read(DoorLock.lockState, endpoint: door) == .locked, "lock the door")
    try await node.write(DoorLock.requiresPINForRemoteOperation, true, endpoint: door)
    do {
        try await node.invoke(DoorLock.UnlockDoor(pinCode: OctetString(Array("000000".utf8))), endpoint: door)
        throw Failure(step: "refuse a wrong code")
    } catch NodeError.refused { print("ok refuse a wrong code") }
    try await node.invoke(DoorLock.UnlockDoor(pinCode: code), endpoint: door)
    let isOpen = try await node.read(DoorLock.lockState, endpoint: door)
    try check(isOpen == .unlocked || isOpen == .unlatched, "unlock the door with the code")

    let operations = try await node.readEvents([.event(DoorLock.LockOperation.self, endpoint: door)])
    let last = try operations.last?.result.get().value(as: DoorLock.LockOperation.self)
    try check(last?.operationSource == .remote && last?.userIndex == 1, "tell who opened the door")
    try await node.invoke(DoorLock.ClearUser(userIndex: 1), endpoint: door)
    try check(
        try await node.invoke(DoorLock.GetUser(userIndex: 1), endpoint: door).userStatus == nil, "remove the user")
}

/// Heats, moves the setpoint, and changes the presets in one go.
func driveThermostat(_ node: MatterNode) async throws {
    guard
        let endpoint = try await node.readEndpoints().first(where: { $0.clusters.contains(Thermostat.id) })
    else { throw Failure(step: "find the thermostat") }
    let (id, features) = (endpoint.id, endpoint.features(of: Thermostat.self) ?? [])
    try await node.write(Thermostat.systemMode, .heat, endpoint: id)
    try await node.write(Thermostat.occupiedHeatingSetpoint, .celsius(20.5), endpoint: id)
    try await node.invoke(Thermostat.SetpointRaiseLower(mode: .heat, amount: 10), endpoint: id)
    try check(
        try await node.read(Thermostat.occupiedHeatingSetpoint, endpoint: id) == .celsius(21.5),
        "heat, and a degree more")
    try check(try await node.read(Thermostat.systemMode, endpoint: id) == .heat, "read the mode")

    try check(features.contains(.presets), "find presets")
    var presets = try await node.read(Thermostat.presets, endpoint: id)
    let count = presets.count
    let begun = try await node.invoke(
        Thermostat.AtomicRequest(requestType: .beginWrite, attributes: [Thermostat.presets.id], timeout: 5_000),
        endpoint: id)
    try check(begun.status == .success, "begin a write of the presets")
    presets.append(
        .init(
            handle: nil, scenario: .sleep, name: "Night", coolingSetpoint: .celsius(26), heatingSetpoint: .celsius(17),
            isBuiltIn: nil))
    try await node.write(Thermostat.presets, presets, endpoint: id)
    let written = try await node.invoke(
        Thermostat.AtomicRequest(requestType: .commitWrite, attributes: [Thermostat.presets.id]), endpoint: id)
    try check(written.status == .success, "commit it")
    let night = try await node.read(Thermostat.presets, endpoint: id).first { $0.name == "Night" }
    try check(try await node.read(Thermostat.presets, endpoint: id).count == count + 1, "add a preset")
    try await node.invoke(Thermostat.SetActivePresetRequest(presetHandle: night?.handle), endpoint: id)
    try check(try await node.read(Thermostat.activePresetHandle, endpoint: id) == night?.handle, "use it")
}
