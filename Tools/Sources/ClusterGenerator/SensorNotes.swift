extension Generator {
    /// What measures, detects or warns. The concentrations are a family: see `families`.
    static let sensors = [
        ClusterNotes(
            source: "Switch",
            doc:
                "Switch (application cluster specification, section 1.13): a switch or a button. It tells what people do "
                + "with events.",
            features: [
                "kLatchingSwitch": "It stays where it is put.", "kMomentarySwitch": "It comes back, as a button does.",
                "kMomentarySwitchRelease": "It tells when it is released.",
                "kMomentarySwitchLongPress": "It tells a long press from a short one.",
                "kMomentarySwitchMultiPress": "It counts the presses that follow each other.",
                "kActionSwitch": "It only tells what was done in the end, for a sleepy button.",
            ],
            attributes: [
                "currentPosition": "From zero, which is where a button is when nobody presses it.",
                "multiPressMax": "How many presses in a row it can count.",
            ],
            events: [
                "SwitchLatched": "The switch was put in another position.", "InitialPress": "The button was pressed.",
                "LongPress": "The button has been held for a while.",
                "ShortRelease": "The button was released after a short press.",
                "LongRelease": "The button was released after a long press.",
                "MultiPressOngoing": .init(
                    "The button was pressed again.", fields: ["currentNumberOfPressesCounted": .init(name: "count")]),
                "MultiPressComplete": .init(
                    "The presses are over.",
                    fields: [
                        "totalNumberOfPressesCounted": .init(
                            doc: "Zero for more than ``multiPressMax``.", name: "count")
                    ]),
            ]),
        ClusterNotes(
            source: "AirQuality",
            doc: "Air Quality (application cluster specification, section 2.9): how good the air is, in a word.",
            features: [
                "kFair": "It can say fair.", "kModerate": "It can say moderate.", "kVeryPoor": "It can say very poor.",
                "kExtremelyPoor": "It can say extremely poor.",
            ],
            types: [
                "AirQualityEnum": .init(
                    doc: "How good the air is. Others may come from a newer device.", name: "Quality")
            ]),
        smokeCoAlarm,
        ClusterNotes(
            source: "BooleanStateConfiguration",
            doc: "Boolean State Configuration (application cluster specification, section 1.8): how a sensor with two "
                + "states, such as a leak detector, warns.",
            features: [
                "kVisual": "It can warn with a light.", "kAudible": "It can warn with a sound.",
                "kAlarmSuppress": "An alarm can be silenced until it ends.",
                "kSensitivityLevel": "Its sensitivity can be changed.", "kFaultEvents": "It tells when it is broken.",
            ],
            attributes: [
                "currentSensitivityLevel": "From zero, below ``supportedSensitivityLevels``.",
                "supportedSensitivityLevels": "How many levels there are.",
                "alarmsActive": "Those that warn now.", "alarmsSuppressed": "Those that were silenced.",
                "alarmsEnabled": "Those that warn when the sensor detects something.",
            ],
            types: [
                "AlarmModeBitmap": .init(doc: "How a sensor warns. Others may come from a newer device."),
                "SensorFaultBitmap": .init(
                    doc: "What is wrong with a sensor. Others may come from a newer device.", name: "Faults"),
            ],
            commands: [
                "SuppressAlarm": .init(
                    "Silences alarms that warn now.", fields: ["alarmsToSuppress": .init(name: "alarms")]),
                "EnableDisableAlarm": .init(
                    "Enables these alarms, and no other.", fields: ["alarmsToEnableDisable": .init(name: "alarms")]),
            ],
            events: [
                "AlarmsStateChanged": "An alarm went on or off, or was silenced.",
                "SensorFault": .init(
                    "The sensor broke or works again.", fields: ["sensorFault": .init(name: "faults")]),
            ]),
        ClusterNotes(
            source: "IlluminanceMeasurement",
            doc: "Illuminance Measurement (application cluster specification, section 2.2): how much light there is.",
            attributes: [
                "measuredValue": .init("`nil` when it is unknown.", type: "Illuminance"),
                "minMeasuredValue": .init("The lowest that the sensor can tell.", type: "Illuminance"),
                "maxMeasuredValue": .init("The highest that the sensor can tell.", type: "Illuminance"),
                "tolerance": "How far the `rawValue` of ``measuredValue`` can be from the truth, either way.",
            ],
            types: ["LightSensorTypeEnum": .init(doc: "How light is measured. Others may come from a newer device.")]),
        ClusterNotes(
            source: "PressureMeasurement",
            doc:
                "Pressure Measurement (application cluster specification, section 2.4): a pressure, such as that of the "
                + "air or of a pipe.",
            features: ["kExtended": "It has the scaled values, for what the others can't tell."],
            attributes: [
                "measuredValue": .init("`nil` when it is unknown.", type: "Pressure"),
                "minMeasuredValue": .init("The lowest that the sensor can tell.", type: "Pressure"),
                "maxMeasuredValue": .init("The highest that the sensor can tell.", type: "Pressure"),
                "tolerance": "How far ``measuredValue`` can be from the truth, either way, in tenths of a kilopascal.",
                "scaledValue": "The pressure in pascals, multiplied by 10 to the power of ``scale``.",
                "minScaledValue": "The lowest ``scaledValue``.", "maxScaledValue": "The highest ``scaledValue``.",
                "scaledTolerance": "How far ``scaledValue`` can be from the truth, either way.",
            ]),
        ClusterNotes(
            source: "FlowMeasurement",
            doc:
                "Flow Measurement (application cluster specification, section 2.5): how much water goes through a pipe.",
            attributes: [
                "measuredValue": .init("`nil` when it is unknown.", type: "Flow"),
                "minMeasuredValue": .init("The lowest that the sensor can tell.", type: "Flow"),
                "maxMeasuredValue": .init("The highest that the sensor can tell.", type: "Flow"),
                "tolerance": .init("How far ``measuredValue`` can be from the truth, either way.", type: "Flow"),
            ]),
        ClusterNotes(
            source: "SoilMeasurement",
            doc:
                "Soil Measurement (application cluster specification, section 2.15): how moist the soil is. Provisional in "
                + "Matter 1.6.1 itself, so it can still change.",
            attributes: [
                "soilMoistureMeasurementLimits": "What the sensor can tell, and how precisely.",
                "soilMoistureMeasuredValue": "In percent. `nil` when it is unknown.",
            ],
            types: [
                "MeasurementAccuracyStruct": .init(
                    doc: "What a sensor can tell, and how precisely. The unit depends on ``measurementType``.",
                    name: "MeasurementAccuracy",
                    fields: ["measured": .init(doc: "Whether it is measured, and not worked out.", name: "isMeasured")]),
                "MeasurementAccuracyRangeStruct": .init(
                    doc: "How precise a sensor is between two values.",
                    fields: [
                        "percentMax": .init(doc: "The largest error, as a part of the value."),
                        "fixedMax": .init(doc: "The largest error, in the unit of the value."),
                    ]),
                "MeasurementTypeEnum": .init(doc: "What is measured. Others may come from a newer device."),
            ]),
        ambientContextSensing,
    ]

    private static let smokeCoAlarm = ClusterNotes(
        source: "SmokeCoAlarm",
        doc:
            "Smoke CO Alarm (application cluster specification, section 2.11): a detector of smoke, of carbon monoxide or "
            + "of both.",
        features: ["kSmokeAlarm": "It detects smoke.", "kCOAlarm": "It detects carbon monoxide."],
        attributes: [
            "expressedState": "What its light and its sound say now: the most urgent of the states.",
            "interconnectSmokeAlarm": "What another detector of the home tells of smoke.",
            "interconnectCOAlarm": "What another detector of the home tells of carbon monoxide.",
            "contaminationState": "How dirty the sensor is.", "expiryDate": "When to replace the detector.",
            "unmounted": "Whether it was taken off its base.",
        ],
        types: [
            "AlarmStateEnum": .init(doc: "How serious it is. Others may come from a newer device."),
            "ContaminationStateEnum": .init(doc: "How dirty a sensor is. Others may come from a newer device."),
            "EndOfServiceEnum": .init(
                doc: "Whether a detector is too old. Others may come from a newer device.", name: "ServiceState"),
            "ExpressedStateEnum": .init(
                doc: "What a detector says with its light and its sound. Others may come from a newer device.",
                values: [
                    "kInterconnectSmoke": "Another detector of the home found smoke.",
                    "kInterconnectCO": "Another detector of the home found carbon monoxide.",
                ]),
            "MuteStateEnum": .init(doc: "Whether a detector was silenced. Others may come from a newer device."),
            "SensitivityEnum": .init(doc: "How little smoke is enough. Others may come from a newer device."),
        ],
        commands: ["SelfTestRequest": "Starts a test, with its noise."],
        events: [
            "SmokeAlarm": "There is smoke.", "COAlarm": "There is carbon monoxide.",
            "LowBattery": "The battery is low.",
            "HardwareFault": "The detector is broken.", "EndOfService": "The detector is too old.",
            "SelfTestComplete": "The test is over.", "AlarmMuted": "Somebody silenced the detector.",
            "MuteEnded": "The detector isn't silenced anymore.",
            "InterconnectSmokeAlarm": "Another detector of the home found smoke.",
            "InterconnectCOAlarm": "Another detector of the home found carbon monoxide.",
            "AllClear": "There is no alarm left.",
        ])

    private static let ambientContextSensing = ClusterNotes(
        source: "AmbientContextSensing",
        doc:
            "Ambient Context Sensing (application cluster specification, section 2.16): what goes on around a sensor, such "
            + "as people, objects or sounds. Provisional in Matter 1.6.1 itself, so it can still change.",
        features: [
            "kHumanActivity": "It detects what people do.", "kObjectCounting": "It counts objects.",
            "kObjectIdentification": "It recognizes objects.", "kSoundIdentification": "It recognizes sounds.",
            "kPredictedActivity": "It tells what it expects.", "kSensorFusion": "It uses several kinds of sensors.",
        ],
        attributes: [
            "ambientContextType": "What it detects now.", "ambientContextTypeSupported": "What it can detect.",
            "simultaneousDetectionLimit": "How many things it can detect at a time.",
            "holdTime": .init("How long it goes on telling what it doesn't detect anymore.", type: "WholeSeconds"),
            "predictedActivity": "What it expects.",
        ],
        types: [
            "AmbientContextTypeStruct": .init(
                doc: "Something that was detected.", name: "Context",
                fields: [
                    "ambientContextSensed": .init(doc: "What it is, in standard words.", name: "tags"),
                    "detectionConfidence": .init(doc: "How sure the sensor is, in percent.", name: "confidence"),
                ]),
            "HoldTimeLimitsStruct": .init(
                doc: "What ``holdTime`` can be.",
                fields: [
                    "holdTimeMin": .init(name: "minimum", type: "WholeSeconds"),
                    "holdTimeMax": .init(name: "maximum", type: "WholeSeconds"),
                    "holdTimeDefault": .init(name: "initial", type: "WholeSeconds"),
                ]),
            "ObjectCountConfigStruct": .init(
                doc: "What to count.",
                fields: ["objectCountThreshold": .init(doc: "How many are worth telling.")]),
            "PredictedActivityStruct": .init(
                doc: "Something that the sensor expects.", fields: ["confidence": .init(doc: "In percent.")]),
            "SemanticTagStruct": semanticTag,
        ],
        events: [
            "AmbientContextDetectStarted": "Something was detected.",
            "AmbientContextDetectEnded": .init(
                "Something isn't detected anymore.",
                fields: [
                    "eventStartTimePos": .init(
                        doc: "When it began, in milliseconds since 1970.", name: "startTime"),
                    "eventStartTimeSys": .init(
                        doc: "When it began, in milliseconds since the sensor started.", name: "startUptime"),
                ]),
        ])

    /// A word of a list that Matter keeps.
    static let semanticTag = TypeNote(
        doc: "A standard word (core specification, section 7.19.2.47).",
        fields: [
            "mfgCode": .init(doc: "The maker whose word it is. `nil` for one of Matter itself.", name: "vendorID"),
            "namespaceID": .init(doc: "The list that the word is in."),
        ])
}
