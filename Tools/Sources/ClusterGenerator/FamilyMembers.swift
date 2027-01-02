extension Generator {
    /// The clusters that share a base.
    static let families = [modes, operationalStates, alarms, resources, concentrations]

    // MARK: Modes

    private static let modes = FamilyNotes(
        name: "ModeBase", clusters: "ModeCluster",
        doc: "A cluster for the mode of an appliance, such as ``OvenMode`` (application cluster specification, section "
            + "1.10). One function can show and change the mode of any of them.",
        own: ["ModeTag"],
        shared: ClusterNotes(
            source: "OvenMode",
            doc: "What the clusters of modes share. Each has its names for it: `OvenMode.ModeOption`.",
            attributes: [
                "supportedModes": "Those that ``currentMode`` takes.",
                "currentMode": "The `mode` of one of ``supportedModes``.",
            ],
            types: [
                "ModeTag": .init(
                    doc: "What a mode is for, whatever its label says. Others may come from a newer device.",
                    values: [
                        "kAuto": "The device decides.", "kVacation": "For a home where nobody is.",
                        "kMin": "The lowest setting.", "kMax": "The highest setting.",
                    ]),
                "ModeTagStruct": .init(
                    doc: "What a mode is for.", name: "Tag",
                    fields: [
                        "mfgCode": .init(
                            doc: "The maker who gives ``value`` its meaning. `nil` for a meaning of Matter itself.",
                            name: "vendorID"),
                        "value": .init(type: "ModeTag"),
                    ]),
                "ModeOptionStruct": .init(
                    doc: "A mode of the device.",
                    fields: [
                        "label": .init(doc: "For people, in the words of the maker."),
                        "mode": .init(doc: "What `ChangeToMode` takes."),
                        "modeTags": .init(doc: "For programs: what the mode is for."),
                    ]),
                "ModeChangeStatus": .init(
                    doc: "Whether the mode changed. Others may come from a newer device.",
                    values: [
                        "kGenericFailure": "The device can't go to this mode now.",
                        "kInvalidInMode": "Not from the current mode.",
                        "kCleaningInProgress": "From here on, a robot vacuum cleaner only.",
                    ]),
                "ChangeToModeResponse": .init(
                    doc: "Whether the mode changed.",
                    fields: [
                        "status": .init(type: "ModeChangeStatus"),
                        "statusText": .init(doc: "For people, such as why it didn't."),
                    ]),
            ],
            commands: [
                "ChangeToMode": .init(
                    "Changes the mode. The response says whether it did.",
                    fields: ["newMode": .init(doc: "The `mode` of one of the supported modes.")])
            ]),
        members: [
            mode("OvenMode", "the mode of an oven", "8.11"),
            mode("LaundryWasherMode", "the mode of a washing machine", "8.5", ["kWhites": "For white linen."]),
            mode(
                "RefrigeratorAndTemperatureControlledCabinetMode",
                "the mode of a refrigerator or of one of its cabinets",
                "8.7"),
            mode("RvcRunMode", "what a robot vacuum cleaner does", "7.2", ["kMapping": "It learns the place."]),
            mode("RvcCleanMode", "how a robot vacuum cleaner cleans", "7.3"),
            mode("DishwasherMode", "the mode of a dishwasher", "8.3"),
            mode("MicrowaveOvenMode", "the mode of a microwave oven, which ``MicrowaveOvenControl`` changes", "8.12"),
            mode(
                "EnergyEvseMode", "when a charging station charges, once ``EnergyEvse`` lets it", "9.4",
                [
                    "kManual": "As soon as the vehicle wants.", "kTimeOfUse": "For the targets of the user.",
                    "kSolarCharging": "With what the sun gives in excess.",
                    "kV2X": .init("The vehicle can give its energy.", name: "v2x"),
                ]),
            mode(
                "WaterHeaterMode", "when a tank keeps its water hot", "9.6",
                [
                    "kManual": "Always, to the setpoint of its ``Thermostat``.",
                    "kTimed": "With the schedules of its ``Thermostat``.",
                ]),
            mode(
                "DeviceEnergyManagementMode",
                "who may manage the energy of an appliance. Provisional in the Matter SDK",
                "9.8",
                [
                    "kNoOptimization": "Nobody.", "kDeviceOptimization": "The appliance itself.",
                    "kLocalOptimization": "An energy manager, for the good of the home.",
                    "kGridOptimization": "An energy manager, for the good of the grid.",
                ]),
        ])

    private static func mode(
        _ source: String, _ doc: String, _ section: String, _ tags: [String: ValueNote] = [:]
    ) -> ClusterNotes {
        let name = ClusterWriter.words(source).replacing("Rvc", with: "RVC")
        let isRobot = source.hasPrefix("Rvc")
        return ClusterNotes(
            source: source, doc: "\(name) (application cluster specification, section \(section)): \(doc).",
            features: isRobot ? ["kDirectModeChange": "The mode can change without going through idle."] : [:],
            types: ["ModeTag": .init(values: tags)])
    }

    // MARK: Operational state

    private static let operationalStates = FamilyNotes(
        name: "OperationalStateBase", clusters: "OperationalStateCluster",
        doc:
            "A cluster for what an appliance is doing, such as ``OperationalState`` (application cluster specification, "
            + "section 1.14). One function can show the state of any of them.",
        widest: ["OperationalStateEnum": "RvcOperationalState", "ErrorStateEnum": "RvcOperationalState"],
        shared: ClusterNotes(
            source: "OperationalState", doc: "What the clusters of operational states share.",
            attributes: [
                "phaseList": "The names of the steps, such as the rinse. `nil` for a device that doesn't tell.",
                "currentPhase": "The position in ``phaseList``, from zero.",
                "countdownTime": "What is left. `nil` when the device doesn't know.",
                "operationalStateList": "Those that the device can be in.",
                "operationalState": .init(type: "OperationalStateEnum"),
                "operationalError": "What is wrong, if the state is ``OperationalStateBase/State/error``.",
            ],
            types: [
                "OperationalStateEnum": .init(
                    doc: "What a device is doing. Others may come from a newer device, or from its maker above 127.",
                    name: "State", values: ["kSeekingCharger": "From here on, a robot vacuum cleaner only."]),
                "ErrorStateEnum": .init(
                    doc: "What is wrong. Others may come from a newer device, or from its maker above 127.",
                    name: "ErrorCode",
                    values: [
                        "kCommandInvalidInState": "The command doesn't suit what the device is doing.",
                        "kFailedToFindChargingDock": "From here on, a robot vacuum cleaner only.",
                    ]),
                "OperationalStateStruct": .init(
                    doc: "A state that a device can be in.", name: "StateDescription",
                    fields: [
                        "operationalStateID": .init(name: "state", type: "OperationalStateEnum"),
                        "operationalStateLabel": .init(doc: "For a state of the maker's own.", name: "label"),
                    ]),
                "ErrorStateStruct": .init(
                    doc: "What is wrong with a device.", name: "ErrorState",
                    fields: [
                        "errorStateID": .init(name: "code", type: "ErrorStateEnum"),
                        "errorStateLabel": .init(doc: "For an error of the maker's own.", name: "label"),
                        "errorStateDetails": .init(doc: "For people.", name: "details"),
                    ]),
                "OperationalCommandResponse": .init(
                    doc: "Whether the device did it.",
                    fields: [
                        "commandResponseState": .init(
                            doc: "Its code is ``ErrorCode/noError`` for a success.", name: "error")
                    ]),
            ],
            commands: [
                "Pause": "Stops for a while. `Resume` goes on.", "Stop": "Stops for good.", "Start": "Starts.",
                "Resume": "Goes on after a pause.",
            ],
            events: [
                "OperationalError": .init("Something went wrong.", fields: ["errorState": .init(name: "error")]),
                "OperationCompletion": .init(
                    "The device is done, whether it succeeded or not.",
                    fields: [
                        "completionErrorCode": .init(
                            doc: "``ErrorCode/noError`` for a success.", name: "error", type: "ErrorStateEnum"),
                        "totalOperationalTime": .init(doc: "With the pauses."),
                    ]),
            ]),
        members: [
            ClusterNotes(
                source: "OperationalState",
                doc: "Operational State (application cluster specification, section 1.14): what an appliance is doing."),
            ClusterNotes(
                source: "OvenCavityOperationalState",
                doc:
                    "Oven Cavity Operational State (application cluster specification, section 8.10): what a cavity of an "
                    + "oven is doing."),
            ClusterNotes(
                source: "RvcOperationalState",
                doc:
                    "RVC Operational State (application cluster specification, section 7.4): what a robot vacuum cleaner "
                    + "is doing.",
                commands: ["GoHome": "Goes back to its dock."]),
        ])

    // MARK: Alarms

    private static let alarms = FamilyNotes(
        name: "AlarmBase", clusters: "AlarmCluster",
        doc:
            "A cluster for the alarms of an appliance, such as ``DishwasherAlarm`` (application cluster specification, "
            + "section 1.15). One function can show the alarms of any of them.",
        own: ["AlarmBitmap"],
        shared: ClusterNotes(
            source: "DishwasherAlarm",
            doc: "What the clusters of alarms share. Each has its names for it: `DishwasherAlarm.Notify`.",
            attributes: [
                "mask": "The alarms that are enabled.", "state": "The alarms that are on.",
                "supported": "The alarms that the device has.",
            ],
            types: ["AlarmBitmap": .init(doc: "Some alarms. Others may come from a newer device.", name: "Alarms")],
            commands: [
                "Reset": "Turns off alarms that stay on until then.",
                "ModifyEnabledAlarms": .init(
                    "Enables these alarms, and no other.", fields: ["mask": .init(name: "alarms")]),
            ],
            events: [
                "Notify": .init(
                    "Alarms went on or off.",
                    fields: [
                        "active": .init(doc: "Those that went on."), "inactive": .init(doc: "Those that went off."),
                        "state": .init(doc: "Those that are on now."), "mask": .init(doc: "Those that are enabled."),
                    ])
            ]),
        members: [
            ClusterNotes(
                source: "RefrigeratorAlarm",
                doc: "Refrigerator Alarm (application cluster specification, section 8.8): a door left open.",
                types: ["AlarmBitmap": .init(values: ["kDoorOpen": "For too long."])]),
            ClusterNotes(
                source: "DishwasherAlarm",
                doc: "Dishwasher Alarm (application cluster specification, section 8.4): what stops a dishwasher.",
                features: ["kReset": latching], attributes: ["latch": latch],
                types: [
                    "AlarmBitmap": .init(
                        values: [
                            "kInflowError": "The water doesn't come in.", "kDrainError": "The water doesn't go out.",
                            "kTempTooLow": .init(name: "temperatureTooLow"),
                            "kTempTooHigh": .init(name: "temperatureTooHigh"),
                        ])
                ]),
            ClusterNotes(
                source: "TemperatureAlarm",
                doc:
                    "Temperature Alarm (application cluster specification, section 2.17): a temperature out of its range. "
                    + "Provisional in the Matter SDK, so it can still change.",
                features: [
                    "kReset": latching, "kOverTemperature": "It watches for too high a temperature.",
                    "kUnderTemperature": "It watches for too low a temperature.",
                    "kMajorThreshold": "It has thresholds before the critical ones.",
                    "kMinorThreshold": "It has thresholds before the major ones.",
                ],
                attributes: ["latch": latch],
                types: [
                    "AlarmBitmap": .init(
                        values: [
                            "kCriticalOverTemperatureAlarm": .init(name: "criticalOverTemperature"),
                            "kMajorOverTemperatureAlarm": .init(name: "majorOverTemperature"),
                            "kMinorOverTemperatureAlarm": .init(name: "minorOverTemperature"),
                            "kMinorUnderTemperatureAlarm": .init(name: "minorUnderTemperature"),
                            "kMajorUnderTemperatureAlarm": .init(name: "majorUnderTemperature"),
                            "kCriticalUnderTemperatureAlarm": .init(name: "criticalUnderTemperature"),
                        ])
                ],
                commands: [
                    "SetTemperatureAlarmThresholds":
                        "Changes the thresholds that the features say can change. `nil` keeps one."
                ]),
        ])

    private static let latching: ValueNote = "Some alarms stay on until `Reset`."
    private static let latch: AttributeNote = "The alarms that stay on until ``Reset``."

    // MARK: Resources

    private static let resources = FamilyNotes(
        name: "ResourceMonitoringBase", clusters: "ResourceMonitoringCluster",
        doc:
            "A cluster for something that wears out or runs out, such as ``HepaFilterMonitoring`` (application cluster "
            + "specification, section 2.8). One function can show any of them.",
        shared: ClusterNotes(
            source: "HepaFilterMonitoring", doc: "What the clusters of filters and tanks share.",
            features: [
                "kCondition": "The condition is known in percent.", "kWarning": "It warns before it is too late.",
                "kReplacementProductList": "It knows what to buy.",
            ],
            attributes: [
                "condition": "In percent. ``degradationDirection`` says which end is the good one.",
                "degradationDirection": "Where ``condition`` goes with time.",
                "changeIndication": "Whether to change it.", "inPlaceIndicator": "Whether it is there.",
                "lastChangedTime": "`nil` when nobody told.", "replacementProductList": "What to buy.",
            ],
            types: [
                "ChangeIndicationEnum": .init(
                    doc: "Whether to change something. Others may come from a newer device.",
                    values: ["kWarning": "Soon.", "kCritical": "Now."]),
                "DegradationDirectionEnum": .init(
                    doc: "Where a condition goes with time. Others may come from a newer device.",
                    values: ["kUp": "From 0 when new to 100.", "kDown": "From 100 when new to 0."]),
                "ProductIdentifierTypeEnum": .init(
                    doc: "The kind of a product's number. Others may come from a newer device.",
                    values: ["kOEM": "The number of its maker."]),
                "ReplacementProductStruct": .init(
                    doc: "A product to buy.",
                    fields: [
                        "productIdentifierType": .init(name: "type"), "productIdentifierValue": .init(name: "value"),
                    ]),
            ],
            commands: ["ResetCondition": "Says that it was changed."]),
        members: [
            resource("HepaFilterMonitoring", "HEPA Filter Monitoring", "a filter for particles"),
            resource("ActivatedCarbonFilterMonitoring", "Activated Carbon Filter Monitoring", "a filter for gases"),
            resource("WaterTankLevelMonitoring", "Water Tank Level Monitoring", "a tank of water"),
        ])

    private static func resource(_ source: String, _ name: String, _ doc: String) -> ClusterNotes {
        ClusterNotes(source: source, doc: "\(name) (application cluster specification, section 2.8): \(doc).")
    }

    // MARK: Concentrations

    private static let concentrations = FamilyNotes(
        name: "ConcentrationMeasurementBase", clusters: "ConcentrationMeasurementCluster",
        doc: "A cluster for how much of something is in the air, such as ``CarbonDioxideConcentrationMeasurement`` "
            + "(application cluster specification, section 2.10). One function can show any of them.",
        shared: ClusterNotes(
            source: "CarbonDioxideConcentrationMeasurement", doc: "What the clusters of concentrations share.",
            features: [
                "kNumericMeasurement": "It gives a number.", "kLevelIndication": "It gives a level, such as low.",
                "kMediumLevel": "The level can be medium.", "kCriticalLevel": "The level can be critical.",
                "kPeakMeasurement": "It keeps the highest number of a period.",
                "kAverageMeasurement": "It gives the average of a period.",
            ],
            attributes: [
                "measuredValue": "In ``measurementUnit``, as the other numbers. `nil` when it is unknown.",
                "minMeasuredValue": "The lowest that the sensor can tell.",
                "maxMeasuredValue": "The highest that the sensor can tell.",
                "peakMeasuredValue": "The highest of the last ``peakMeasuredValueWindow``.",
                "averageMeasuredValue": "The average of the last ``averageMeasuredValueWindow``.",
                "uncertainty": "How far ``measuredValue`` can be from the truth, either way.",
            ],
            types: [
                "LevelValueEnum": .init(doc: "How much there is. Others may come from a newer device."),
                "MeasurementMediumEnum": .init(doc: "What it is measured in. Others may come from a newer device."),
                "MeasurementUnitEnum": .init(
                    doc: "The unit of a concentration. Others may come from a newer device.",
                    values: [
                        "kPPM": "Parts per million.", "kPPB": "Parts per billion.", "kPPT": "Parts per trillion.",
                        "kMGM3": .init("mg/m³.", name: "milligramsPerCubicMeter"),
                        "kUGM3": .init("µg/m³.", name: "microgramsPerCubicMeter"),
                        "kNGM3": .init("ng/m³.", name: "nanogramsPerCubicMeter"),
                        "kPM3": .init(name: "particlesPerCubicMeter"),
                        "kBQM3": .init("Bq/m³.", name: "becquerelsPerCubicMeter"),
                        "kDBPM": .init("Decibels from a milliwatt.", name: "decibelMilliwatts"),
                        "kPCFT": .init("Particles in a cubic foot.", name: "particlesPerCubicFoot"),
                    ]),
            ]),
        members: [
            concentration("CarbonMonoxide", "Carbon Monoxide"), concentration("CarbonDioxide", "Carbon Dioxide"),
            concentration("NitrogenDioxide", "Nitrogen Dioxide"), concentration("Ozone", "Ozone"),
            concentration("Pm25", "PM2.5", ": particles of 2.5 µm at most"),
            concentration("Formaldehyde", "Formaldehyde"), concentration("Pm1", "PM1", ": particles of 1 µm at most"),
            concentration("Pm10", "PM10", ": particles of 10 µm at most"),
            concentration("TotalVolatileOrganicCompounds", "Total Volatile Organic Compounds"),
            concentration("Radon", "Radon"),
        ])

    private static func concentration(_ source: String, _ name: String, _ doc: String = "") -> ClusterNotes {
        ClusterNotes(
            source: "\(source)ConcentrationMeasurement",
            doc: "\(name) Concentration Measurement (application cluster specification, section 2.10)\(doc).")
    }
}
