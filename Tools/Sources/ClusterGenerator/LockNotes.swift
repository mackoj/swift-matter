extension Generator {
    static let doorLock = ClusterNotes(
        source: "DoorLock",
        doc: "Door Lock (application cluster specification, section 5.2): a lock, who can open it and when.",
        features: [
            "kPINCredential": .init("It takes codes typed on a keypad.", name: "pinCredentials"),
            "kRFIDCredential": .init("It takes badges.", name: "rfidCredentials"),
            "kFingerCredentials": "It takes fingerprints or finger veins.",
            "kWeekDayAccessSchedules": "A user can be let in on some days of the week only.",
            "kDoorPositionSensor": "It knows whether the door is open.", "kFaceCredentials": "It recognizes faces.",
            "kCredentialsOverTheAirAccess": "A command can carry a code.",
            "kUser": "It has users, with their credentials.",
            "kYearDayAccessSchedules": "A user can be let in between two dates only.",
            "kHolidaySchedules": "It can work otherwise between two dates.",
            "kUnbolt": "It can be unlocked without pulling the latch: see ``UnboltDoor``.",
            "kAliroProvisioning": "It can be opened with a phone, as Aliro defines it.",
            "kAliroBLEUWB": "Aliro works from some distance.",
        ],
        attributes: [
            "lockState": "`nil` when it doesn't know.", "actuatorEnabled": "Whether the lock can move.",
            "doorState": "Whether the door is open. `nil` when something is broken.",
            "doorOpenEvents": "How many times the door was opened.",
            "doorClosedEvents": "How many times the door was closed.",
            "openPeriod": "How long the door has been open, in minutes.",
            "language": "Two letters, such as `fr`.",
            "autoRelockTime": .init("How long it stays unlocked. Zero for until it is locked.", type: "ElapsedSeconds"),
            "soundVolume": "0 is silent, 1 low, 2 high and 3 medium.",
            "LEDSettings": "0 never uses its light, 1 only when a code is refused, and 2 always.",
            "supportedOperatingModes": .init(
                "The modes that the lock does *not* have. Matter counts them that way round, and calls them supported.",
                name: "unsupportedOperatingModes"),
            "enableOneTouchLocking": "Whether one touch locks it.",
            "enablePrivacyModeButton": "Whether a button inside keeps everyone else out.",
            "localProgrammingFeatures": "What can be changed on the lock itself.",
            "wrongCodeEntryLimit": "How many wrong codes it takes before it refuses them all.",
            "userCodeTemporaryDisableTime": "How long it then refuses them, in seconds.",
            "sendPINOverTheAir": "Whether ``GetCredentialStatus`` gives the codes.",
            "requirePINforRemoteOperation": .init(
                "Whether a command needs a code, such as ``UnlockDoor``.", name: "requiresPINForRemoteOperation"),
            "expiringUserTimeout": "How long an expiring user can come in after the first time, in minutes.",
            "credentialRulesSupport": "How many credentials it can ask for at once.",
        ],
        types: lockTypes,
        fields: [
            "PINCode": .init(
                doc: "The digits of the code in ASCII, if the lock needs one: `OctetString(Array(\"1234\".utf8))`."),
            "localStartTime": .init(doc: "On the lock's own clock."),
            "localEndTime": .init(doc: "On the lock's own clock."),
        ],
        commands: lockCommands,
        events: [
            "DoorLockAlarm": "Something is wrong with the lock, or somebody tries to come in.",
            "DoorStateChange": "The door was opened or closed.",
            "LockOperation": .init("Somebody or something used the lock.", fields: who),
            "LockOperationError": .init("The lock refused somebody.", fields: who),
            "LockUserChange": .init(
                "The users of the lock, their credentials or their schedules changed.",
                fields: who.merging(["dataIndex": .init(doc: "The number of what changed.")]) { ours, _ in ours }),
        ])

    /// An event tells who did it with the same words.
    private static let who: [String: FieldNote] = [
        "userIndex": .init(doc: "`nil` for nobody known."),
        "sourceNode": .init(doc: "The controller that asked for it, if one did."),
        // The fabric of that controller, and not the one that the event is for.
        "fabricIndex": .init(doc: "The fabric of ``sourceNode``."),
    ]

    private static let lockTypes: [String: TypeNote] = [
        "DlLockState": .init(
            doc: "What the lock does. Others may come from a newer device.", name: "LockState",
            values: ["kUnlatched": "Unlocked, with the latch pulled: a push opens the door."]),
        "DlLockType": .init(doc: "What the lock looks like. Others may come from a newer device.", name: "LockType"),
        "DlStatus": .init(
            doc: "Whether the lock did it. Others may come from a newer device.", name: "Status",
            values: ["kDuplicate": "Another user has this credential.", "kOccupied": "The place is taken."]),
        "DoorStateEnum": .init(
            doc: "What the door does. Others may come from a newer device.",
            values: [
                "kDoorOpen": .init(name: "open"), "kDoorClosed": .init(name: "closed"),
                "kDoorJammed": .init(name: "jammed"),
                "kDoorForcedOpen": .init(name: "forcedOpen"), "kDoorUnspecifiedError": .init(name: "unspecifiedError"),
                "kDoorAjar": .init("It has been open for too long.", name: "ajar"),
            ]),
        "AlarmCodeEnum": .init(
            doc: "What is wrong. Others may come from a newer device.",
            values: [
                "kForcedUser": "A user was made to open the door: see ``UserType/forcedUser``.",
                "kFrontEsceutcheonRemoved": .init(name: "frontEscutcheonRemoved"),
            ]),
        "OperatingModeEnum": .init(
            doc: "How the lock works. Others may come from a newer device.",
            values: [
                "kVacation": "Only commands open it, not its keypad.", "kPrivacy": "Nothing opens it from the outside.",
                "kNoRemoteLockUnlock": "Commands don't open it.", "kPassage": "It stays open.",
            ]),
        "DlSupportedOperatingModes": .init(
            doc: "Some modes that the lock does not have. Others may come from a newer device.",
            name: "UnsupportedOperatingModes"),
        "DlCredentialRuleMask": .init(
            doc: "How many credentials a user can need. Others may come from a newer device.", name: "CredentialRules"),
        "DlDefaultConfigurationRegister": .init(
            doc: "What the lock did when it was new. Others may come from a newer device.", name: "DefaultConfiguration"
        ),
        "DlLocalProgrammingFeatures": .init(
            doc: "What can be changed on the lock itself. Others may come from a newer device.",
            name: "LocalProgramming"),
        "DaysMaskMap": .init(doc: "Some days of the week.", name: "Days"),
        "CredentialRuleEnum": .init(
            doc: "How many credentials a user needs at once. Others may come from a newer device.",
            values: ["kDual": "Two.", "kTri": "Three."]),
        "CredentialTypeEnum": .init(
            doc: "What a user opens the lock with. Others may come from a newer device.",
            values: ["kProgrammingPIN": "The code that changes the lock itself."]),
        "CredentialStruct": .init(
            doc: "A credential of the lock.",
            fields: [
                "credentialType": .init(name: "type"),
                "credentialIndex": .init(doc: "From 1, among those of the same type.", name: "index"),
            ]),
        "DataOperationTypeEnum": .init(doc: "What to do with it. Others may come from a newer device."),
        "LockDataTypeEnum": .init(doc: "What changed. Others may come from a newer device."),
        "LockOperationTypeEnum": .init(doc: "What was done. Others may come from a newer device."),
        "OperationErrorEnum": .init(doc: "Why the lock refused. Others may come from a newer device."),
        "OperationSourceEnum": .init(
            doc: "What it was done with. Others may come from a newer device.",
            values: ["kAuto": "The lock did it by itself.", "kRemote": "A command."]),
        "UserStatusEnum": .init(
            doc: "Whether the place of a user is taken. Others may come from a newer device.",
            values: ["kOccupiedDisabled": "The user can't come in for now."]),
        "UserTypeEnum": .init(
            doc: "When a user can come in. Others may come from a newer device.",
            values: [
                "kUnrestrictedUser": "At any time.", "kProgrammingUser": "Who can change the lock itself.",
                "kNonAccessUser": "Never: it only tells that somebody is there.",
                "kForcedUser": "At any time, with a silent alarm: for who is made to open the door.",
                "kDisposableUser": "Once.", "kExpiringUser": "For a while after the first time.",
            ]),
        "GetUserResponse": .init(
            doc: "A user of the lock.",
            fields: [
                "userStatus": .init(doc: "`nil` for a free place, as everything else."),
                "nextUserIndex": .init(doc: "The next place that is taken."),
            ]),
        "SetCredentialResponse": .init(
            doc: "Whether the credential was stored.",
            fields: [
                "userIndex": .init(doc: "The user that was made for it, if one was."),
                "nextCredentialIndex": .init(doc: "The next free place."),
            ]),
        "GetCredentialStatusResponse": .init(
            doc: "What is at a place for a credential.",
            fields: ["nextCredentialIndex": .init(doc: "The next place that is taken.")]),
        "GetWeekDayScheduleResponse": .init(doc: "A schedule of the week."),
        "GetYearDayScheduleResponse": .init(doc: "A schedule between two dates."),
        "GetHolidayScheduleResponse": .init(doc: "How the lock works between two dates."),
    ]

    private static let lockCommands: [String: CommandNote] = [
        "LockDoor": "Locks the door.", "UnlockDoor": "Unlocks the door, and pulls the latch if the lock does so.",
        "UnboltDoor": "Unlocks the door without pulling the latch.",
        "UnlockWithTimeout": .init(
            "Unlocks the door for a while.",
            fields: ["timeout": .init(doc: "Then it locks itself again.", type: "WholeSeconds")]),
        "SetWeekDaySchedule": "Lets a user in on some days of the week, from an hour to another.",
        "GetWeekDaySchedule": "Asks for a schedule of the week.",
        "ClearWeekDaySchedule": .init(
            "Removes a schedule of the week.", fields: ["weekDayIndex": .init(doc: "0xfe for all those of the user.")]),
        "SetYearDaySchedule": "Lets a user in between two dates.",
        "GetYearDaySchedule": "Asks for a schedule between dates.",
        "ClearYearDaySchedule": .init(
            "Removes a schedule between dates.", fields: ["yearDayIndex": .init(doc: "0xfe for all those of the user.")]
        ),
        "SetHolidaySchedule": "Makes the lock work in another way between two dates.",
        "GetHolidaySchedule": "Asks how the lock works between two dates.",
        "ClearHolidaySchedule": .init(
            "Forgets how the lock works between two dates.", fields: ["holidayIndex": .init(doc: "0xfe for all.")]),
        "SetUser": .init(
            "Adds or changes a user.",
            fields: [
                "userIndex": .init(doc: "From 1."), "userName": .init(doc: "10 bytes at most."),
                "userUniqueID": .init(doc: "A number of yours."), "userStatus": .init(doc: "`nil` for enabled."),
                "userType": .init(doc: "`nil` for unrestricted."),
                "credentialRule": .init(doc: "`nil` for one credential."),
            ]),
        "GetUser": "Asks for a user.",
        "ClearUser": .init(
            "Removes a user, with their credentials and schedules.",
            fields: ["userIndex": .init(doc: "0xfffe for all.")]),
        "SetCredential": .init(
            "Adds or changes a credential. Without a user, the lock makes one for it.",
            fields: [
                "credentialData": .init(doc: "Such as the digits of a code in ASCII."),
                "userIndex": .init(doc: "`nil` for a new user."),
            ]),
        "GetCredentialStatus": "Asks what is at a place for a credential.",
        "ClearCredential": .init("Removes a credential.", fields: ["credential": .init(doc: "`nil` for all.")]),
        "SetAliroReaderConfig": "Gives the lock its keys for Aliro.",
        "ClearAliroReaderConfig": "Removes the lock's keys for Aliro, which then stops working.",
    ]
}
