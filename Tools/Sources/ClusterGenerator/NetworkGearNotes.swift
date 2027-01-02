extension Generator {
    /// Routers, bridges, and what several apps share.
    static let networkGear = [
        wiFiNetworkManagement, threadBorderRouterManagement, threadNetworkDirectory, ecosystemInformation,
        commissionerControl, jointFabricDatastore, jointFabricAdministrator, tlsCertificateManagement,
        tlsClientManagement,
    ]

    private static let provisional = " Provisional in Matter 1.6.1 itself, so it can still change."
    private static let newer = " Others may come from a newer device."
    private static let dataset = "A dataset of Thread, in the encoding of Thread: a network and its key."

    // MARK: Networks

    private static let wiFiNetworkManagement = ClusterNotes(
        source: "WiFiNetworkManagement",
        doc:
            "Wi-Fi Network Management (device management cluster specification, section 10.2): the network that a router "
            + "makes, to add devices to it.",
        attributes: [
            "ssid": "The name of the network. `nil` when it isn't set up.",
            "passphraseSurrogate": "Grows each time that the password changes. `nil` when there is none.",
        ],
        commands: ["NetworkPassphraseRequest": "Asks for the password. Only over a session with certificates."])

    private static let threadBorderRouterManagement = ClusterNotes(
        source: "ThreadBorderRouterManagement",
        doc:
            "Thread Border Router Management (device management cluster specification, section 10.3): the Thread network "
            + "that a border router is in.",
        features: ["kPANChange": .init("It can move to another network.", name: "panChange")],
        attributes: [
            "borderRouterName": "Its name in DNS-SD.", "borderAgentID": "16 bytes, different for each border router.",
            "threadVersion": "As in the Version TLV of Thread: 4 for Thread 1.3.",
            "interfaceEnabled": "Whether it is in the network.",
            "activeDatasetTimestamp": "`nil` when it has no network.",
            "pendingDatasetTimestamp": "`nil` when it isn't about to change.",
        ],
        fields: ["activeDataset": .init(doc: dataset), "pendingDataset": .init(doc: dataset)],
        commands: [
            "GetActiveDatasetRequest": "Asks for the network it is in. Empty when there is none.",
            "GetPendingDatasetRequest": "Asks for the network it goes to. Empty when there is none.",
            "SetActiveDatasetRequest": .init(
                "Joins a network, when it is in none.",
                fields: ["breadcrumb": .init(doc: "For `GeneralCommissioning.breadcrumb`.")]),
            "SetPendingDatasetRequest": "Moves to another network, with its devices.",
        ])

    private static let threadNetworkDirectory = ClusterNotes(
        source: "ThreadNetworkDirectory",
        doc:
            "Thread Network Directory (device management cluster specification, section 10.4): the Thread networks of a "
            + "home.",
        attributes: [
            "preferredExtendedPanID": "The network to add devices to. `nil` when none was chosen.",
            "threadNetworkTableSize": "How many it can keep.",
        ],
        types: [
            "ThreadNetworkStruct": .init(
                doc: "A Thread network, without its key.",
                fields: ["extendedPanID": .init(doc: "8 bytes that tell which network it is.")])
        ],
        fields: [
            "extendedPanID": .init(doc: "8 bytes that tell which network it is."),
            "operationalDataset": .init(doc: dataset),
        ],
        commands: [
            "AddNetwork": "Adds a network, or replaces it.", "RemoveNetwork": "Forgets a network.",
            "GetOperationalDataset": "Asks for a network with its key.",
        ])

    // MARK: Ecosystems

    private static let ecosystemInformation = ClusterNotes(
        source: "EcosystemInformation",
        doc:
            "Ecosystem Information (core specification, section 9.17): what another app calls the devices that it "
            + "shares, and where they are.",
        attributes: [
            "deviceDirectory": "Most often one device.",
            "locationDirectory": "The rooms of these devices.",
        ],
        types: [
            "DeviceTypeStruct": .init(doc: "What a device is.", fields: ["deviceType": .init(name: "id")]),
            "EcosystemDeviceStruct": .init(
                doc: "A device that another app shares.",
                fields: [
                    "deviceName": .init(doc: "If its owner lets it be known.", name: "name"),
                    "deviceNameLastEdit": .init(name: "nameLastEdit"),
                    "bridgedEndpoint": .init(
                        doc: "Where it is on this bridge, if it is there.", mayBeMissing: true),
                    "originalEndpoint": .init(
                        doc: "Where it is on the device itself, if that one speaks Matter.", mayBeMissing: true),
                    "uniqueLocationIDs": .init(
                        doc: "The ``EcosystemLocation/uniqueLocationID`` of the rooms it is in."),
                ]),
            "EcosystemLocationStruct": .init(
                doc: "A room, or a part of a home.",
                fields: [
                    "locationDescriptor": .init(
                        doc: "If its owner lets it be known.", name: "location", type: "ServiceArea.Location"),
                    "locationDescriptorLastEdit": .init(name: "locationLastEdit"),
                ]),
        ])

    private static let commissionerControl = ClusterNotes(
        source: "CommissionerControl",
        doc:
            "Commissioner Control (core specification, section 11.26): asks another app to add a device to its own "
            + "fabric.",
        attributes: ["supportedDeviceCategories": "What it accepts to add."],
        types: [
            "SupportedDeviceCategoryBitmap": .init(
                doc: "Kinds of devices." + newer,
                values: ["kFabricSynchronization": "Bridges that show the devices of a fabric in another."]),
            "ReverseOpenCommissioningWindow": .init(
                doc:
                    "How to open the window of the device, as `AdministratorCommissioning.OpenCommissioningWindow` does.",
                fields: ["commissioningTimeout": .init(type: "WholeSeconds")]),
        ],
        fields: [
            "requestID": .init(doc: "Chosen by the one that asks, and the same in both commands."),
            "label": .init(doc: "What to call the device when asking a person: 64 bytes at most."),
        ],
        commands: [
            "RequestCommissioningApproval":
                "Asks whether a device may be added. ``CommissioningRequestResult`` tells, maybe much later.",
            "CommissionNode": .init(
                "Asks to add the device now. It opens its window with what comes back.",
                fields: [
                    "responseTimeoutSeconds": .init(
                        doc: "How long to wait for what comes back.", name: "responseTimeout", type: "WholeSeconds")
                ]),
        ],
        events: ["CommissioningRequestResult": "Whether a device may be added."])

    private static let status = FieldNote(name: "status")
    private static let keySet = FieldNote(doc: "A `groupKeySetID` of ``groupKeySetList``. `nil` for no multicast.")
    private static let tag = FieldNote(doc: "What the certificates of its members carry, or `nil`.")

    private static let jointFabricDatastore = ClusterNotes(
        source: "JointFabricDatastore",
        doc:
            "Joint Fabric Datastore (core specification, section 11.24): what several apps know about the one fabric that "
            + "they share. Each change is first pending, until the node it is about has it.",
        attributes: [
            "anchorRootCA": "The certificate that signs those of all the apps.",
            "anchorNodeID": "The node that keeps that certificate.",
            "friendlyName": "The name of the fabric.", "groupKeySetList": "With the key that all the nodes share.",
            "status": "Whether it can be used: not while it is pending, nor while it goes to another app.",
        ],
        types: [
            "DatastoreAccessControlEntryAuthModeEnum": .init(
                doc: "How a node shows who it is." + newer, name: "AuthenticationMode",
                values: ["kPASE": "With a setup code.", "kCASE": "With a certificate.", "kGroup": "With a group key."]),
            "DatastoreAccessControlEntryPrivilegeEnum": .init(
                doc: "What a node may do. Each one includes those before it." + newer, name: "Privilege"),
            "DatastoreGroupKeySecurityPolicyEnum": .init(
                doc: "How a member trusts the counters of the others." + newer, name: "GroupKeySecurityPolicy",
                values: ["kTrustFirst": "From their first message."]),
            "DatastoreStateEnum": .init(
                doc: "Whether the node has the change." + newer, name: "State",
                values: ["kDeletePending": "It will be removed."]),
            "DatastoreStatusEntryStruct": .init(
                doc: "How a change went.", name: "StatusEntry",
                fields: ["failureCode": .init(doc: "Why, when it failed.")]),
            "DatastoreNodeKeySetEntryStruct": .init(
                doc: "A key that a node has.", name: "NodeKeySetEntry", fields: ["statusEntry": status]),
            "DatastoreNodeInformationEntryStruct": .init(
                doc: "A node.", name: "NodeInformation",
                fields: ["commissioningStatusEntry": .init(name: "commissioningStatus")]),
            "DatastoreEndpointGroupIDEntryStruct": .init(
                doc: "A group that an endpoint is in.", name: "EndpointGroupEntry", fields: ["statusEntry": status]),
            "DatastoreBindingTargetStruct": .init(
                doc: "What an endpoint controls: an endpoint of a node, or a group.", name: "BindingTarget"),
            "DatastoreEndpointBindingEntryStruct": .init(
                doc: "What an endpoint controls.", name: "EndpointBindingEntry",
                fields: ["listID": .init(doc: "Which entry it is, to remove it."), "statusEntry": status]),
            "DatastoreAccessControlTargetStruct": .init(
                doc: "What a node may act on. `nil` for all.", name: "AccessControlTarget"),
            "DatastoreAccessControlEntryStruct": .init(
                doc: "Who may do what on a node.", name: "AccessControlEntry",
                fields: [
                    "subjects": .init(doc: "Nodes, groups or tags. `nil` for all."),
                    "targets": .init(doc: "`nil` for the whole node."),
                ]),
            "DatastoreACLEntryStruct": .init(
                doc: "Who may do what on a node, and which node.", name: "NodeAccessControlEntry",
                fields: [
                    "listID": .init(doc: "Which entry it is, to remove it."), "ACLEntry": .init(name: "entry"),
                    "statusEntry": status,
                ]),
            "DatastoreAdministratorInformationEntryStruct": .init(
                doc: "An app that manages the fabric.", name: "AdministratorInformation",
                fields: ["icac": .init(doc: "The certificate that signs those of the nodes that it adds.")]),
            "DatastoreEndpointEntryStruct": .init(doc: "An endpoint, and its name.", name: "EndpointEntry"),
            "DatastoreGroupInformationEntryStruct": .init(
                doc: "A group.", name: "GroupInformation",
                fields: [
                    "groupID": .init(doc: "With more room than a `GroupID`, as the SDK describes it."),
                    "groupKeySetID": keySet, "groupCAT": tag, "groupCATVersion": tag,
                    "groupPermission": .init(doc: "What its members may do."),
                ]),
            "DatastoreGroupKeySetStruct": .init(
                doc: "The keys of some groups. A node uses the last one that has started.", name: "GroupKeySet"),
        ],
        fields: [
            "groupKeySetID": keySet, "groupCAT": tag, "groupCATVersion": tag,
            "groupPermission": .init(doc: "What its members may do."),
            "icac": .init(doc: "The certificate that signs those of the nodes that it adds."),
            "ACLEntry": .init(name: "entry"), "listID": .init(doc: "That of the entry to remove."),
        ],
        commands: [
            "AddKeySet": "Adds a key for groups.", "UpdateKeySet": "Changes a key, and sends it to those who have it.",
            "RemoveKeySet": "Removes a key that nobody uses.", "AddGroup": "Adds a group.",
            "UpdateGroup": "Changes a group. What is `nil` stays as it is.",
            "RemoveGroup": "Removes a group that has no members.", "AddAdmin": "Adds an app that manages the fabric.",
            "UpdateAdmin": "Changes an app. What is `nil` stays as it is.", "RemoveAdmin": "Removes an app.",
            "AddPendingNode": "Adds a node, before it is in the fabric.",
            "RefreshNode": "Reads a node again, and sends it what it lacks.", "UpdateNode": "Renames a node.",
            "RemoveNode": "Removes a node.", "UpdateEndpointForNode": "Renames an endpoint.",
            "AddGroupIDToEndpointForNode": "Puts an endpoint in a group.",
            "RemoveGroupIDFromEndpointForNode": "Takes an endpoint out of a group.",
            "AddBindingToEndpointForNode": "Lets an endpoint control something.",
            "RemoveBindingFromEndpointForNode": "Doesn't let an endpoint control something anymore.",
            "AddACLToNode": "Lets someone act on a node.",
            "RemoveACLFromNode": "Doesn't let someone act on a node anymore.",
        ])

    private static let jointFabricAdministrator = ClusterNotes(
        source: "JointFabricAdministrator",
        doc:
            "Joint Fabric Administrator (core specification, section 11.25): how several apps come to share one fabric."
            + provisional,
        attributes: ["administratorFabricIndex": "The fabric that is shared. `nil` when none is."],
        types: [
            "ICACCSRResponseStatusCodeEnum": .init(
                doc: "How a request for a certificate went." + newer, name: "CertificateRequestStatus",
                values: [
                    "kVIDNotVerified": "It didn't check who made the app that asks.",
                    "kInvalidAdministratorFabricIndex": "It has no fabric to share.",
                ]),
            "ICACResponseStatusEnum": .init(doc: "How a new certificate went." + newer, name: "CertificateStatus"),
            "TransferAnchorResponseStatusEnum": .init(
                doc: "How a request to lead the fabric went." + newer, name: "TransferStatus",
                values: [
                    "kTransferAnchorStatusDatastoreBusy": .init(
                        "Some changes aren't done yet.", name: "datastoreBusy"),
                    "kTransferAnchorStatusNoUserConsent": .init("A person didn't agree.", name: "noUserConsent"),
                ]),
        ],
        commands: [
            "ICACCSRRequest": "Asks an app for the request of its certificate (PKCS #10).",
            "AddICAC": .init(
                "Gives an app its certificate.",
                fields: ["ICACValue": .init(doc: "In the encoding of Matter.", name: "certificate")]),
            "OpenJointCommissioningWindow": .init(
                "Lets another app in, as `AdministratorCommissioning.OpenCommissioningWindow` does.",
                fields: ["commissioningTimeout": .init(type: "WholeSeconds")]),
            "TransferAnchorRequest": "Asks to lead the fabric, instead of the app that does.",
            "TransferAnchorComplete": "Another app leads the fabric now.",
            "AnnounceJointFabricAdministrator": .init(
                "Tells where this cluster is.", fields: ["endpointID": .init(doc: "The endpoint that has it.")]),
        ])

    // MARK: Certificates

    private static let caid = FieldNote(doc: "The number of a root certificate, from 0 to 65534.", name: "rootID")
    private static let ccdid = FieldNote(
        doc: "The number of a certificate of the device itself, from 0 to 65534.", name: "clientID")
    private static let fingerprint = FieldNote(doc: "The digest of the certificate.")

    private static let tlsCertificateManagement = ClusterNotes(
        source: "TlsCertificateManagement",
        doc:
            "TLS Certificate Management (core specification, section 14.4): the certificates with which a device talks to "
            + "servers, such as the one that a camera records to.",
        attributes: [
            "maxRootCertificates": "For each fabric.", "maxClientCertificates": "For each fabric.",
            "provisionedRootCertificates":
                "Those of our own fabric. Only their numbers over UDP, which is all that the library has.",
            "provisionedClientCertificates":
                "Those of our own fabric. Only their numbers over UDP, which is all that the library has.",
        ],
        types: [
            "TLSCertStruct": .init(
                doc: "The certificate of those who sign for servers.", name: "RootCertificate",
                fields: [
                    "caid": caid, "certificate": .init(doc: "In DER. `nil` when it didn't fit in the message."),
                ]),
            "TLSClientCertificateDetailStruct": .init(
                doc: "A certificate of the device itself.", name: "ClientCertificate",
                fields: [
                    "ccdid": ccdid,
                    "clientCertificate": .init(
                        doc: "In DER. `nil` when it didn't fit in the message, or isn't there yet.",
                        name: "certificate"),
                    "intermediateCertificates": .init(doc: "Those between it and the root, in DER."),
                ]),
        ],
        fields: [
            "fingerprint": fingerprint, "caid": caid, "ccdid": ccdid,
            "certificate": .init(doc: "In DER."),
            "clientCertificate": .init(doc: "In DER, for the key of the request.", name: "certificate"),
            "intermediateCertificates": .init(doc: "Those between it and the root, in DER."),
        ],
        commands: [
            "ProvisionRootCertificate": .init(
                "Trusts a certificate, or replaces one.",
                fields: ["caid": .init(doc: "The one to replace. `nil` for a new one.")]),
            "FindRootCertificate": .init("Gets a certificate.", fields: ["caid": .init(doc: "`nil` for all.")]),
            "LookupRootCertificate": "Gets the number of a certificate.",
            "RemoveRootCertificate": "Doesn't trust a certificate anymore.",
            "ClientCSR": .init(
                "Asks the device for the request of its certificate (PKCS #10). It makes the key.",
                fields: [
                    "nonce": .init(doc: "32 random bytes, which it signs."),
                    "ccdid": .init(doc: "The certificate to replace. `nil` for a new one."),
                ]),
            "ProvisionClientCertificate": "Gives the device its certificate.",
            "FindClientCertificate": .init(
                "Gets a certificate of the device.", fields: ["ccdid": .init(doc: "`nil` for all.")]),
            "LookupClientCertificate": "Gets the number of a certificate of the device.",
            "RemoveClientCertificate": "Forgets a certificate of the device, and its key.",
        ])

    private static let tlsClientManagement = ClusterNotes(
        source: "TlsClientManagement",
        doc:
            "TLS Client Management (core specification, section 14.5): the servers that a device talks to, such as the one "
            + "that a camera records to.",
        attributes: [
            "maxProvisioned": "How many servers, for each fabric.",
            "provisionedEndpoints": "Those of our own fabric.",
        ],
        types: [
            "TLSEndpointStruct": .init(
                doc: "A server.", name: "Server",
                fields: [
                    "endpointID": .init(doc: "Its number here, which isn't that of an endpoint of Matter.", name: "id"),
                    "hostname": .init(doc: "In UTF-8."), "caid": caid,
                    "ccdid": .init(doc: "The certificate of the device. `nil` for none.", name: "clientID"),
                    "referenceCount": .init(doc: "How many use it."),
                ])
        ],
        fields: [
            "hostname": .init(doc: "In UTF-8."),
            "caid": .init(doc: "Who signs for it: a number of ``TlsCertificateManagement``.", name: "rootID"),
            "ccdid": .init(
                doc: "The certificate to show: a number of ``TlsCertificateManagement``, or `nil` for none.",
                name: "clientID"),
            "endpointID": .init(doc: "The number of the server here.", name: "serverID"),
        ],
        commands: [
            "ProvisionEndpoint": .init(
                "Adds a server, or changes it.", fields: ["endpointID": .init(doc: "`nil` for a new one.")]),
            "FindEndpoint": "Gets a server.", "RemoveEndpoint": "Forgets a server that nobody uses.",
        ])
}
