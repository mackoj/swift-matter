extension Generator {
    /// What opens and closes, but for the door lock.
    static let closures = [
        windowCovering, closureControl, closureDimension,
        ClusterNotes(
            source: "ValveConfigurationAndControl",
            doc:
                "Valve Configuration and Control (application cluster specification, section 4.6): a water valve, which "
                + "closes by itself if it is told to.",
            features: [
                "kTimeSync": "It knows the time, and tells when it will close.",
                "kLevel": "It can be open in part.",
            ],
            attributes: [
                "openDuration": "How long it opens this time. `nil` for until it is closed.",
                "defaultOpenDuration": "How long it opens when ``Open`` doesn't say. `nil` for until it is closed.",
                "autoCloseTime": "When it will close.",
                "remainingDuration": "What is left before it closes. It isn't reported each second.",
                "targetState": "`nil` when it isn't moving.", "currentLevel": "How open it is, in percent.",
                "targetLevel": "In percent.",
                "defaultOpenLevel": "How open it is when ``Open`` doesn't say, in percent.",
                "levelStep": "The levels go by this many percent, and 100 is always one of them.",
            ],
            types: [
                "ValveStateEnum": .init(
                    doc: "Whether a valve is open. Others may come from a newer device.", name: "State"),
                "ValveFaultBitmap": .init(
                    doc: "What is wrong with a valve. Others may come from a newer device.", name: "Faults"),
            ],
            commands: [
                "Open": .init(
                    "Opens the valve.",
                    fields: [
                        "openDuration": .init(
                            doc: "`nil` leaves it to ``defaultOpenDuration``, and `.some(nil)` is until it is closed.",
                            name: "duration"),
                        "targetLevel": .init(doc: "In percent.", name: "level"),
                    ]),
                "Close": "Closes the valve.",
            ],
            events: [
                "ValveStateChanged": .init(
                    "The valve opened, closed or moves.",
                    fields: [
                        "valveState": .init(name: "state"), "valveLevel": .init(doc: "In percent.", name: "level"),
                    ]),
                "ValveFault": .init("The valve broke or works again.", fields: ["valveFault": .init(name: "faults")]),
            ]),
    ]

    private static let windowCovering = ClusterNotes(
        source: "WindowCovering",
        doc:
            "Window Covering (application cluster specification, section 5.3): blinds, curtains and shutters. 0 % is fully "
            + "open and 100 % fully closed.",
        features: [
            "kLift": "It goes up and down, or sideways.", "kTilt": "Its slats turn.",
            "kPositionAwareLift": "It knows how closed it is.",
            "kAbsolutePosition": "It knows its positions in centimetres.",
            "kPositionAwareTilt": "It knows how far its slats are turned.",
        ],
        attributes: [
            "currentPositionLiftPercentage": "In percent. ``currentPositionLiftPercent100ths`` is finer.",
            "currentPositionTiltPercentage": "In percent. ``currentPositionTiltPercent100ths`` is finer.",
            "targetPositionLiftPercent100ths": "Where it goes.",
            "targetPositionTiltPercent100ths": "Where its slats go.",
            "currentPositionLiftPercent100ths": "How closed it is. `nil` when it is unknown.",
            "currentPositionTiltPercent100ths": "How closed its slats are. `nil` when it is unknown.",
            "operationalStatus": "What moves now.", "numberOfActuationsLift": "How many times it moved.",
            "numberOfActuationsTilt": "How many times its slats moved.",
        ],
        types: [
            "Type": .init(doc: "What it looks like. Others may come from a newer device."),
            "EndProductType": .init(doc: "What it looks like, in detail. Others may come from a newer device."),
            "ConfigStatus": .init(
                doc: "How it is set up. Others may come from a newer device.",
                values: ["kOnlineReserved": .init("Not used anymore.")]),
            "Mode": .init(doc: "How it works. Others may come from a newer device."),
            "OperationalStatus": .init(
                doc: "What moves. Each part has two bits: 0 when it is still, 1 when it opens and 2 when it closes.",
                values: [
                    "kGlobal": "The bits of the whole.", "kLift": "The bits of the lift.",
                    "kTilt": "The bits of the slats.",
                ]),
            "SafetyStatus": .init(
                doc: "What keeps it from moving as it should. Others may come from a newer device.",
                values: ["kRemoteLockout": "It doesn't take commands."]),
        ],
        commands: [
            "UpOrOpen": "Opens it.", "DownOrClose": "Closes it.", "StopMotion": "Stops it where it is.",
            "GoToLiftValue": .init("Goes to a position.", fields: ["liftValue": .init(doc: "In centimetres.")]),
            "GoToLiftPercentage": .init(
                "Goes to a position: `.percent(0)` is open.",
                fields: ["liftPercent100thsValue": .init(name: "position", isUnlabeled: true)]),
            "GoToTiltValue": .init("Turns the slats.", fields: ["tiltValue": .init(doc: "In tenths of a degree.")]),
            "GoToTiltPercentage": .init(
                "Turns the slats: `.percent(0)` is open.",
                fields: ["tiltPercent100thsValue": .init(name: "position", isUnlabeled: true)]),
        ])

    private static let latchModes = TypeNote(
        doc: "What can be done from afar. Others may come from a newer device.",
        values: ["kRemoteLatching": "Latching it.", "kRemoteUnlatching": "Unlatching it."])
    private static let speed = TypeNote(doc: "How fast it moves. Others may come from a newer device.", name: "Speed")

    private static let closureControl = ClusterNotes(
        source: "ClosureControl",
        doc:
            "Closure Control (application cluster specification, section 5.4): a door, a gate, a window or a cover that "
            + "moves. ``ClosureDimension`` is for how each part of it moves.",
        features: [
            "kPositioning": "It knows its position.", "kMotionLatching": "It can be latched.",
            "kInstantaneous": "It moves at once, without positions in between.", "kSpeed": "Its speed can be chosen.",
            "kVentilation": "It has a position for air.", "kPedestrian": "It has a position for people.",
            "kCalibration": "It can learn its positions.",
            "kProtection": "It can protect itself, such as from the wind.",
            "kManuallyOperable": "It can be moved by hand.",
        ],
        attributes: [
            "countdownTime": "What is left of the move. `nil` when it doesn't know.",
            "overallCurrentState": "Where it is. `nil` when it doesn't know.",
            "overallTargetState": "Where it goes. `nil` when it doesn't know.",
            "latchControlModes": "Whether it can be latched and unlatched from afar.",
        ],
        types: [
            "ClosureErrorEnum": .init(doc: "What is wrong. Others may come from a newer device.", name: "ErrorCode"),
            "CurrentPositionEnum": .init(
                doc: "Where it is. Others may come from a newer device.",
                values: ["kOpenedAtSignature": "Where its owner likes it."]),
            "TargetPositionEnum": .init(
                doc: "Where it can go. Others may come from a newer device.",
                values: ["kMoveToSignaturePosition": "Where its owner likes it."]),
            "MainStateEnum": .init(
                doc: "What it is doing. Others may come from a newer device.",
                values: [
                    "kProtected": "It protects itself, and doesn't take commands.",
                    "kDisengaged": "It was set free, to be moved by hand.",
                ]),
            "OverallCurrentStateStruct": .init(
                doc: "Where it is.",
                fields: [
                    "latch": .init(doc: "Whether it is latched."),
                    "secureState": .init(
                        doc: "Whether nobody can come in: closed, and latched if it can be.", name: "isSecure"),
                ]),
            "OverallTargetStateStruct": .init(
                doc: "Where it goes.", fields: ["latch": .init(doc: "Whether it will be latched.")]),
            "LatchControlModesBitmap": latchModes, "ThreeLevelAutoEnum": speed,
        ],
        fields: ["latch": .init(doc: "Whether to latch it at the end.")],
        commands: [
            "Stop": "Stops it where it is.", "MoveTo": "Moves it. `nil` leaves something as it is.",
            "Calibrate": "Makes it learn its positions.",
            "GroupedMoveTo": "Moves the closures of a group. One can do less than ``MoveTo`` if it isn't safe.",
        ],
        events: [
            "OperationalError": .init("Something went wrong.", fields: ["errorState": .init(name: "errors")]),
            "MovementCompleted": "It is where it was told to go.",
            "EngageStateChanged": .init(
                "It was set free by hand, or takes commands again.", fields: ["engageValue": .init(name: "isEngaged")]),
            "SecureStateChanged": .init(
                "It became secure, or isn't anymore.", fields: ["secureValue": .init(name: "isSecure")]),
        ])

    private static let closureDimension = ClusterNotes(
        source: "ClosureDimension",
        doc:
            "Closure Dimension (application cluster specification, section 5.5): one way in which a closure moves, such as "
            + "its height or the angle of its slats. 0 % is fully open and 100 % fully closed for most, but slats can be closed "
            + "at both ends and open at 50 %.",
        features: [
            "kPositioning": "It knows its position.", "kMotionLatching": "It can be latched.",
            "kUnit": "Its positions have a unit.", "kLimitation": "It can be kept from some positions.",
            "kSpeed": "Its speed can be chosen.", "kTranslation": "It slides.", "kRotation": "It turns.",
            "kModulation": "It lets more or less through.",
        ],
        attributes: [
            "currentState": "Where it is. `nil` when it doesn't know.",
            "targetState": "Where it goes. `nil` when it doesn't know.",
            "resolution": "The smallest change of position.", "stepValue": "What ``Step`` moves it by.",
            "unitRange": "What 0 and 100 % are, in ``unit``.", "limitRange": "Where it can go now.",
            "overflow": "Where it sticks out when it turns.",
            "latchControlModes": "Whether it can be latched and unlatched from afar.",
        ],
        types: [
            "ClosureUnitEnum": .init(
                doc: "A unit of position. Others may come from a newer device.", name: "PositionUnit"),
            "ModulationTypeEnum": .init(doc: "What it lets more or less through. Others may come from a newer device."),
            "OverflowEnum": .init(doc: "Where it sticks out when it turns. Others may come from a newer device."),
            "RotationAxisEnum": .init(doc: "What it turns around. Others may come from a newer device."),
            "StepDirectionEnum": .init(
                doc: "Which way to go. Others may come from a newer device.",
                values: ["kDecrease": "Toward 0 %.", "kIncrease": "Toward 100 %."]),
            "TranslationDirectionEnum": .init(doc: "Which way it slides. Others may come from a newer device."),
            "DimensionStateStruct": .init(
                doc: "Where it is, or where it goes.",
                fields: ["latch": .init(doc: "Whether it is latched.")]),
            "RangePercent100thsStruct": .init(doc: "Two positions, and all between them.", name: "PositionRange"),
            "UnitRangeStruct": .init(doc: "Two positions with a unit."),
            "LatchControlModesBitmap": latchModes, "ThreeLevelAutoEnum": speed,
        ],
        fields: ["latch": .init(doc: "Whether to latch it at the end.")],
        commands: [
            "SetTarget": "Moves it. `nil` leaves something as it is.", "Step": "Moves it by steps of ``stepValue``.",
            "GroupedSetTarget": "Moves the closures of a group. One can do less than ``SetTarget`` if it isn't safe.",
            "GroupedStep": "Moves the closures of a group by steps. One can do less than ``Step`` if it isn't safe.",
        ])
}
