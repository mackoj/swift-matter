extension Generator {
    /// What `matter-devices.xml` requires and matter.js (Apache License 2.0) doesn't, or what depends on a feature: a check
    /// must not complain of a device that is right. The whole cluster, or some of its commands.
    static let doubtfulRequirements: [UInt64: [String: Set<String>]] = [
        // The root node may have no network to set up.
        0x0016: ["Network Commissioning": []],
        // These belong to the doorbell, the light and the sensor beside the camera.
        0x0142: ["Identify": [], "Occupancy Sensing": []],
        0x0143: ["Identify": [], "Switch": []],
        0x0144: ["Identify": [], "Groups": [], "On/Off": []],
        0x0145: ["Identify": [], "Occupancy Sensing": []],
        0x0514: ["Commodity Metering": []],
        // A lock may have no users, and a color light no hue.
        0x000a: [
            "Door Lock": ["SetUser", "GetUser", "ClearUser", "SetCredential", "SetCredentialStatus", "ClearCredential"]
        ],
        0x010d: [
            "Color Control": [
                "MoveToHue", "MoveHue", "StepHue", "MoveToSaturation", "MoveSaturation", "StepSaturation",
                "MoveToHueAndSaturation",
            ]
        ],
    ]

    /// The same for the attributes of a cluster, by their names in the SDK.
    static let doubtfulAttributes: [String: Set<String>] = ["MediaPlayback": ["availableCommands", "contentInfo"]]
}
