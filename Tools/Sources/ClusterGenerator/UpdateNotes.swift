extension Generator {
    /// How a node gets new software.
    static let updates = [
        ClusterNotes(
            source: "OtaSoftwareUpdateProvider",
            doc:
                "OTA Software Update Provider (core specification, section 11.20.6): gives other nodes their new software.",
            types: [
                "ApplyUpdateActionEnum": .init(
                    doc: "What to do with the software received. Others may come from a newer device.",
                    values: [
                        "kProceed": "Use it after the delay.", "kAwaitNextAction": "Ask again after the delay.",
                        "kDiscontinue": "Forget it.",
                    ]),
                "DownloadProtocolEnum": .init(doc: "How software comes. Others may come from a newer device."),
                "StatusEnum": .init(doc: "Whether there is new software. Others may come from a newer device."),
                "QueryImageResponse": .init(
                    doc: "Whether there is new software, and where.",
                    fields: [
                        "delayedActionTime": .init(doc: "How long to wait first.", type: "ElapsedSeconds"),
                        "imageURI": .init(doc: "Where to get it."),
                        "updateToken": .init(doc: "What names this update, in the commands that follow."),
                        "userConsentNeeded": .init(doc: "Whether the node has to ask its owner."),
                    ]),
                "ApplyUpdateResponse": .init(
                    doc: "What to do with the software received.",
                    fields: ["delayedActionTime": .init(doc: "How long to wait first.", type: "ElapsedSeconds")]),
            ],
            fields: ["updateToken": .init(doc: "That of ``QueryImageResponse``.")],
            commands: [
                "QueryImage": .init(
                    "Asks whether there is new software.",
                    fields: [
                        "productID": .init(type: "ProductID"), "softwareVersion": .init(doc: "The one in use."),
                        "location": .init(doc: "A country code."),
                        "requestorCanConsent": .init(doc: "Whether the node can ask its owner."),
                    ]),
                "ApplyUpdateRequest": "Asks whether to use the software received.",
                "NotifyUpdateApplied": "Says that the new software runs.",
            ]),
        ClusterNotes(
            source: "OtaSoftwareUpdateRequestor",
            doc:
                "OTA Software Update Requestor (core specification, section 11.20.7): how the node gets its new software.",
            attributes: [
                "defaultOTAProviders": "Who to ask: one for each fabric.",
                "updatePossible": "Whether the node can be updated now.",
                "updateStateProgress": "In percent.",
            ],
            types: [
                "UpdateStateEnum": .init(
                    doc: "How far an update is. Others may come from a newer device."),
                "ChangeReasonEnum": .init(doc: "Why an update went on. Others may come from a newer device."),
                "AnnouncementReasonEnum": .init(
                    doc: "Why a provider calls. Others may come from a newer device.",
                    values: ["kSimpleAnnouncement": "It only says that it is there."]),
                "ProviderLocation": .init(doc: "Who to ask for new software."),
            ],
            commands: ["AnnounceOTAProvider": "Tells the node who to ask for new software."],
            events: [
                "StateTransition": .init(
                    "An update went on.",
                    fields: ["targetSoftwareVersion": .init(doc: "The new version, when it is known.")]),
                "VersionApplied": .init("New software runs.", fields: ["productID": .init(type: "ProductID")]),
                "DownloadError": .init(
                    "The software could not be received.",
                    fields: ["platformCode": .init(doc: "A number of the maker's own.")]),
            ]),
    ]
}
