extension Generator {
    /// What feeds a node, and how it saves it.
    static let power = [powerSource, powerSourceConfiguration, icdManagement]

    private static let powerSourceConfiguration = ClusterNotes(
        source: "PowerSourceConfiguration",
        doc: "Power Source Configuration (core specification, section 11.6): which endpoints have a ``PowerSource``. "
            + "Deprecated: newer nodes only say it in their list of endpoints.",
        attributes: ["sources": "The endpoints, from the first used to the last."])

    private static let chargeFaults: [String: ValueNote] = [
        "kAmbientTooHot": "It is too hot around.", "kAmbientTooCold": "It is too cold around.",
        "kSafetyTimeout": "It took too long.",
    ]

    /// A name can't start with a digit.
    private static let batterySizes: [String: ValueNote] = {
        let numbers = [
            10180, 10280, 10440, 14250, 14430, 14500, 14650, 15270, 16340, 17500, 17670, 18350, 18500, 18650, 19670,
            25500, 26650, 32600, 523, 531,
        ]
        var notes: [String: ValueNote] = [
            "k12AA": .init("½ AA.", name: "halfAA"), "k4SR44": .init("4SR44.", name: "size4SR44"),
            "k2CR5": .init("2CR5.", name: "size2CR5"), "k4v5": .init("4.5 V.", name: "volts4_5"),
            "k6v0": .init("6 V.", name: "volts6"), "k9v0": .init("9 V.", name: "volts9"),
            "k15v0": .init("15 V.", name: "volts15"), "k22v5": .init("22.5 V.", name: "volts22_5"),
            "k30v0": .init("30 V.", name: "volts30"), "k45v0": .init("45 V.", name: "volts45"),
            "k67v5": .init("67.5 V.", name: "volts67_5"),
        ]
        for number in numbers { notes["k\(number)"] = .init(name: "size\(number)") }
        return notes
    }()

    private static let powerSource = ClusterNotes(
        source: "PowerSource",
        doc:
            "Power Source (core specification, section 11.7): what feeds the node: a battery, or a wire. The attributes "
            + "that start with `bat` are for a battery.",
        features: [
            "kWired": "It is a wire.", "kBattery": "It is a battery.", "kRechargeable": "The battery can be charged.",
            "kReplaceable": "The battery can be changed.",
        ],
        attributes: [
            "status": "Whether it feeds the node.", "order": "The rank among the sources of the node: 0 is used first.",
            "description": "The words of the maker, such as `DC Power`.",
            "wiredAssessedInputVoltage": .init("What was measured.", type: "SupplyVoltage"),
            "wiredAssessedInputFrequency": "What was measured, in hertz.",
            "wiredAssessedCurrent": .init("What was measured.", type: "SupplyCurrent"),
            "wiredNominalVoltage": .init("What it is made for.", type: "SupplyVoltage"),
            "wiredMaximumCurrent": .init("The most it gives.", type: "SupplyCurrent"),
            "wiredPresent": "Whether the wire is plugged in.", "batVoltage": .init(type: "SupplyVoltage"),
            "batPercentRemaining": "Halves of a percent: 200 is full.",
            "batTimeRemaining": .init(type: "ElapsedSeconds"),
            "batChargeLevel": "Whether to do something about the battery.",
            "batReplacementNeeded": "Whether the battery is worn out.",
            "batReplacementDescription": "The words of the maker, such as `CR2032`.",
            "batANSIDesignation": "The size, as ANSI names it.", "batIECDesignation": "The size, as the IEC names it.",
            "batCapacity": .init(type: "BatteryCapacity"), "batQuantity": "How many batteries it takes.",
            "batTimeToFullCharge": .init(type: "ElapsedSeconds"),
            "batFunctionalWhileCharging": "Whether the node works while it charges.",
            "batChargingCurrent": .init(type: "SupplyCurrent"),
            "endpointList": "The endpoints that it feeds. Empty for the whole node.",
        ],
        types: [
            "PowerSourceStatusEnum": .init(
                doc: "Whether a source feeds the node. Others may come from a newer device.", name: "Status",
                values: ["kStandby": "It can take over."]),
            "WiredCurrentTypeEnum": .init(doc: "Alternating or direct. Others may come from a newer device."),
            "WiredFaultEnum": .init(doc: "What is wrong with a wire. Others may come from a newer device."),
            "BatFaultEnum": .init(
                doc: "What is wrong with a battery. Others may come from a newer device.",
                values: ["kOverTemp": "It is too hot.", "kUnderTemp": "It is too cold."]),
            "BatChargeFaultEnum": .init(
                doc: "Why a battery can't charge. Others may come from a newer device.", values: chargeFaults),
            "BatChargeLevelEnum": .init(
                doc: "Whether to do something about a battery. Others may come from a newer device.",
                values: ["kWarning": "Charge it or change it soon.", "kCritical": "Charge it or change it now."]),
            "BatReplaceabilityEnum": .init(
                doc: "Who can change a battery. Others may come from a newer device.",
                values: [
                    "kNotReplaceable": .init("Nobody.", name: "no"), "kUserReplaceable": .init(name: "byUser"),
                    "kFactoryReplaceable": .init(name: "byFactory"),
                ]),
            "BatCommonDesignationEnum": .init(
                doc: "A size of battery. Others may come from a newer device.", values: batterySizes),
            "BatApprovedChemistryEnum": .init(
                doc: "What a battery is made of. Others may come from a newer device."),
            "BatChargeStateEnum": .init(
                doc: "Whether a battery charges. Others may come from a newer device.",
                values: [
                    "kIsCharging": .init(name: "charging"), "kIsAtFullCharge": .init(name: "full"),
                    "kIsNotCharging": .init(name: "notCharging"),
                ]),
        ],
        events: [
            "WiredFaultChange": "Something went wrong with the wire, or is right again.",
            "BatFaultChange": "Something went wrong with the battery, or is right again.",
            "BatChargeFaultChange": "Something went wrong with the charge, or is right again.",
        ])

    private static let icdManagement = ClusterNotes(
        source: "IcdManagement",
        doc:
            "ICD Management (core specification, section 9.16): a node that sleeps to save its battery, and who it tells "
            + "when it wakes.",
        features: [
            "kCheckInProtocolSupport": "The node tells its clients when it wakes.",
            "kUserActiveModeTrigger": "Someone can wake the node by hand.",
            "kLongIdleTimeSupport": "The node can sleep for long: more than 15 seconds.",
            "kDynamicSitLitSupport": "The node goes from short sleeps to long ones by itself.",
        ],
        attributes: [
            "idleModeDuration": .init("The longest sleep.", type: "ElapsedSeconds"),
            "activeModeDuration": "The shortest time awake, in milliseconds.",
            "activeModeThreshold": "How long a message keeps the node awake, in milliseconds.",
            "registeredClients": "The clients of this fabric that the node tells when it wakes.",
            "ICDCounter": "The counter of the messages that say the node woke.",
            "clientsSupportedPerFabric": "How many clients of a fabric there is room for.",
            "userActiveModeTriggerHint": "What to do to wake the node.",
            "userActiveModeTriggerInstruction": "The words that go with the hint.",
            "operatingMode": "Whether the node sleeps for long.",
            "maximumCheckInBackOff": .init(
                "The longest time between two tries to tell a client.", type: "ElapsedSeconds"),
        ],
        types: [
            "ClientTypeEnum": .init(
                doc: "How long a client is there. Others may come from a newer device.",
                values: ["kPermanent": "Such as a hub.", "kEphemeral": "Such as a phone."]),
            "OperatingModeEnum": .init(
                doc: "How long a node sleeps. Others may come from a newer device.",
                values: [
                    "kSIT": .init("15 seconds at most.", name: "shortIdleTime"), "kLIT": .init(name: "longIdleTime"),
                ]),
            "UserActiveModeTriggerBitmap": .init(
                doc: "What to do to wake a node. Others may come from a newer device.",
                values: [
                    "kPowerCycle": "Turn it off, then on.", "kSettingsMenu": "Look in its settings.",
                    "kCustomInstruction": "Follow ``IcdManagement/userActiveModeTriggerInstruction``.",
                    "kDeviceManual": "Look in its manual.", "kActuateSensor": "Trigger its sensor.",
                    "kActuateSensorSeconds": "Trigger its sensor for the seconds of the instruction.",
                    "kActuateSensorTimes": "Trigger its sensor as many times as the instruction says.",
                    "kActuateSensorLightsBlink": "Trigger its sensor until a light blinks.",
                    "kResetButton": "Press its reset button.",
                    "kResetButtonLightsBlink": "Press its reset button until a light blinks.",
                    "kResetButtonSeconds": "Press its reset button for the seconds of the instruction.",
                    "kResetButtonTimes": "Press its reset button as many times as the instruction says.",
                    "kSetupButton": "Press its setup button.",
                    "kSetupButtonSeconds": "Press its setup button for the seconds of the instruction.",
                    "kSetupButtonLightsBlink": "Press its setup button until a light blinks.",
                    "kSetupButtonTimes": "Press its setup button as many times as the instruction says.",
                    "kAppDefinedButton": "Press the button that its maker chose.",
                ]),
            "MonitoringRegistrationStruct": .init(
                doc: "A client that the node tells when it wakes.",
                fields: [
                    "checkInNodeID": .init(doc: "Who to tell."),
                    "monitoredSubject": .init(
                        doc: "Who has to be subscribed for the node to say nothing: a node or a tag.", type: "NodeID"),
                ]),
            "RegisterClientResponse": .init(
                doc: "What the client needs to recognize the node.",
                fields: ["ICDCounter": .init(doc: "The number that the next message goes on from.")]),
            "StayActiveResponse": .init(
                doc: "How long the node stays awake.",
                fields: ["promisedActiveDuration": .init(doc: "In milliseconds.")]),
        ],
        fields: [
            "checkInNodeID": .init(doc: "Who the node tells."),
            "verificationKey": .init(doc: "The key given before, for who doesn't administer the node."),
        ],
        commands: [
            "RegisterClient": .init(
                "Asks the node to tell a client when it wakes.",
                fields: [
                    "monitoredSubject": .init(
                        doc: "Who has to be subscribed for the node to say nothing: a node or a tag.", type: "NodeID"),
                    "key": .init(doc: "What the messages are sealed with: 16 random bytes."),
                ]),
            "UnregisterClient": "Asks the node to tell a client no more.",
            "StayActiveRequest": .init(
                "Asks the node to stay awake.", fields: ["stayActiveDuration": .init(doc: "In milliseconds.")]),
        ])
}
