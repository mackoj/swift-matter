extension Generator {
    /// What links a node to others, or stands for several.
    static let relations = [
        ClusterNotes(
            source: "Binding",
            doc:
                "Binding (core specification, section 9.6): what the endpoint controls, such as the lights of a switch.",
            attributes: ["binding": "What it controls."],
            types: [
                "TargetStruct": .init(
                    doc: "Something to control: an endpoint of a node, or a group.",
                    fields: ["cluster": .init(doc: "`nil` for all those that both have.")])
            ]),
        ClusterNotes(
            source: "Actions",
            doc: "Actions (core specification, section 9.14): the scenes and the automations of a bridge.",
            attributes: [
                "actionList": .init("What can be started.", name: "actions"),
                "endpointLists": "What the actions act on.", "setupURL": "The page where the actions are made.",
            ],
            types: [
                "ActionStruct": .init(
                    doc: "Something to start.",
                    fields: [
                        "actionID": .init(name: "id"),
                        "endpointListID": .init(doc: "What it acts on, in ``Actions/endpointLists``."),
                    ]),
                "EndpointListStruct": .init(
                    doc: "Endpoints that go together, such as those of a room.",
                    fields: ["endpointListID": .init(name: "id")]),
                "CommandBits": .init(
                    doc: "The commands that an action takes. Others may come from a newer device.", name: "Commands"),
                "ActionStateEnum": .init(doc: "What an action does now. Others may come from a newer device."),
                "ActionTypeEnum": .init(
                    doc: "A kind of action. Others may come from a newer device.",
                    values: ["kException": "An automation that acts when something is wrong."]),
                "ActionErrorEnum": .init(doc: "Why an action failed. Others may come from a newer device."),
                "EndpointListTypeEnum": .init(
                    doc: "What endpoints have in common. Others may come from a newer device."),
            ],
            fields: ["invokeID": .init(doc: "A number of yours, for the events to say which command they follow.")],
            commands: [
                "InstantAction": "Starts an action that lasts no time, such as a scene.",
                "InstantActionWithTransition": .init(
                    "Starts an action that lasts no time, such as a scene, little by little.",
                    fields: ["transitionTime": .init(type: "TenthsOfSecond")]),
                "StartAction": "Starts an action.",
                "StartActionWithDuration": .init(
                    "Starts an action for some time.", fields: ["duration": .init(type: "ElapsedSeconds")]),
                "StopAction": "Stops an action.",
                "PauseAction": "Pauses an action.",
                "PauseActionWithDuration": .init(
                    "Pauses an action for some time.", fields: ["duration": .init(type: "ElapsedSeconds")]),
                "ResumeAction": "Goes on with a paused action.",
                "EnableAction": "Lets an action start by itself.",
                "EnableActionWithDuration": .init(
                    "Lets an action start by itself for some time.", fields: ["duration": .init(type: "ElapsedSeconds")]
                ),
                "DisableAction": "Keeps an action from starting.",
                "DisableActionWithDuration": .init(
                    "Keeps an action from starting for some time.", fields: ["duration": .init(type: "ElapsedSeconds")]),
            ],
            events: ["StateChanged": "An action started, stopped or changed.", "ActionFailed": "An action failed."]),
        bridgedDevice, scenes, groupcast,
    ]

    private static let bridgedDevice = ClusterNotes(
        source: "BridgedDeviceBasicInformation",
        doc:
            "Bridged Device Basic Information (core specification, section 9.13): the device that an endpoint of a bridge "
            + "stands for.",
        features: ["kBridgedICDSupport": "The device can sleep."],
        attributes: [
            "productID": .init(type: "ProductID"), "nodeLabel": "The owner's name for the device.",
            "manufacturingDate": "Year, month and day, such as `20270102`.",
            "reachable": "Whether the bridge hears the device.",
            "uniqueID": "What tells the device apart, whatever its name.",
            "configurationVersion": "It grows when the endpoints of the device change.",
            "deviceLocation": "Where the device is.",
        ],
        types: [
            "AreaTypeTag": .init(doc: "A kind of room. Others may come from a newer device.", name: "Area"),
            "ProductAppearanceStruct": .init(doc: "What the product looks like."),
            "ProductFinishEnum": .init(
                doc: "How a surface looks. Others may come from a newer device.", name: "Finish"),
            "ColorEnum": .init(doc: "A color. Others may come from a newer device."),
            "LocationDescriptorStruct": .init(
                doc: "A place.", name: "Location",
                fields: [
                    "locationName": .init(name: "name"), "floorNumber": .init(name: "floor"),
                    "areaType": .init(name: "area"),
                ]),
        ],
        commands: [
            "KeepActive": .init(
                "Asks a device that sleeps to stay awake, once it wakes.",
                fields: [
                    "stayActiveDuration": .init(doc: "In milliseconds."),
                    "timeoutMs": .init(doc: "How long the bridge waits for it to wake.", name: "timeoutMilliseconds"),
                ])
        ],
        events: [
            "StartUp": "The device started.", "ShutDown": "The device is about to stop.",
            "Leave": "The device left the bridge.",
            "ReachableChanged": .init(
                "The bridge hears the device again, or no more.",
                fields: ["reachableNewValue": .init(name: "isReachable")]),
            "ActiveChanged": .init(
                "The device woke.", fields: ["promisedActiveDuration": .init(doc: "In milliseconds.")]),
        ])

    private static let scenes = ClusterNotes(
        source: "ScenesManagement",
        doc:
            "Scenes Management (application cluster specification, section 1.4): states that the endpoint remembers, to "
            + "come back to them. Provisional: the next version of Matter may change it.",
        features: ["kSceneNames": "Scenes keep their name."],
        attributes: [
            "sceneTableSize": "How many scenes there is room for, all fabrics together.",
            "fabricSceneInfo": "The scenes of this fabric.",
        ],
        types: [
            "SceneInfoStruct": .init(
                doc: "The scenes of a fabric.",
                fields: [
                    "sceneValid": .init(doc: "Whether the endpoint still is as the current scene says.")
                ]),
            "ExtensionFieldSetStruct": .init(doc: "What a scene says of a cluster.", name: "ClusterState"),
            "AttributeValuePairStruct": .init(
                doc: "What a scene says of an attribute: one value, in the field of its type.", name: "AttributeState"),
            "AddSceneResponse": .init(doc: "Whether ``AddScene`` worked."),
            "ViewSceneResponse": .init(
                doc: "A scene.", fields: ["transitionTime": .init(doc: "In milliseconds.")]),
            "RemoveSceneResponse": .init(doc: "Whether ``RemoveScene`` worked."),
            "RemoveAllScenesResponse": .init(doc: "Whether ``RemoveAllScenes`` worked."),
            "StoreSceneResponse": .init(doc: "Whether ``StoreScene`` worked."),
            "GetSceneMembershipResponse": .init(
                doc: "The scenes of a group.",
                fields: ["capacity": .init(doc: "How many more there is room for. `nil` when the node can't tell.")]),
            "CopySceneResponse": .init(doc: "Whether ``CopyScene`` worked."),
        ],
        fields: ["groupID": .init(doc: "0 for the scenes of no group.")],
        commands: [
            "AddScene": .init(
                "Adds a scene, or changes it.",
                fields: [
                    "transitionTime": .init(doc: "In milliseconds."), "sceneName": .init(doc: "16 bytes at most."),
                ]),
            "ViewScene": "Asks for a scene.", "RemoveScene": "Removes a scene.",
            "RemoveAllScenes": "Removes the scenes of a group.",
            "StoreScene": "Makes a scene of what the endpoint does now.",
            "RecallScene": .init(
                "Comes back to a scene.",
                fields: [
                    "transitionTime": .init(doc: "In milliseconds. Left out or null for the one of the scene.")
                ]),
            "GetSceneMembership": "Asks for the scenes of a group.",
            "CopyScene": .init(
                "Copies a scene, or all those of a group.",
                fields: ["mode": .init(doc: "Whether to copy all those of the group.", name: "copiesAll", form: .flag)]),
        ])

    private static let groupcast = ClusterNotes(
        source: "Groupcast",
        doc:
            "Groupcast (core specification, section 11.27): the groups of a node, and their keys. Provisional: the next "
            + "version of Matter may change it.",
        features: [
            "kListener": "The node obeys groups.", "kSender": "The node commands groups.",
            "kPerGroup": "Each group can have an address of its own.",
        ],
        attributes: [
            "membership": "The groups of this fabric.",
            "maxMembershipCount": "How many groups there is room for, all fabrics together.",
            "maxMcastAddrCount": "How many addresses the node can listen to.",
            "usedMcastAddrCount": "How many addresses the node listens to.",
            "fabricUnderTest": "The fabric that asked for ``GroupcastTesting``, or 0.",
        ],
        types: [
            "MembershipStruct": .init(
                doc: "A group of the node.",
                fields: [
                    "hasAuxiliaryACL": .init(
                        doc: "Whether the group may operate its endpoints without an entry of yours.")
                ]),
            "MulticastAddrPolicyEnum": .init(
                doc: "The address of a group. Others may come from a newer device.", name: "AddressPolicy",
                values: [
                    "kIanaAddr": .init("The one that all the groups share.", name: "common"),
                    "kPerGroup": "One of its own.",
                ]),
            "GroupcastTestingEnum": .init(
                doc: "What to test. Others may come from a newer device.", name: "Test",
                values: [
                    "kDisableTesting": .init(name: "none"), "kEnableListenerTesting": .init(name: "listener"),
                    "kEnableSenderTesting": .init(name: "sender"),
                ]),
            "GroupcastTestResultEnum": .init(
                doc: "What became of a message. Others may come from a newer device.", name: "TestResult"),
            "LeaveGroupResponse": .init(doc: "The endpoints that left."),
        ],
        fields: ["key": .init(doc: "16 random bytes, for a key set that is new.")],
        commands: [
            "JoinGroup": .init(
                "Puts endpoints in a group.",
                fields: [
                    "useAuxiliaryACL": .init(
                        doc: "Whether the group may operate the endpoints without an entry of yours."),
                    "replaceEndpoints": .init(doc: "Whether the other endpoints leave the group."),
                ]),
            "LeaveGroup": .init(
                "Takes endpoints out of a group.",
                fields: [
                    "groupID": .init(doc: "0 for every group."), "endpoints": .init(doc: "Left out for all of them."),
                ]),
            "UpdateGroupKey": "Changes the key of a group.",
            "ConfigureAuxiliaryACL": "Says whether a group may operate its endpoints without an entry of yours.",
            "GroupcastTesting": .init(
                "Has the node tell what becomes of each message. ``GroupcastTestingEvent`` does.",
                fields: ["durationSeconds": .init(name: "duration", type: "WholeSeconds")]),
        ],
        events: ["GroupcastTesting": "What became of a message, during a test."])
}
