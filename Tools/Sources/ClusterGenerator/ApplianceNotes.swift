extension Generator {
    /// Appliances. Their modes, their states and their alarms are families: see `families`.
    static let appliances = [
        ClusterNotes(
            source: "ModeSelect",
            doc:
                "Mode Select (application cluster specification, section 1.9): a choice that the maker of a device made up. "
                + "An appliance has a ``ModeCluster`` instead.",
            features: ["kOnOff": "It can go to ``onMode`` when the device is turned on."],
            attributes: [
                "description": "What the choice is about, for people.",
                "standardNamespace": "The list that the tags are in. `nil` for none.",
                "supportedModes": "Those that ``currentMode`` takes.",
                "currentMode": "The `mode` of one of ``supportedModes``.",
                "startUpMode": "The mode after a power cut. `nil` for the last one.",
                "onMode": "The mode when the device is turned on. `nil` for the last one.",
            ],
            types: [
                "ModeOptionStruct": .init(
                    doc: "A mode of the device.",
                    fields: [
                        "label": .init(doc: "For people, in the words of the maker."),
                        "mode": .init(doc: "What ``ChangeToMode`` takes."),
                        "semanticTags": .init(doc: "For programs: what the mode is for."),
                    ]),
                "SemanticTagStruct": .init(
                    doc: "What a mode is for.",
                    fields: ["mfgCode": .init(doc: "Zero for a tag of Matter itself.", name: "vendorID")]),
            ],
            commands: [
                "ChangeToMode": .init(
                    "Changes the mode.", fields: ["newMode": .init(doc: "The `mode` of one of ``supportedModes``.")])
            ]),
        ClusterNotes(
            source: "LaundryWasherControls",
            doc:
                "Laundry Washer Controls (application cluster specification, section 8.6): the spin and the rinses of a "
                + "washing machine.",
            features: ["kSpin": "Its spin can be chosen.", "kRinse": "Its rinses can be chosen."],
            attributes: [
                "spinSpeeds": "For people, in the words of the maker. They can change with the mode.",
                "spinSpeedCurrent": "The position in ``spinSpeeds``, from zero. `nil` for no spin.",
            ],
            types: [
                "NumberOfRinsesEnum": .init(
                    doc: "How much to rinse. Others may come from a newer device.", name: "Rinses",
                    values: ["kNormal": "As many as the maker finds right."])
            ]),
        ClusterNotes(
            source: "LaundryDryerControls",
            doc: "Laundry Dryer Controls (application cluster specification, section 8.9): how dry a dryer makes it.",
            attributes: [
                "supportedDrynessLevels": "Those that ``selectedDrynessLevel`` takes.",
                "selectedDrynessLevel": "`nil` when the mode doesn't have one.",
            ],
            types: ["DrynessLevelEnum": .init(doc: "How dry. Others may come from a newer device.")]),
        ClusterNotes(
            source: "TemperatureControl",
            doc:
                "Temperature Control (application cluster specification, section 8.2): how hot or cold an appliance is told "
                + "to be.",
            features: [
                "kTemperatureNumber": "It takes a temperature.", "kTemperatureLevel": "It takes a level, such as warm.",
                "kTemperatureStep": "The temperatures go by steps.",
            ],
            attributes: [
                "step": .init("The difference between two temperatures it takes, from ``minTemperature``."),
                "selectedTemperatureLevel": "The position in ``supportedTemperatureLevels``, from zero.",
                "supportedTemperatureLevels": "For people, in the words of the maker.",
            ],
            commands: [
                "SetTemperature": .init(
                    "Says how hot or cold to be, with one of the two.",
                    fields: [
                        "targetTemperatureLevel": .init(
                            doc: "The position in ``supportedTemperatureLevels``, from zero.")
                    ])
            ]),
        ClusterNotes(
            source: "MicrowaveOvenControl",
            doc:
                "Microwave Oven Control (application cluster specification, section 8.13): what a microwave oven cooks with. "
                + "``OperationalState`` starts and stops it.",
            features: [
                "kPowerAsNumber": "Its power is a percentage.", "kPowerInWatts": "Its power is in watts.",
                "kPowerNumberLimits": "It tells which percentages it takes.",
            ],
            attributes: [
                "cookTime": "The whole time, and not what is left.", "powerSetting": "In percent.",
                "minPower": "In percent. 10 if it is absent.", "maxPower": "In percent. 100 if it is absent.",
                "powerStep": "In percent. 10 if it is absent.",
                "selectedWattIndex": "The position in ``supportedWatts``, from zero.",
                "wattRating": "The power of the oven, in watts.",
            ],
            commands: [
                "SetCookingParameters": .init(
                    "Says how to cook. `nil` is for what the oven does by itself.",
                    fields: [
                        "cookMode": .init(doc: "One of the modes of ``MicrowaveOvenMode``."),
                        "powerSetting": .init(doc: "In percent."),
                        "wattSettingIndex": .init(doc: "The position in ``supportedWatts``, from zero."),
                        "startAfterSetting": .init(doc: "Whether to start now."),
                    ]),
                "AddMoreTime": "Cooks for longer.",
            ]),
        serviceArea,
    ]

    private static let serviceArea = ClusterNotes(
        source: "ServiceArea",
        doc:
            "Service Area (application cluster specification, section 1.17): where a device works, such as the rooms that a "
            + "robot vacuum cleaner cleans.",
        features: [
            "kSelectWhileRunning": "The areas can change while it works.",
            "kProgressReporting": "It tells how far it is.",
            "kMaps": "It has several maps, such as one for each floor.",
        ],
        attributes: [
            "selectedAreas": "The `areaID` of those to go to. Empty for everywhere.",
            "currentArea": "The `areaID` of the one it is in.",
            "estimatedEndTime": "When it will be done with ``currentArea``.",
        ],
        types: [
            "AreaStruct": .init(
                doc: "A place where the device can work.",
                fields: [
                    "mapID": .init(doc: "The map it is on, if the device has some."), "areaInfo": .init(name: "info"),
                ]),
            "AreaInfoStruct": .init(
                doc: "What a place is.",
                fields: [
                    "locationInfo": .init(doc: "The room.", name: "location"),
                    "landmarkInfo": .init(doc: "What it is near, such as a table.", name: "landmark"),
                ]),
            "LandmarkInfoStruct": .init(
                doc: "Something that a place is near.",
                fields: [
                    "landmarkTag": .init(name: "landmark"),
                    "relativePositionTag": .init(
                        doc: "Where the place is from it. `nil` for where it stands.", name: "position"),
                ]),
            "LocationDescriptorStruct": .init(
                doc: "A room.", name: "Location",
                fields: [
                    "locationName": .init(doc: "As people call it. Empty for none.", name: "name"),
                    "floorNumber": .init(name: "floor"), "areaType": .init(name: "room"),
                ]),
            "AreaTypeTag": .init(doc: "A kind of room. Others may come from a newer device.", name: "Room"),
            "LandmarkTag": .init(doc: "A thing of the home. Others may come from a newer device.", name: "Landmark"),
            "RelativePositionTag": .init(
                doc: "Where something is from something else. Others may come from a newer device.",
                name: "RelativePosition"),
            "MapStruct": .init(doc: "A map of the device."),
            "OperationalStatusEnum": .init(
                doc: "How far the device is with a place. Others may come from a newer device."),
            "ProgressStruct": .init(
                doc: "How far the device is with a place.",
                fields: [
                    "totalOperationalTime": .init(doc: "What it took, once it is done."),
                    "estimatedTime": .init(doc: "What it should take."),
                ]),
            "SelectAreasStatus": .init(
                doc: "Whether the device will go there. Others may come from a newer device.",
                values: [
                    "kInvalidInMode": "Not while the device does what it does.", "kInvalidSet": "Not these together.",
                ]),
            "SkipAreaStatus": .init(
                doc: "Whether the device will leave it out. Others may come from a newer device.",
                values: ["kInvalidInMode": "Not while the device does what it does."]),
            "SelectAreasResponse": .init(
                doc: "Whether the device will go there.", fields: ["statusText": .init(doc: "For people.")]),
            "SkipAreaResponse": .init(
                doc: "Whether the device will leave it out.", fields: ["statusText": .init(doc: "For people.")]),
        ],
        commands: [
            "SelectAreas": .init(
                "Says where to work.", fields: ["newAreas": .init(doc: "Empty for everywhere.", name: "areas")]),
            "SkipArea": .init("Leaves a place out.", fields: ["skippedArea": .init(name: "area")]),
        ])
}
