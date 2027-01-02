extension Generator {
    /// How a node shows things to its owner, and what it knows of the time.
    static let settings = [
        ClusterNotes(
            source: "LocalizationConfiguration",
            doc: "Localization Configuration (core specification, section 11.3): the language of the node.",
            attributes: [
                "activeLocale": "Such as `fr-FR`.", "supportedLocales": "Those that ``activeLocale`` takes.",
            ]),
        ClusterNotes(
            source: "TimeFormatLocalization",
            doc: "Time Format Localization (core specification, section 11.4): how the node writes times and dates.",
            features: ["kCalendarFormat": "The calendar can be chosen."],
            attributes: [
                "hourFormat": "Whether hours go to 12 or to 24.", "activeCalendarType": "The calendar of its dates.",
                "supportedCalendarTypes": "Those that ``activeCalendarType`` takes.",
            ],
            types: [
                "HourFormatEnum": .init(
                    doc: "Whether hours go to 12 or to 24. Others may come from a newer device.",
                    values: [
                        "k12hr": .init(name: "twelveHours"), "k24hr": .init(name: "twentyFourHours"),
                        "kUseActiveLocale": "As people do where the language is spoken.",
                    ]),
                "CalendarTypeEnum": .init(
                    doc: "A calendar. Others may come from a newer device.", name: "Calendar",
                    values: ["kUseActiveLocale": "As people do where the language is spoken."]),
            ]),
        ClusterNotes(
            source: "UnitLocalization",
            doc: "Unit Localization (core specification, section 11.5): the units that the node shows.",
            features: ["kTemperatureUnit": "The unit of temperatures can be chosen."],
            attributes: [
                "temperatureUnit": "The unit that the node shows. What it sends is in degrees Celsius whatever it is.",
                "supportedTemperatureUnits": "Those that ``temperatureUnit`` takes.",
            ],
            types: [
                "TempUnitEnum": .init(
                    doc: "A unit of temperature. Others may come from a newer device.", name: "TemperatureUnit")
            ]),
        timeSynchronization,
    ]

    private static let timeSynchronization = ClusterNotes(
        source: "TimeSynchronization",
        doc: "Time Synchronization (core specification, section 11.17): the clock of the node.",
        features: [
            "kTimeZone": "The node knows the local time.", "kNTPClient": "The node can ask a server of the internet.",
            "kNTPServer": "The node gives the time to others, as such a server does.",
            "kTimeSyncClient": "The node can ask another node.",
        ],
        attributes: [
            "UTCTime": "`nil` when the node doesn't know the time.", "granularity": "How precise the clock is.",
            "timeSource": "Where the time came from.", "trustedTimeSource": "The node to ask for the time.",
            "defaultNTP": "The server to ask: a name or an address.",
            "timeZone": "The offset in use, then the one that follows it if it is known.",
            "DSTOffset": "The daylight saving times to come.",
            "localTime": "``utcTime`` moved by both offsets. Its `date` is thus not a moment, but what a clock shows.",
            "timeZoneDatabase": "Whether the node knows the time zones by name.",
            "NTPServerAvailable": "Whether the node gives the time to others now.",
            "supportsDNSResolve": "Whether ``defaultNTP`` can be a name.",
        ],
        types: [
            "GranularityEnum": .init(doc: "How precise a clock is. Others may come from a newer device."),
            "TimeSourceEnum": .init(
                doc: "Where a time came from. Others may come from a newer device.",
                values: [
                    "kAdmin": "A controller.", "kNodeTimeCluster": "Another node.",
                    "kPTP": "The Precision Time Protocol.", "kGNSS": "Satellites.",
                ]),
            "TimeZoneDatabaseEnum": .init(
                doc: "Which time zones a node knows by name. Others may come from a newer device."),
            "TimeZoneStruct": .init(
                doc: "An offset from UTC, without daylight saving.",
                fields: [
                    "offset": .init(doc: "In seconds."),
                    "validAt": .init(doc: "When it starts. Zero for the first of a list."),
                    "name": .init(doc: "Such as `Europe/Paris`."),
                ]),
            "DSTOffsetStruct": .init(
                doc: "A period with daylight saving.",
                fields: [
                    "offset": .init(doc: "What it adds, in seconds."),
                    "validUntil": .init(doc: "`nil` for a period without an end."),
                ]),
            "TrustedTimeSourceStruct": .init(doc: "A node to ask for the time."),
            "FabricScopedTrustedTimeSourceStruct": .init(
                doc: "A node of this fabric to ask for the time.", name: "TimeSourceNode"),
            "SetTimeZoneResponse": .init(
                doc: "What the node needs next.",
                fields: ["DSTOffsetRequired": .init(doc: "Whether ``SetDSTOffset`` has to follow.")]),
        ],
        commands: [
            "SetUTCTime": "Gives the time. The node refuses it when it has a better one.",
            "SetTrustedTimeSource": .init(
                "Says which node to ask for the time.", fields: ["trustedTimeSource": .init(doc: "`nil` for none.")]),
            "SetTimeZone":
                "Gives the offset of the place. The response says whether ``SetDSTOffset`` has to follow.",
            "SetDSTOffset": "Gives the daylight saving times to come.",
            "SetDefaultNTP": .init(
                "Says which server to ask for the time.",
                fields: ["defaultNTP": .init(doc: "A name or an address. `nil` for none.")]),
        ],
        events: [
            "DSTTableEmpty": "The node has no daylight saving time left: give it some.",
            "DSTStatus": "Daylight saving started or ended.",
            "TimeZoneStatus": .init("The node uses another offset.", fields: ["offset": .init(doc: "In seconds.")]),
            "TimeFailure": "The node could not get the time.",
            "MissingTrustedTimeSource": "The node has nobody to ask for the time, or nobody who answers.",
        ])
}
