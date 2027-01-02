extension Generator {
    /// What helps to find out why a node doesn't work.
    static let diagnostics = [
        ClusterNotes(
            source: "DiagnosticLogs",
            doc: "Diagnostic Logs (core specification, section 11.11): what the node wrote down, for its maker.",
            types: [
                "IntentEnum": .init(
                    doc: "What logs are for. Others may come from a newer device.",
                    values: [
                        "kEndUserSupport": "To help the owner.", "kNetworkDiag": .init(name: "network"),
                        "kCrashLogs": .init(name: "crash"),
                    ]),
                "StatusEnum": .init(
                    doc: "Whether logs came. Others may come from a newer device.",
                    values: [
                        "kExhausted": "This is the end of the logs.", "kNoLogs": "There are none of this kind.",
                        "kBusy": "Ask again later.", "kDenied": "The node doesn't give them.",
                    ]),
                "TransferProtocolEnum": .init(
                    doc: "How logs come. Others may come from a newer device.",
                    values: [
                        "kResponsePayload": .init("In the response, 1024 bytes at most.", name: "response"),
                        "kBDX": "In a transfer of their own, which this library doesn't do yet.",
                    ]),
                "RetrieveLogsResponse": .init(
                    doc: "The logs.",
                    fields: [
                        "logContent": .init(doc: "In a form of the maker's own."),
                        "UTCTimeStamp": .init(doc: "When the oldest line was written.", name: "timestamp"),
                        "timeSinceBoot": .init(
                            doc: "When the oldest line was written, in microseconds since the node started."),
                    ]),
            ],
            commands: [
                "RetrieveLogsRequest": .init(
                    "Asks for logs.",
                    fields: [
                        "requestedProtocol": .init(initial: ".response"),
                        "transferFileDesignator": .init(doc: "The name of the transfer, 32 bytes at most."),
                    ])
            ]),
        ClusterNotes(
            source: "SoftwareDiagnostics",
            doc: "Software Diagnostics (core specification, section 11.13): the memory of the node.",
            features: ["kWatermarks": "The node remembers the most it used."],
            attributes: [
                "currentHeapFree": "In bytes.", "currentHeapUsed": "In bytes.",
                "currentHeapHighWatermark": "The most it used, in bytes.",
            ],
            types: [
                "ThreadMetricsStruct": .init(
                    doc: "The stack of a thread.",
                    fields: [
                        "stackFreeCurrent": .init(doc: "In bytes."),
                        "stackFreeMinimum": .init(doc: "The least there was, in bytes."),
                        "stackSize": .init(doc: "In bytes."),
                    ])
            ],
            commands: ["ResetWatermarks": "Forgets the most that was used."],
            events: [
                "SoftwareFault": .init(
                    "The software of the node failed.",
                    fields: [
                        "id": .init(doc: "The thread."),
                        "faultRecording": .init(doc: "In a form of the maker's own."),
                    ])
            ]),
        threadNetwork,
        ClusterNotes(
            source: "WiFiNetworkDiagnostics",
            doc: "Wi-Fi Network Diagnostics (core specification, section 11.15): how well the node hears its network. "
                + counters,
            features: networkFeatures,
            attributes: [
                "bssid": "The address of the access point.", "rssi": "The strength of the signal, in dBm.",
                "currentMaxRate": "In bits per second.",
            ],
            types: [
                "SecurityTypeEnum": .init(doc: "What protects a network. Others may come from a newer device."),
                "WiFiVersionEnum": .init(
                    doc: "The version of Wi-Fi: the letters after 802.11. Others may come from a newer device."),
                "AssociationFailureCauseEnum": .init(
                    doc: "Why a node could not join its network. Others may come from a newer device."),
                "ConnectionStatusEnum": connectionStatus,
            ],
            commands: ["ResetCounts": "Starts the counters again."],
            events: [
                "Disconnection": .init(
                    "The node left the network.", fields: ["reasonCode": .init(doc: "As in 802.11.")]),
                "AssociationFailure": .init(
                    "The node could not join the network.", fields: ["status": .init(doc: "As in 802.11.")]),
                "ConnectionStatus": "The node joined the network, or left it.",
            ]),
        ClusterNotes(
            source: "EthernetNetworkDiagnostics",
            doc: "Ethernet Network Diagnostics (core specification, section 11.16): the cable of the node. " + counters,
            features: networkFeatures,
            attributes: [
                "PHYRate": "The speed of the cable.", "fullDuplex": "Whether it goes both ways at once.",
                "carrierDetect": "Whether something is at the other end.",
                "timeSinceReset": "How long the counters have counted, in minutes.",
            ],
            types: [
                "PHYRateEnum": .init(
                    doc: "The speed of a cable, in bits per second. Others may come from a newer device.",
                    values: ["kRate25G": .init("2.5 Gb/s.", name: "rate2500M")])
            ],
            commands: ["ResetCounts": "Starts the counters again."]),
    ]

    private static let counters = "Counters start with the node."

    private static let networkFeatures: [String: ValueNote] = [
        "kPacketCounts": "The node counts packets.", "kErrorCounts": "The node counts errors.",
    ]

    private static let connectionStatus = TypeNote(
        doc: "Whether a node is in its network. Others may come from a newer device.", name: "Connection")

    private static let threadNetwork = ClusterNotes(
        source: "ThreadNetworkDiagnostics",
        doc:
            "Thread Network Diagnostics (core specification, section 11.14): what the node knows of its Thread network. "
            + counters,
        features: networkFeatures.merging([
            "kMLECounts": "The node counts its changes of role and of parent.",
            "kMACCounts": "The node counts what its radio sends and receives.",
        ]) { note, _ in note },
        attributes: [
            "meshLocalPrefix": "The length of the prefix in bits, then its bytes.",
            "neighborTable": "The nodes that it hears.", "routeTable": "The routers that it knows.",
            "channelPage0Mask": "The channels that the network can use, a bit for each.",
            "delay": "The time before the pending dataset is used, in milliseconds.",
            "activeNetworkFaultsList": .init("What is wrong now.", name: "activeNetworkFaults"),
        ],
        types: [
            "RoutingRoleEnum": .init(
                doc: "What a node does for its network. Others may come from a newer device.",
                values: ["kREED": .init("It can become a router.", name: "routerEligible")]),
            "NetworkFaultEnum": .init(doc: "What is wrong with a network. Others may come from a newer device."),
            "ConnectionStatusEnum": connectionStatus,
            "NeighborTableStruct": .init(
                doc: "A node that this one hears.", name: "Neighbor",
                fields: [
                    "age": .init(doc: "How long ago it was heard.", type: "ElapsedSeconds"),
                    "lqi": .init(doc: "How good the link is: 255 is best."),
                    "averageRssi": .init(doc: "The strength of its signal, in dBm."),
                    "lastRssi": .init(doc: "The strength of its last message, in dBm."),
                    "frameErrorRate": .init(doc: "In percent."), "messageErrorRate": .init(doc: "In percent."),
                    "rxOnWhenIdle": .init(doc: "Whether it always listens."),
                ]),
            "RouteTableStruct": .init(
                doc: "A router of the network.", name: "Route",
                fields: [
                    "LQIIn": .init(doc: "How well this node hears it."),
                    "LQIOut": .init(doc: "How well it hears this node."),
                    "age": .init(doc: "How long ago it was heard, in seconds."),
                ]),
            "SecurityPolicy": .init(
                doc: "How the network is protected.", fields: ["rotationTime": .init(doc: "In hours.")]),
            "OperationalDatasetComponents": .init(
                doc: "What the description of the network has. None of it is told.",
                fields: ["masterKeyPresent": .init(name: "networkKeyPresent")]),
        ],
        commands: ["ResetCounts": "Starts the counters again."],
        events: [
            "ConnectionStatus": "The node joined the network, or left it.",
            "NetworkFaultChange": "Something went wrong with the network, or is right again.",
        ])
}
