extension Generator {
    /// What the protocol itself uses, to add a node to a fabric and to say who may do what.
    static let protocolClusters = [
        accessControl, generalCommissioning, administratorCommissioning, operationalCredentials, groupKeyManagement,
    ]

    private static let accessControl = ClusterNotes(
        source: "AccessControl", module: .matter,
        doc: "Access Control (core specification, section 9.10): who may do what on the node.",
        features: [
            "kExtension": "Each fabric can keep some data of its own.",
            "kManagedDevice": "The maker of the device limits what a fabric can do.",
            "kAuxiliary": "Some entries are made by the node.",
        ],
        attributes: [
            "acl": "The entries of this fabric. Without one that lets you administer the node, it is lost to you.",
            "commissioningARL": .init("The limits that a new fabric will have."),
            "arl": "The limits of this fabric.",
            "auxiliaryACL": "The entries that the node made.",
        ],
        types: [
            "AccessControlEntryStruct": .init(
                doc: "Lets some nodes, or some groups, use a part of the node.", name: "Entry",
                fields: [
                    "privilege": .init(type: "AccessPrivilege"),
                    "subjects": .init(
                        doc: "Nodes or tags, or groups in the group mode. `nil` for all those of the fabric.",
                        type: "NodeID"),
                    "targets": .init(doc: "`nil` for the whole node."),
                ]),
            "AccessControlEntryAuthModeEnum": .init(
                doc: "How a subject proves who it is.", name: "AuthenticationMode",
                values: [
                    "kPASE": .init("With the setup code.", name: "passcode"),
                    "kCASE": .init("With its certificate for the fabric.", name: "certificate"),
                    "kGroup": "With the key of a group.",
                ]),
            "AccessControlTargetStruct": .init(
                doc: "A part of the node: a cluster, and an endpoint or a kind of them. `nil` for any.", name: "Target"),
            "AccessControlExtensionStruct": .init(doc: "Data that the fabric keeps on the node.", name: "Extension"),
            "AccessControlAuxiliaryTypeEnum": .init(doc: "What made the node add an entry.", name: "AuxiliaryType"),
            "AccessRestrictionStruct": .init(
                doc: "Something that the maker of the device forbids.", name: "Restriction",
                fields: ["id": .init(doc: "An attribute, a command or an event. `nil` for any.")]),
            "AccessRestrictionTypeEnum": .init(
                doc: "What a restriction forbids. Others may come from a newer device.", name: "RestrictionType"),
            "AccessRestrictionEntryStruct": .init(
                doc: "What this fabric can't do with a cluster.", name: "RestrictionEntry"),
            "CommissioningAccessRestrictionEntryStruct": .init(
                doc: "What a new fabric can't do with a cluster.", name: "CommissioningRestrictionEntry"),
            "ReviewFabricRestrictionsResponse": .init(
                doc: "The answer to ``ReviewFabricRestrictions``.",
                fields: ["token": .init(doc: "``FabricRestrictionReviewUpdate`` has the same.")]),
            "ChangeTypeEnum": .init(doc: "What happened to an entry.", name: "Change"),
        ],
        commands: [
            "ReviewFabricRestrictions":
                "Asks the maker of the device to lift some limits. ``FabricRestrictionReviewUpdate`` tells the outcome."
        ],
        events: [
            "AccessControlEntryChanged": "An entry was added, changed or removed.",
            "AccessControlExtensionChanged": "The data of a fabric was added, changed or removed.",
            "FabricRestrictionReviewUpdate": .init(
                "The answer to ``ReviewFabricRestrictions``.", fields: ["ARLRequestFlowUrl": .init(name: "url")]),
            "AuxiliaryAccessUpdated": "The node changed the entries that it makes.",
        ])

    private static let generalCommissioning = ClusterNotes(
        source: "GeneralCommissioning", module: .matter,
        doc: "General Commissioning (core specification, section 11.10): the steps to add a node to a fabric.",
        features: [
            "kTermsAndConditions": "The owner has to accept terms first.",
            "kNetworkRecovery": "The node can be found again when its network changed.",
        ],
        attributes: [
            "breadcrumb": "A number for the controller to know where it was. The node gives it no meaning.",
            "basicCommissioningInfo": "The time limits of the addition.",
            "regulatoryConfig": "Where the node is, for the rules about radio waves.",
            "locationCapability": "Where the node can be.",
            "supportsConcurrentConnection": "Whether the node stays reachable while it joins its network.",
            "TCAcceptedVersion": "The terms accepted, or 0.",
            "TCMinRequiredVersion": "The oldest terms that the node takes.",
            "TCUpdateDeadline": "When newer terms have to be accepted.",
        ],
        types: [
            "CommissioningErrorEnum": .init(
                doc: "Whether a step worked. Others may come from a newer device.", name: "Status",
                values: [
                    "kBusyWithOtherAdmin": .init("Another controller is adding the node."),
                    "kNoFailSafe": .init("``ArmFailSafe`` has to come first."),
                    "kRequiredTCNotAccepted": .init(name: "termsNotAccepted"),
                    "kTCAcknowledgementsNotReceived": .init(name: "termsNotAnswered"),
                    "kTCMinVersionNotMet": .init(name: "termsTooOld"),
                ]),
            "NetworkRecoveryReasonEnum": .init(
                doc: "Why a node lost its network. Others may come from a newer device.",
                values: [
                    "kAuth": .init("The network refused it.", name: "authentication"),
                    "kVisibility": "It hears the network no more.",
                ]),
            "RegulatoryLocationTypeEnum": .init(
                doc: "Where a node is. Others may come from a newer device.", name: "Location"),
            "BasicCommissioningInfo": .init(
                doc: "The time limits of an addition.", name: "TimeLimits",
                fields: [
                    "failSafeExpiryLengthSeconds": .init(
                        doc: "The time to ask for, in ``ArmFailSafe``.", name: "failSafe", type: "WholeSeconds"),
                    "maxCumulativeFailsafeSeconds": .init(
                        doc: "The most it can be made to last.", name: "most", type: "WholeSeconds"),
                ]),
            "ArmFailSafeResponse": .init(doc: "Whether ``ArmFailSafe`` worked.", fields: outcome),
            "SetRegulatoryConfigResponse": .init(doc: "Whether ``SetRegulatoryConfig`` worked.", fields: outcome),
            "CommissioningCompleteResponse": .init(doc: "Whether ``CommissioningComplete`` worked.", fields: outcome),
            "SetTCAcknowledgementsResponse": .init(
                doc: "Whether ``SetTCAcknowledgements`` worked.", fields: ["errorCode": .init(name: "status")]),
        ],
        fields: ["breadcrumb": .init(initial: "0")],
        commands: [
            "ArmFailSafe": .init(
                "Has the node forget what follows if it isn't complete in time.",
                fields: [
                    "expiryLengthSeconds": .init(
                        doc: "Zero to forget it now.", name: "duration", type: "WholeSeconds")
                ]),
            "SetRegulatoryConfig": .init(
                "Says where the node is, for the rules about radio waves.",
                fields: [
                    "newRegulatoryConfig": .init(name: "location"),
                    "countryCode": .init(doc: "Two letters, or `XX`."),
                ]),
            "CommissioningComplete": "Has the node keep what was done. It comes from a node of the new fabric.",
            "SetTCAcknowledgements": .init(
                "Says which terms the owner accepts.",
                fields: [
                    "TCVersion": .init(name: "version"),
                    "TCUserResponse": .init(doc: "A bit for each of the terms.", name: "accepted"),
                ]),
        ])

    private static let outcome: [String: FieldNote] = [
        "errorCode": .init(name: "status"),
        "debugText": .init(doc: "The words of the node, for a developer.", name: "message", mayBeMissing: true),
    ]

    private static let administratorCommissioning = ClusterNotes(
        source: "AdministratorCommissioning", module: .matter,
        doc: "Administrator Commissioning (core specification, section 11.19): has a node wait for another controller. "
            + "`MatterNode.openCommissioningWindow(for:)` does all it takes.",
        features: ["kBasic": "The node can wait with the setup code it was sold with."],
        attributes: [
            "windowStatus": "Whether the node waits for a controller.",
            "adminFabricIndex": "The fabric that had it wait.",
            "adminVendorId": .init("The maker of the controller that had it wait.", name: "adminVendorID"),
        ],
        types: [
            "CommissioningWindowStatusEnum": .init(
                doc: "Whether a node waits for a controller. Others may come from a newer device.",
                name: "WindowStatus",
                values: [
                    "kWindowNotOpen": .init(name: "closed"),
                    "kEnhancedWindowOpen": .init("With a code made for the occasion.", name: "openWithNewCode"),
                    "kBasicWindowOpen": .init("With the code it was sold with.", name: "openWithOwnCode"),
                ])
        ],
        fields: [
            "commissioningTimeout": .init(doc: "From 3 to 15 minutes.", name: "duration", type: "WholeSeconds")
        ],
        commands: [
            "OpenCommissioningWindow": .init(
                "Has the node wait for a controller that knows a new code.",
                fields: [
                    "PAKEPasscodeVerifier": .init(
                        doc: "What checks the code without giving it away: 97 bytes.", name: "verifier"),
                    "discriminator": .init(doc: "Up to 4095."),
                    "iterations": .init(doc: "From 1000 to 100 000."),
                    "salt": .init(doc: "From 16 to 32 bytes."),
                ]),
            "OpenBasicCommissioningWindow": "Has the node wait for a controller that knows the code it was sold with.",
            "RevokeCommissioning": "Has the node wait no more.",
        ])

    private static let operationalCredentials = ClusterNotes(
        source: "OperationalCredentials", module: .matter,
        doc: "Operational Credentials (core specification, section 11.18): the fabrics that the node belongs to.",
        attributes: [
            "NOCs": .init("The certificates of the node in this fabric.", name: "certificates"),
            "fabrics": "The fabrics of the node. This one only, as the library asks.",
            "supportedFabrics": "How many fabrics there is room for.",
            "commissionedFabrics": "How many fabrics the node belongs to.",
            "trustedRootCertificates": "The root of each fabric.",
            "currentFabricIndex": .init("The number of the fabric that asks.", type: "FabricIndex"),
        ],
        types: [
            "NodeOperationalCertStatusEnum": .init(
                doc: "Whether a change worked. Others may come from a newer device.", name: "Status",
                values: [
                    "kInvalidNodeOpId": .init(name: "invalidNodeID"),
                    "kInvalidNOC": .init(name: "invalidCertificate"),
                    "kMissingCsr": .init("``CSRRequest`` has to come first.", name: "missingRequest"),
                    "kTableFull": "The node belongs to as many fabrics as it can.",
                    "kInvalidAdminSubject": .init(name: "invalidAdministrator"),
                    "kFabricConflict": "The node belongs to this fabric already.",
                    "kLabelConflict": "Another fabric has this label.",
                ]),
            "CertificateChainTypeEnum": .init(
                doc: "A certificate that comes with the product.", name: "CertificateType",
                values: [
                    "kDACCertificate": .init("That of the device itself.", name: "device"),
                    "kPAICertificate": .init("That of who signed it.", name: "intermediate"),
                ]),
            "NOCStruct": .init(
                doc: "The certificates of the node in a fabric, in Matter's own form.", name: "Certificates",
                fields: [
                    "noc": .init(doc: "That of the node.", name: "node"),
                    "icac": .init(doc: "That of who signed it, unless it is the root.", name: "intermediate"),
                    "vvsc": .init(doc: "That of who vouches for the maker of the fabric.", name: "vendorVerification"),
                ]),
            "FabricDescriptorStruct": .init(
                doc: "A fabric that the node belongs to.", name: "Fabric",
                fields: [
                    "label": .init(doc: "The words that its controller chose."),
                    "vendorID": .init(doc: "The maker of its controller."),
                ]),
            "AttestationResponse": .init(
                doc: "What proves that the device is genuine.",
                fields: [
                    "attestationElements": .init(name: "elements"), "attestationSignature": .init(name: "signature"),
                ]),
            "CSRResponse": .init(
                doc: "The public key that the node made for a fabric, signed.",
                fields: ["NOCSRElements": .init(name: "elements"), "attestationSignature": .init(name: "signature")]),
            "CertificateChainResponse": .init(doc: "One of the certificates of the product, in DER."),
            "NOCResponse": .init(
                doc: "Whether a change of the fabrics worked.", name: "FabricResponse",
                fields: [
                    "statusCode": .init(name: "status"),
                    "debugText": .init(doc: "The words of the node, for a developer.", name: "message"),
                ]),
            "SignVIDVerificationResponse": .init(doc: "What proves who made the fabric."),
        ],
        fields: [
            "adminVendorId": .init(doc: "The maker of the controller.", name: "vendorID"),
            "NOCValue": .init(doc: "That of the node, in Matter's own form.", name: "certificate"),
            "ICACValue": .init(doc: "That of who signed it, unless it is the root.", name: "intermediate"),
        ],
        commands: [
            "AttestationRequest": .init(
                "Asks the device to prove that it is genuine.",
                fields: ["attestationNonce": .init(doc: "32 random bytes.", name: "nonce")]),
            "CertificateChainRequest": .init(
                "Asks for a certificate of the product.", fields: ["certificateType": .init(name: "type")]),
            "CSRRequest": .init(
                "Has the node make a key for a fabric.",
                fields: [
                    "CSRNonce": .init(doc: "32 random bytes.", name: "nonce"),
                    "isForUpdateNOC": .init(doc: "For ``UpdateNOC``, and not ``AddNOC``.", name: "isForUpdate"),
                ]),
            "AddNOC": .init(
                "Makes the node one of a fabric, whose root is given by ``AddTrustedRootCertificate``.",
                fields: [
                    "IPKValue": .init(doc: "The secret of the fabric's nodes: 16 bytes.", name: "epochKey"),
                    "caseAdminSubject": .init(
                        doc: "Who administers the node: a node, or a tag.", name: "administrator", type: "NodeID"),
                ]),
            "UpdateNOC": "Changes the certificate of the node in this fabric.",
            "UpdateFabricLabel": .init(
                "Changes the words that tell this fabric apart.", fields: ["label": .init(doc: "32 bytes at most.")]),
            "RemoveFabric": "Makes the node leave a fabric. `MatterNode.remove()` does it for this one.",
            "AddTrustedRootCertificate": .init(
                "Gives the root of the fabric that ``AddNOC`` follows.",
                fields: ["rootCACertificate": .init(doc: "In Matter's own form.", name: "certificate")]),
            "SetVIDVerificationStatement": .init(
                "Gives what proves who made the fabric.",
                fields: ["vvsc": .init(doc: "The certificate of who vouches for it.", name: "vendorVerification")]),
            "SignVIDVerificationRequest": .init(
                "Asks the node to prove who made a fabric.",
                fields: ["clientChallenge": .init(doc: "32 random bytes.", name: "challenge")]),
        ])

    private static let groupKeyManagement = ClusterNotes(
        source: "GroupKeyManagement", module: .matter,
        doc:
            "Group Key Management (core specification, section 11.2): the keys of the groups. `MatterGroups` does all it "
            + "takes.",
        features: [
            "kCacheAndSync": "The node can check the counters of who sends.",
            "kGroupcast": "The node has the newer cluster Groupcast.",
        ],
        attributes: [
            "groupKeyMap": "The key of each group.",
            "groupTable": "The groups of the node, with their endpoints.",
            "groupcastAdoption": "Whether this fabric uses Groupcast.",
        ],
        types: [
            "GroupKeySetStruct": .init(
                doc: "Up to three keys that follow each other. The node never tells them.", name: "KeySet",
                fields: keySetID.merging([
                    "groupKeySecurityPolicy": .init(name: "policy", initial: ".trustFirst"),
                    "epochKey0": .init(doc: "16 bytes."), "epochKey1": .init(doc: "16 bytes."),
                    "epochKey2": .init(doc: "16 bytes."),
                ]) { note, _ in note }),
            "GroupKeySecurityPolicyEnum": .init(
                doc: "How a node starts to check the counters of who sends.", name: "Policy"),
            "GroupKeyMapStruct": .init(
                doc: "The key of a group.", name: "KeyMap",
                fields: keySetID.merging(["groupId": .init(name: "group")]) { note, _ in note }),
            "GroupInfoMapStruct": .init(
                doc: "A group of the node.", name: "Group",
                fields: ["groupId": .init(name: "id"), "groupName": .init(name: "name")]),
            "GroupcastAdoptionStruct": .init(
                doc: "Whether a fabric uses Groupcast.", fields: ["groupcastAdopted": .init(name: "isAdopted")]),
            "KeySetReadResponse": .init(
                doc: "A key set, its keys left out.", fields: ["groupKeySet": .init(name: "keySet")]),
            "KeySetReadAllIndicesResponse": .init(
                doc: "The numbers of the key sets.", fields: ["groupKeySetIDs": .init(name: "keySetIDs")]),
        ],
        fields: keySetID,
        commands: [
            "KeySetWrite": .init("Adds or changes a key set.", fields: ["groupKeySet": .init(name: "keySet")]),
            "KeySetRead": "Asks for a key set, without its keys.",
            "KeySetRemove": "Removes a key set, and the groups that use it.",
            "KeySetReadAllIndices": "Asks for the numbers of the key sets.",
        ])

    private static let keySetID: [String: FieldNote] = ["groupKeySetID": .init(name: "keySetID")]
}
