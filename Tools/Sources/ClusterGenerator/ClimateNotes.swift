extension Generator {
    /// Heat, air and water.
    static let climate = [
        thermostat,
        ClusterNotes(
            source: "ThermostatUserInterfaceConfiguration",
            doc:
                "Thermostat User Interface Configuration (application cluster specification, section 4.5): the screen and "
                + "the keys of a thermostat.",
            attributes: [
                "temperatureDisplayMode": "The unit that it shows.",
                "keypadLockout": "How much of its keys is locked.",
                "scheduleProgrammingVisibility": "Whether the schedules can be changed on the thermostat itself.",
            ],
            types: [
                "TemperatureDisplayModeEnum": .init(doc: "A unit to show. Others may come from a newer device."),
                "KeypadLockoutEnum": .init(
                    doc: "How much of the keys is locked. Others may come from a newer device.",
                    values: [
                        "kLockout1": "What each level locks is up to the maker.",
                        "kLockout5": "The least that can be done.",
                    ]),
                "ScheduleProgrammingVisibilityEnum": .init(
                    doc: "Whether schedules can be changed. Others may come from a newer device.",
                    values: [
                        "kScheduleProgrammingPermitted": .init(name: "permitted"),
                        "kScheduleProgrammingDenied": .init(name: "denied"),
                    ]),
            ]),
        ClusterNotes(
            source: "FanControl",
            doc: "Fan Control (application cluster specification, section 4.4): a fan, or what has one.",
            features: [
                "kMultiSpeed": "It has speeds: see ``speedSetting``.", "kAuto": "It can choose its speed by itself.",
                "kRocking": "It can rock.", "kWind": "It can blow as the wind does.", "kStep": "It takes ``Step``.",
                "kAirflowDirection": "It can blow the other way.",
            ],
            attributes: [
                "fanModeSequence": "The modes that it has.",
                "percentSetting": "The speed to run at, from 0 when off to 100. `nil` when the fan chooses.",
                "percentCurrent": "The speed it runs at, from 0 to 100.", "speedMax": "The highest speed.",
                "speedSetting": "The speed to run at, from 0 when off to ``speedMax``. `nil` when the fan chooses.",
                "speedCurrent": "The speed it runs at.", "rockSupport": "How it can rock.",
                "windSupport": "How it can blow.",
            ],
            types: [
                "FanModeEnum": .init(
                    doc: "How a fan works. Others may come from a newer device.",
                    values: ["kOn": "Not used anymore: say high.", "kSmart": "Not used anymore: say auto."]),
                "FanModeSequenceEnum": .init(doc: "The modes that a fan has. Others may come from a newer device."),
                "AirflowDirectionEnum": .init(doc: "Which way a fan blows. Others may come from a newer device."),
                "StepDirectionEnum": .init(doc: "Faster or slower. Others may come from a newer device."),
                "RockBitmap": .init(
                    doc: "How a fan rocks. Others may come from a newer device.",
                    values: [
                        "kRockLeftRight": .init(name: "leftRight"), "kRockUpDown": .init(name: "upDown"),
                        "kRockRound": .init(name: "round"),
                    ]),
                "WindBitmap": .init(doc: "How a fan blows as the wind does. Others may come from a newer device."),
            ],
            commands: [
                "Step": .init(
                    "Goes to the next speed.",
                    fields: [
                        "wrap": .init(doc: "Whether the lowest comes after the highest."),
                        "lowestOff": .init(doc: "Whether off is one of the speeds."),
                    ])
            ]),
        pump,
    ]

    private static let pump = ClusterNotes(
        source: "PumpConfigurationAndControl",
        doc:
            "Pump Configuration and Control (application cluster specification, section 4.2): a pump, such as that of a "
            + "heating system.",
        features: [
            "kConstantPressure": "It can keep a pressure.",
            "kCompensatedPressure": "It can make up for what the pipes lose.",
            "kConstantFlow": "It can keep a flow.", "kConstantSpeed": "It can keep a speed.",
            "kConstantTemperature": "It can keep a temperature.", "kAutomatic": "It can choose by itself.",
            "kLocalOperation": "It can be set by hand.",
        ],
        attributes: [
            "maxPressure": .init(type: "Pressure"), "maxSpeed": "In revolutions per minute.",
            "maxFlow": .init(type: "Flow"),
            "minConstPressure": .init("When it keeps a pressure.", type: "Pressure"),
            "maxConstPressure": .init("When it keeps a pressure.", type: "Pressure"),
            "minCompPressure": .init("When it makes up for the pipes.", type: "Pressure"),
            "maxCompPressure": .init("When it makes up for the pipes.", type: "Pressure"),
            "minConstSpeed": "When it keeps a speed, in revolutions per minute.",
            "maxConstSpeed": "When it keeps a speed, in revolutions per minute.",
            "minConstFlow": .init("When it keeps a flow.", type: "Flow"),
            "maxConstFlow": .init("When it keeps a flow.", type: "Flow"),
            "minConstTemp": .init("When it keeps a temperature.", type: "Temperature"),
            "maxConstTemp": .init("When it keeps a temperature.", type: "Temperature"),
            "effectiveOperationMode": "What it does, which can differ from ``operationMode``.",
            "effectiveControlMode": "What it keeps, which can differ from ``controlMode``.",
            "capacity": "How hard it works, in hundredths of a percent of its most.",
            "speed": "In revolutions per minute.",
            "power": "In watts.", "lifetimeEnergyConsumed": "In kilowatt-hours.",
        ],
        types: [
            "ControlModeEnum": .init(doc: "What a pump keeps constant. Others may come from a newer device."),
            "OperationModeEnum": .init(
                doc: "How a pump works. Others may come from a newer device.",
                values: ["kLocal": "As it was set by hand."]),
            "PumpStatusBitmap": .init(
                doc: "What goes on with a pump. Others may come from a newer device.", name: "Status",
                values: ["kLocalOverride": "It was set by hand, and doesn't do what it was told."]),
        ],
        events: [
            "SupplyVoltageLow": "The voltage is too low.", "SupplyVoltageHigh": "The voltage is too high.",
            "PowerMissingPhase": "A phase of its power is missing.", "SystemPressureLow": "The pressure is too low.",
            "SystemPressureHigh": "The pressure is too high.", "DryRunning": "It runs without water.",
            "MotorTemperatureHigh": "Its motor is too hot.", "PumpMotorFatalFailure": "Its motor is broken.",
            "ElectronicTemperatureHigh": "Its electronics are too hot.", "PumpBlocked": "It is blocked.",
            "SensorFailure": "A sensor is broken.",
            "ElectronicNonFatalFailure": "Its electronics failed, and it still runs.",
            "ElectronicFatalFailure": "Its electronics are broken.", "GeneralFault": "Something is wrong.",
            "Leakage": "It leaks.", "AirDetection": "There is air in it.",
            "TurbineOperation": "The water turns it, and not the other way round.",
        ])

    private static let schedule = "Only between two ``AtomicRequest``: one that begins, and one that commits."

    private static let thermostat = ClusterNotes(
        source: "Thermostat",
        doc:
            "Thermostat (application cluster specification, section 4.3): heating and cooling. The simplest use writes "
            + "``systemMode`` and ``occupiedHeatingSetpoint``.",
        features: [
            "kOccupancy": "It has other setpoints for an empty place.",
            "kScheduleConfiguration": "The old weekly schedules. Newer ones have ``matterScheduleConfiguration``.",
            "kSetback": "Not used anymore.", "kAutoMode": "It can heat and cool by itself.",
            "kLocalTemperatureNotExposed": "It doesn't tell the temperature.",
            "kMatterScheduleConfiguration": "It has ``schedules``.", "kPresets": "It has ``presets``.",
            "kThermostatSuggestions": "It takes suggestions, such as to save energy.",
        ],
        attributes: [
            "localTemperature": "`nil` when it is unknown, or not told.",
            "occupancy": "Whether somebody is there.",
            "absMinHeatSetpointLimit": "The lowest that the device can heat to.",
            "absMaxHeatSetpointLimit": "The highest that the device can heat to.",
            "absMinCoolSetpointLimit": "The lowest that the device can cool to.",
            "absMaxCoolSetpointLimit": "The highest that the device can cool to.",
            "PICoolingDemand": "In percent.", "PIHeatingDemand": "In percent.",
            "localTemperatureCalibration": "What to add to the temperature it measures, in tenths of a degree.",
            "occupiedCoolingSetpoint": "What to cool to.", "occupiedHeatingSetpoint": "What to heat to.",
            "unoccupiedCoolingSetpoint": "What to cool to when nobody is there.",
            "unoccupiedHeatingSetpoint": "What to heat to when nobody is there.",
            "minHeatSetpointLimit": "The lowest that the owner allows.",
            "maxHeatSetpointLimit": "The highest that the owner allows.",
            "minCoolSetpointLimit": "The lowest that the owner allows.",
            "maxCoolSetpointLimit": "The highest that the owner allows.",
            "minSetpointDeadBand": .init(
                "How far the heating setpoint stays below the cooling one, in tenths of a degree. Newer devices ignore a "
                    + "write."),
            "remoteSensing": "What is measured by other devices.",
            "controlSequenceOfOperation": "Whether it heats, cools or both.",
            "thermostatRunningMode": "What the automatic mode does now.",
            "temperatureSetpointHold": "Whether it keeps its setpoint, whatever the schedule says.",
            "temperatureSetpointHoldDuration": "In minutes. `nil` for until it is told.",
            "thermostatRunningState": "What runs now.",
            "setpointChangeAmount": .init("The difference, and not a temperature.", type: "Temperature"),
            "occupiedSetback": "In tenths of a degree.", "occupiedSetbackMin": "In tenths of a degree.",
            "occupiedSetbackMax": "In tenths of a degree.", "unoccupiedSetback": "In tenths of a degree.",
            "unoccupiedSetbackMin": "In tenths of a degree.", "unoccupiedSetbackMax": "In tenths of a degree.",
            "emergencyHeatDelta": "How far from its setpoint it calls for all the heat, in tenths of a degree.",
            "ACCapacity": "In the unit of ``acCapacityFormat``.", "ACCapacityformat": .init(name: "acCapacityFormat"),
            "activePresetHandle": "The one of ``presets`` in use.",
            "activeScheduleHandle": "The one of ``schedules`` in use.",
            "presets": .init(schedule), "schedules": .init(schedule),
            "setpointHoldExpiryTimestamp": "When it goes back to its schedule.",
        ],
        types: thermostatTypes,
        commands: [
            "SetpointRaiseLower": .init(
                "Moves a setpoint.", fields: ["amount": .init(doc: "In tenths of a degree, and negative to lower it.")]),
            "SetWeeklySchedule": "Changes an old weekly schedule.",
            "GetWeeklySchedule": "Asks for an old weekly schedule.",
            "ClearWeeklySchedule": "Removes the old weekly schedules.",
            "SetActiveScheduleRequest": "Follows one of ``schedules``.",
            "SetActivePresetRequest": .init(
                "Uses one of ``presets``.", fields: ["presetHandle": .init(doc: "`nil` for none.")]),
            "AddThermostatSuggestion": .init(
                "Suggests one of ``presets`` for a while.", fields: ["effectiveTime": .init(doc: "`nil` for now.")]),
            "RemoveThermostatSuggestion": "Takes a suggestion back.",
            "AtomicRequest": .init(
                "Begins, commits or cancels a write of ``presets`` or ``schedules``, which then change all at once (core "
                    + "specification, section 7.15).",
                fields: [
                    "attributeRequests": .init(name: "attributes"),
                    "timeout": .init(doc: "In milliseconds. Needed to begin."),
                ]),
        ],
        events: [
            "SystemModeChange": "The mode changed.", "LocalTemperatureChange": "The temperature changed.",
            "OccupancyChange": "Somebody came, or everybody left.", "SetpointChange": "A setpoint changed.",
            "RunningStateChange": "Something started or stopped.",
            "RunningModeChange": "The automatic mode went from heating to cooling, or back.",
            "ActiveScheduleChange": "Another schedule is in use.", "ActivePresetChange": "Another preset is in use.",
        ])

    private static let thermostatTypes: [String: TypeNote] = [
        "ACCapacityFormatEnum": .init(
            doc: "A unit of capacity. Others may come from a newer device.",
            values: ["kBTUh": .init("British thermal units per hour.", name: "btuPerHour")]),
        "ACCompressorTypeEnum": .init(
            doc: "The climate that a compressor is made for. Others may come from a newer device.",
            values: ["kT1": "Up to 43 °C.", "kT2": "Up to 35 °C.", "kT3": "Up to 52 °C."]),
        "ACLouverPositionEnum": .init(doc: "How open the louvers are. Others may come from a newer device."),
        "ACTypeEnum": .init(doc: "The kind of air conditioner. Others may come from a newer device."),
        "ControlSequenceOfOperationEnum": .init(
            doc: "Whether a device heats, cools or both. Others may come from a newer device.", name: "ControlSequence"),
        "SystemModeEnum": .init(
            doc: "What a thermostat is told to do. Others may come from a newer device.",
            values: ["kAuto": "Heats and cools as needed."]),
        "ThermostatRunningModeEnum": .init(
            doc: "What the automatic mode does. Others may come from a newer device.", name: "RunningMode"),
        "RelayStateBitmap": .init(doc: "What runs. Others may come from a newer device.", name: "RunningState"),
        "HVACSystemTypeBitmap": .init(
            doc: "What the thermostat drives. Others may come from a newer device.",
            values: [
                "kCoolingStage": "The bits that count the stages of cooling, less one.",
                "kHeatingStage": "The bits that count the stages of heating, less one.",
            ]),
        "OccupancyBitmap": .init(doc: "Whether somebody is there. Others may come from a newer device."),
        "RemoteSensingBitmap": .init(doc: "What other devices measure. Others may come from a newer device."),
        "TemperatureSetpointHoldEnum": .init(
            doc: "Whether a setpoint is kept. Others may come from a newer device.", name: "SetpointHold",
            values: ["kSetpointHoldOff": .init(name: "off"), "kSetpointHoldOn": .init(name: "on")]),
        "PresetScenarioEnum": .init(doc: "When a preset is for. Others may come from a newer device."),
        "PresetStruct": .init(
            doc: "Setpoints for a moment of life, such as sleep.",
            fields: [
                "presetHandle": .init(doc: "`nil` for a new one: the thermostat gives it.", name: "handle"),
                "presetScenario": .init(name: "scenario"),
                "builtIn": .init(doc: "Whether it can't be removed. `nil` for a new one.", name: "isBuiltIn"),
            ]),
        "PresetTypeStruct": .init(
            doc: "How many presets a thermostat takes of a kind.",
            fields: ["presetScenario": .init(name: "scenario"), "presetTypeFeatures": .init(name: "features")]),
        "ScheduleStruct": .init(
            doc: "What to do through the week.",
            fields: [
                "scheduleHandle": .init(doc: "`nil` for a new one: the thermostat gives it.", name: "handle"),
                "builtIn": .init(doc: "Whether it can't be removed. `nil` for a new one.", name: "isBuiltIn"),
            ]),
        "ScheduleTypeStruct": .init(
            doc: "How many schedules a thermostat takes of a kind.",
            fields: ["scheduleTypeFeatures": .init(name: "features")]),
        "ScheduleTransitionStruct": .init(
            doc: "What to do from a moment of the week.",
            fields: ["transitionTime": .init(doc: "In minutes from midnight.", name: "time")]),
        "WeeklyScheduleTransitionStruct": .init(
            doc: "What to do from a moment of the day.",
            fields: ["transitionTime": .init(doc: "In minutes from midnight.", name: "time")]),
        "GetWeeklyScheduleResponse": .init(doc: "An old weekly schedule."),
        "AtomicRequestTypeEnum": .init(doc: "What to do with a write. Others may come from a newer device."),
        "AtomicResponse": .init(
            doc: "Whether the thermostat did it.",
            fields: [
                "statusCode": .init(name: "status"),
                "attributeStatus": .init(doc: "For each attribute.", name: "attributes"),
                "timeout": .init(doc: "How long the thermostat waits for the write, in milliseconds."),
            ]),
        "AtomicAttributeStatusStruct": .init(
            doc: "What the thermostat says of one attribute.",
            fields: ["attributeID": .init(name: "attribute"), "statusCode": .init(name: "status")]),
    ]
}
