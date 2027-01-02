extension Generator {
    /// What sees, streams and rings.
    static let cameras = [
        cameraAvStreamManagement, cameraAvSettingsUserLevelManagement, webRTCTransportProvider,
        webRTCTransportRequestor, pushAvStreamTransport, zoneManagement, chime,
    ]

    private static let provisional = " Provisional in Matter 1.6.1 itself, so it can still change."
    private static let newer = " Others may come from a newer device."
    private static let usage = "CameraAvStreamManagement.StreamUsage"
    private static let viewport = "CameraAvStreamManagement.Viewport"

    // MARK: Streams

    private static let cameraAvStreamManagement = ClusterNotes(
        source: "CameraAvStreamManagement",
        doc:
            "Camera AV Stream Management (device management cluster specification, section 11.2): the pictures and sounds "
            + "that a camera can send. A stream is allocated here, and then sent with ``WebRTCTransportProvider`` or "
            + "``PushAvStreamTransport``.",
        features: [
            "kAudio": "It streams sound.", "kVideo": "It streams video.", "kSnapshot": "It takes still pictures.",
            "kPrivacy": "It can stop filming for some uses.", "kSpeaker": "It can speak.",
            "kImageControl": "It can turn and flip the picture.",
            "kWatermark": "It can add the logo of its maker.", "kOnScreenDisplay": "It can write on the picture.",
            "kLocalStorage": "It can record on itself.",
            "kHighDynamicRange": "It can show what is dark and what is bright together.",
            "kNightVision": "It can see with little light.",
        ],
        attributes: [
            "maxConcurrentEncoders": "How many streams it can encode together.",
            "maxEncodedPixelRate": "How much it can encode, in pixels per second.",
            "nightVisionUsesInfrared": "Otherwise it sees colors at night.",
            "minViewportResolution": "The smallest part of the picture that it can show.",
            "rateDistortionTradeOffPoints": "The lowest rate that looks good, for some sizes.",
            "maxContentBufferSize": "In bytes.", "maxNetworkBandwidth": "In bits per second.",
            "currentFrameRate": "In pictures per second.",
            "streamUsagePriorities": "Which stream to keep when there isn't enough for all: the first one first.",
            "softRecordingPrivacyModeEnabled": "Whether it stops sending what would be recorded or analyzed.",
            "softLivestreamPrivacyModeEnabled": "Whether it stops sending what would be watched live.",
            "hardPrivacyModeOn": "Whether a button on the camera stops everything.",
            "nightVisionIllum": .init("Whether it lights the night.", name: "nightVisionIllumination"),
            "viewport": "The part of the picture that all the streams show.",
            "imageRotation": "In degrees, clockwise.",
            "statusLightEnabled": "Whether its light may tell what it does.",
            "imageRotationDiscreteAngles": .init("In degrees." + provisional),
        ],
        types: [
            "StreamUsageEnum": .init(
                doc: "What a stream is for." + newer, values: ["kInternal": "The camera itself."]),
            "AudioCodecEnum": .init(
                doc: "How a sound is encoded." + newer, values: ["kAACLC": .init(name: "aacLC")]),
            "ImageCodecEnum": .init(doc: "How a still picture is encoded." + newer),
            "VideoCodecEnum": .init(
                doc: "How a video is encoded." + newer, values: ["kHEVC": "H.265.", "kVVC": "H.266."]),
            "TriStateAutoEnum": .init(
                doc: "On, off, or as the camera thinks best." + newer, name: "AutomaticSwitch",
                values: ["kAuto": .init(name: "automatic")]),
            "ThreeLevelAutoEnum": .init(
                doc: "How bright, or as the camera thinks best." + newer, name: "AutomaticLevel",
                values: ["kAuto": .init(name: "automatic")]),
            "TwoWayTalkSupportTypeEnum": .init(
                doc: "How to talk through the camera." + newer, name: "TwoWayTalk",
                values: ["kHalfDuplex": "One at a time.", "kFullDuplex": "Both together."]),
            "ViewportStruct": .init(
                doc: "A part of the picture, in pixels of the sensor.",
                fields: [
                    "x1": .init(doc: "The left side."), "y1": .init(doc: "The top."),
                    "x2": .init(doc: "The right side."), "y2": .init(doc: "The bottom."),
                ]),
            "VideoResolutionStruct": .init(doc: "A size in pixels."),
            "VideoStreamStruct": .init(
                doc: "A video that the camera sends, or is ready to.",
                fields: [
                    "minBitRate": .init(doc: "In bits per second."), "maxBitRate": .init(doc: "In bits per second."),
                    "keyFrameInterval": .init(
                        doc: "How often to send a whole picture, in milliseconds. 0 for when it is needed."),
                    "OSDEnabled": .init(doc: "Whether it writes on the picture."),
                    "referenceCount": .init(doc: "How many use it."),
                ]),
            "SnapshotStreamStruct": .init(
                doc: "The still pictures that the camera is ready to take.",
                fields: [
                    "quality": .init(doc: "From 1 to 100."), "referenceCount": .init(doc: "How many use it."),
                    "encodedPixels": .init(
                        doc: "Whether it counts in ``maxEncodedPixelRate``.", name: "usesEncodedPixels"),
                    "hardwareEncoder": .init(
                        doc: "Whether it counts in ``maxConcurrentEncoders``.", name: "usesHardwareEncoder"),
                    "OSDEnabled": .init(doc: "Whether it writes on the picture."),
                ]),
            "SnapshotCapabilitiesStruct": .init(
                doc: "A kind of still pictures that the camera can take.",
                fields: [
                    "requiresEncodedPixels": .init(doc: "Whether it counts in ``maxEncodedPixelRate``."),
                    "requiresHardwareEncoder": .init(doc: "Whether it counts in ``maxConcurrentEncoders``."),
                ]),
            "RateDistortionTradeOffPointsStruct": .init(
                doc: "The lowest rate that looks good, for a size.", name: "RateDistortionTradeOffPoint",
                fields: ["minBitRate": .init(doc: "In bits per second.")]),
            "AudioCapabilitiesStruct": .init(
                doc: "What a microphone or a speaker can do.",
                fields: ["supportedSampleRates": .init(doc: "In hertz.")]),
            "AudioStreamStruct": .init(
                doc: "A sound that the camera sends, or is ready to.",
                fields: [
                    "channelCount": .init(doc: "2 for stereo."), "sampleRate": .init(doc: "In hertz."),
                    "bitRate": .init(doc: "In bits per second."), "bitDepth": .init(doc: "In bits for a sample."),
                    "referenceCount": .init(doc: "How many use it."),
                ]),
            "VideoSensorParamsStruct": .init(
                doc: "What sees.", name: "VideoSensor",
                fields: [
                    "sensorWidth": .init(doc: "In pixels.", name: "width"),
                    "sensorHeight": .init(doc: "In pixels.", name: "height"),
                    "maxFPS": .init(doc: "In pictures per second.", name: "maxFrameRate"),
                    "maxHDRFPS": .init(doc: "In pictures per second, in high dynamic range.", name: "maxHDRFrameRate"),
                ]),
        ],
        fields: [
            "minBitRate": .init(doc: "In bits per second."), "maxBitRate": .init(doc: "In bits per second."),
            "keyFrameInterval": .init(
                doc: "How often to send a whole picture, in milliseconds. 0 for when it is needed."),
            "OSDEnabled": .init(doc: "Whether to write on the picture."),
            "channelCount": .init(doc: "2 for stereo."), "sampleRate": .init(doc: "In hertz."),
            "bitRate": .init(doc: "In bits per second."), "bitDepth": .init(doc: "In bits for a sample."),
            "quality": .init(doc: "From 1 to 100."),
        ],
        commands: [
            "AudioStreamAllocate": "Gets a sound ready. The camera may give one that it has already.",
            "AudioStreamDeallocate": "Gives a sound back.",
            "VideoStreamAllocate": "Gets a video ready. The camera may give one that it has already.",
            "VideoStreamModify": "Changes what is added to a video.", "VideoStreamDeallocate": "Gives a video back.",
            "SnapshotStreamAllocate": "Gets still pictures ready. The camera may give some that it has already.",
            "SnapshotStreamModify": "Changes what is added to still pictures.",
            "SnapshotStreamDeallocate": "Gives still pictures back.",
            "SetStreamPriorities": .init(
                "Says which stream to keep when there isn't enough for all. Not while there are streams.",
                fields: ["streamPriorities": .init(doc: "All of ``supportedStreamUsages``, the first one first.")]),
            "CaptureSnapshot": .init(
                "Takes a picture. Most are too large for UDP, which is all that the library has: a camera then refuses.",
                fields: ["snapshotStreamID": .init(doc: "`nil` for the camera to choose.")]),
        ])

    private static let cameraAvSettingsUserLevelManagement = ClusterNotes(
        source: "CameraAvSettingsUserLevelManagement",
        doc:
            "Camera AV Settings User Level Management (device management cluster specification, section 11.3): where a "
            + "camera looks.",
        features: [
            "kDigitalPTZ": "It can show a part of the picture, for each stream.",
            "kMechanicalPan": "It turns left and right.", "kMechanicalTilt": "It turns up and down.",
            "kMechanicalZoom": "Its lens zooms.", "kMechanicalPresets": "It remembers where to look.",
        ],
        attributes: [
            "MPTZPosition": "Where it looks.", "MPTZPresets": "Where it can look again.",
            "DPTZStreams": "The part of the picture that each stream shows.",
            "zoomMax": "For the narrowest view. The widest is 1.",
            "tiltMin": "In degrees, negative to look down.", "tiltMax": "In degrees.",
            "panMin": "In degrees, negative to look left.", "panMax": "In degrees.",
        ],
        types: [
            "PhysicalMovementEnum": .init(doc: "Whether the camera moves." + newer),
            "MPTZStruct": .init(
                doc: "Where a camera looks. What it can't do is `nil`.", name: "Position",
                fields: [
                    "pan": .init(doc: "In degrees, negative for the left."),
                    "tilt": .init(doc: "In degrees, negative for down."), "zoom": .init(doc: "1 for the widest."),
                ]),
            "MPTZPresetStruct": .init(
                doc: "Where to look again.", name: "Preset",
                fields: ["presetID": .init(name: "id"), "settings": .init(name: "position")]),
            "DPTZStruct": .init(
                doc: "The part of the picture that a stream shows.", name: "StreamViewport",
                fields: ["viewport": .init(type: viewport)]),
        ],
        fields: ["viewport": .init(type: viewport)],
        commands: [
            "MPTZSetPosition": .init(
                "Looks somewhere. What is `nil` doesn't move.",
                fields: [
                    "pan": .init(doc: "In degrees, negative for the left."),
                    "tilt": .init(doc: "In degrees, negative for down."), "zoom": .init(doc: "1 for the widest."),
                ]),
            "MPTZRelativeMove": .init(
                "Turns from where it looks.",
                fields: [
                    "panDelta": .init(doc: "In degrees, negative to the left."),
                    "tiltDelta": .init(doc: "In degrees, negative to go down."),
                    "zoomDelta": .init(doc: "Negative for a wider view."),
                ]),
            "MPTZMoveToPreset": "Looks where it was told to remember.",
            "MPTZSavePreset": .init(
                "Remembers where it looks.",
                fields: ["presetID": .init(doc: "The one to replace. `nil` for a new one.")]),
            "MPTZRemovePreset": "Forgets where to look.",
            "DPTZSetViewport": "Shows a part of the picture in a stream.",
            "DPTZRelativeMove": .init(
                "Shows another part of the picture in a stream.",
                fields: [
                    "deltaX": .init(doc: "In pixels, negative to the left."),
                    "deltaY": .init(doc: "In pixels, negative to go down."),
                    "zoomDelta": .init(doc: "In percent, negative for a wider view."),
                ]),
        ])

    // MARK: Live

    private static let sessions = AttributeNote("Those of our own fabric.")
    private static let policy = FieldNote(doc: "`all`, or `relay` to only go through a TURN server.")
    private static let oldStream = FieldNote(doc: "For the first revision of the cluster, which only had one stream.")

    private static let webRTCTransportProvider = ClusterNotes(
        source: "WebRTCTransportProvider",
        doc:
            "WebRTC Transport Provider (device management cluster specification, section 11.5): asks a camera to send its "
            + "streams live. The camera answers to the ``WebRTCTransportRequestor`` of the one that asks, which must be a "
            + "device too.",
        features: ["kMetadata": "It can send what it notices along with the streams."],
        attributes: ["currentSessions": sessions],
        types: [
            "WebRTCSessionStruct": .init(
                doc: "A camera and someone who watches it.", name: "Session",
                fields: [
                    "peerNodeID": .init(doc: "The other one."), "streamUsage": .init(type: usage),
                    "videoStreamID": oldStream, "audioStreamID": oldStream,
                    "videoStreams": .init(doc: "The numbers of the videos."),
                    "audioStreams": .init(doc: "The numbers of the sounds."),
                ]),
            "SFrameStruct": .init(
                doc: "How to encrypt the streams from end to end, with SFrame (RFC 9605).",
                fields: [
                    "cipherSuite": .init(doc: "Its number in RFC 9605, section 8.1."),
                    "baseKey": .init(doc: "The first key."), "kid": .init(doc: "The number of the first key."),
                ]),
            "ICEServerStruct": .init(
                doc: "A server that helps the two to reach each other.",
                fields: [
                    "URLs": .init(doc: "They start with `stun`, `stuns`, `turn` or `turns`.", name: "urls"),
                    "caid": .init(
                        doc: "The root certificate of the server, in ``TlsCertificateManagement``.", name: "rootID"),
                ]),
            "ICECandidateStruct": .init(
                doc: "A way to reach one of the two.",
                fields: [
                    "candidate": .init(doc: "As in an SDP."),
                    "SDPMid": .init(doc: "The stream it is for.", name: "sdpMID"),
                    "SDPMLineIndex": .init(
                        doc: "The place in the SDP of the stream it is for.", name: "sdpMLineIndex"),
                ]),
            "WebRTCEndReasonEnum": .init(
                doc: "Why a session ends." + newer, name: "EndReason",
                values: [
                    "kICEFailed": "They couldn't reach each other.",
                    "kICETimeout": "They couldn't reach each other in time.",
                    "kUserBusy": "The person already has a call.", "kReplaced": "By another session.",
                    "kNoUserMedia": "The person has no camera or no microphone.",
                    "kMediaTimeout": "Nothing comes anymore.",
                    "kPrivacyMode": "The camera was told to stop filming.",
                ]),
        ],
        fields: [
            "streamUsage": .init(type: usage),
            "originatingEndpointID": .init(
                doc: "Our endpoint with a ``WebRTCTransportRequestor``, where the camera answers."),
            "videoStreamID": oldStream, "audioStreamID": oldStream, "ICETransportPolicy": policy,
            "metadataEnabled": .init(doc: "Whether to send what the camera notices."),
            "videoStreams": .init(
                doc: "The `videoStreamID` of those to send, in ``CameraAvStreamManagement/allocatedVideoStreams``."),
            "audioStreams": .init(
                doc: "The `audioStreamID` of those to send, in ``CameraAvStreamManagement/allocatedAudioStreams``."),
            "sdp": .init(doc: "The streams and how to send them (RFC 8866)."),
        ],
        commands: [
            "SolicitOffer": "Asks the camera to make an offer. One that sleeps does it once it is awake.",
            "ProvideOffer": .init(
                "Makes an offer to the camera.",
                fields: ["webRTCSessionID": .init(doc: "`nil` for a new session.")]),
            "ProvideAnswer": "Accepts the offer of the camera.",
            "ProvideICECandidates": "Tells the camera how to reach us.", "EndSession": "Stops watching.",
        ])

    private static let webRTCTransportRequestor = ClusterNotes(
        source: "WebRTCTransportRequestor",
        doc:
            "WebRTC Transport Requestor (device management cluster specification, section 11.6): what a camera calls to "
            + "answer to those who watch it live, such as a screen.",
        attributes: ["currentSessions": .init("Those of our own fabric.", type: "WebRTCTransportProvider.Session")],
        fields: [
            "sdp": .init(doc: "The streams and how to send them (RFC 8866)."),
            "ICEServers": .init(type: "WebRTCTransportProvider.ICEServer"), "ICETransportPolicy": policy,
            "ICECandidates": .init(type: "WebRTCTransportProvider.ICECandidate"),
            "reason": .init(type: "WebRTCTransportProvider.EndReason"),
        ],
        commands: [
            "Offer": "The camera makes an offer.", "Answer": "The camera accepts an offer.",
            "ICECandidates": "The camera tells how to reach it.", "End": "The camera stops.",
        ])

    // MARK: Recordings

    private static let pushAvStreamTransport = ClusterNotes(
        source: "PushAvStreamTransport",
        doc:
            "Push AV Stream Transport (device management cluster specification, section 11.7): sends what a camera films "
            + "to a server, always or when something happens.",
        features: [
            "kPerZoneSensitivity": "Each zone has its own sensitivity.",
            "kMetadata": "It can send what it notices along with the streams.",
        ],
        attributes: [
            "supportedFormats": "How it can send.",
            "currentConnections":
                "Those of our own fabric. Without their `transportOptions` over UDP, which is all that the library has.",
        ],
        types: [
            "CMAFInterfaceEnum": .init(
                doc: "Which of the ways of CMAF to send is used." + newer,
                values: ["kInterface2DASH": "For DASH.", "kInterface2HLS": "For HLS."]),
            "ContainerFormatEnum": .init(doc: "A kind of file." + newer),
            "IngestMethodsEnum": .init(
                doc: "How the server takes what is sent." + newer, name: "IngestMethod"),
            "TransportStatusEnum": .init(
                doc: "Whether the camera sends." + newer, values: ["kInactive": "It doesn't send, whatever happens."]),
            "TransportTriggerTypeEnum": .init(
                doc: "When the camera sends." + newer,
                values: [
                    "kCommand": "When ``ManuallyTriggerTransport`` asks for it.", "kMotion": "When something moves.",
                    "kContinuous": "Always.", "kAmbientContext": "When it recognizes something.",
                ]),
            "TriggerActivationReasonEnum": .init(doc: "Why the camera was asked to send." + newer),
            "TransportMotionTriggerTimeControlStruct": .init(
                doc: "How long the camera sends when something moves.", name: "MotionTimeControl",
                fields: [
                    "initialDuration": .init(doc: "At least.", type: "WholeSeconds"),
                    "augmentationDuration": .init(doc: "More each time it still moves.", type: "WholeSeconds"),
                    "maxDuration": .init(doc: "At most."),
                    "blindDuration": .init(doc: "Then it doesn't look for so long.", type: "WholeSeconds"),
                ]),
            "TransportZoneOptionsStruct": .init(
                doc: "A zone to watch.", name: "ZoneOptions",
                fields: [
                    "zone": .init(
                        doc: "Its number in ``ZoneManagement``. `nil` for all that is in none.", name: "zoneID"),
                    "sensitivity": .init(doc: "From 1 to ``ZoneManagement/sensitivityMax``."),
                ]),
            "AudioStreamStruct": .init(
                doc: "A sound to send.",
                fields: ["audioStreamName": .init(name: "name"), "audioStreamID": .init(name: "id")]),
            "VideoStreamStruct": .init(
                doc: "A video to send.",
                fields: ["videoStreamName": .init(name: "name"), "videoStreamID": .init(name: "id")]),
            "TransportTriggerOptionsStruct": .init(
                doc: "When to send.", name: "TriggerOptions",
                fields: [
                    "motionZones": .init(doc: "`nil` for everywhere."),
                    "motionSensitivity": .init(doc: "From 1 to ``ZoneManagement/sensitivityMax``."),
                    "maxPreRollLen": .init(
                        doc: "How much from before something happened, in milliseconds.", name: "maxPreRollLength"),
                ]),
            "CMAFContainerOptionsStruct": .init(
                doc: "How to cut the file.",
                fields: [
                    "CMAFInterface": .init(name: "interface"), "segmentDuration": .init(doc: "In milliseconds."),
                    "chunkDuration": .init(doc: "In milliseconds. 0 for segments of one piece."),
                    "sessionGroup": .init(doc: "For the first revision of the cluster."),
                    "trackName": .init(doc: "For the first revision of the cluster."),
                    "metadataEnabled": .init(doc: "Whether to send what the camera notices."),
                ]),
            "ContainerOptionsStruct": .init(
                doc: "What file to send.",
                fields: [
                    "containerType": .init(name: "format"), "CMAFContainerOptions": .init(name: "cmaf"),
                ]),
            "TransportOptionsStruct": .init(
                doc: "What to send, where and when.",
                fields: [
                    "streamUsage": .init(type: usage), "videoStreamID": oldStream, "audioStreamID": oldStream,
                    "TLSEndpointID": .init(doc: "The server, in ``TlsClientManagement``."),
                    "url": .init(doc: "Where on the server. It starts with `https`."),
                    "expiryTime": .init(doc: "When to forget all this. Never without it."),
                ]),
            "TransportConfigurationStruct": .init(
                doc: "What is sent, where and when.",
                fields: ["transportOptions": .init(doc: "`nil` when it didn't fit in the message.")]),
            "SupportedFormatStruct": .init(doc: "A way to send."),
        ],
        fields: ["connectionID": .init(doc: "`nil` for all of them, where it can be.")],
        commands: [
            "AllocatePushTransport": "Gets a transport ready. It is inactive until ``SetTransportStatus``.",
            "DeallocatePushTransport": "Forgets a transport.",
            "ModifyPushTransport": "Changes what is sent, where and when.",
            "SetTransportStatus": "Lets the camera send, or not.",
            "ManuallyTriggerTransport": .init(
                "Sends now.",
                fields: [
                    "timeControl": .init(doc: "How long. Its `blindDuration` has no effect."),
                    "userDefined": .init(doc: "Sent along, for the server."),
                ]),
            "FindTransport": "Gets what is sent, where and when.",
        ],
        events: [
            "PushTransportBegin": .init(
                "The camera starts to send.",
                fields: [
                    "activationReason": .init(doc: "When it was asked to."),
                    "CMAFSessionNumber": .init(doc: "Part of the address of the recording."),
                ]),
            "PushTransportEnd": .init(
                "The camera sent everything.",
                fields: ["CMAFSessionNumber": .init(doc: "Part of the address of the recording.")]),
        ])

    private static let zoneManagement = ClusterNotes(
        source: "ZoneManagement",
        doc:
            "Zone Management (application cluster specification, section 2.14): the parts of a picture to watch, or not to "
            + "show.",
        features: [
            "kTwoDimensionalCartesianZone": "Its zones are polygons on the picture.",
            "kPerZoneSensitivity": "Each zone has its own sensitivity.",
            "kUserDefined": "The owner can draw zones.", "kFocusZones": "Some zones can look better than the rest.",
        ],
        attributes: [
            "maxUserDefinedZones": "How many zones the owner can draw.",
            "maxZones": "With those of the maker.", "triggers": "What to look for in each zone.",
            "sensitivityMax": "The most sensitive.",
            "sensitivity": "From 1 to ``sensitivityMax``, when the zones don't have their own.",
            "twoDCartesianMax": "The corner opposite to zero.",
        ],
        types: [
            "ZoneEventStoppedReasonEnum": .init(
                doc: "Why an event ended." + newer, name: "StoppedReason",
                values: ["kActionStopped": "Nothing moves anymore.", "kTimeout": "It was long enough."]),
            "ZoneEventTriggeredReasonEnum": .init(doc: "What happened." + newer, name: "TriggeredReason"),
            "ZoneSourceEnum": .init(
                doc: "Who drew a zone." + newer,
                values: [
                    "kMfg": .init("It can't change.", name: "manufacturer"), "kUser": "The owner.",
                ]),
            "ZoneTypeEnum": .init(
                doc: "A kind of zone." + newer, values: ["kTwoDCARTZone": .init(name: "twoDCartesian")]),
            "ZoneUseEnum": .init(
                doc: "What a zone is for." + newer,
                values: [
                    "kMotion": "To see what moves.", "kPrivacy": "Not to be shown: it is black.",
                    "kFocus": "To look better than the rest.",
                ]),
            "TwoDCartesianVertexStruct": .init(doc: "A corner of a zone, in pixels from the top left."),
            "TwoDCartesianZoneStruct": .init(
                doc: "A polygon on the picture.",
                fields: [
                    "name": .init(doc: "16 bytes at most."),
                    "vertices": .init(doc: "The sides can't cross. The last corner joins the first."),
                    "color": .init(doc: "How to show it in an app, as in CSS: `#RRGGBB` or `#RRGGBBAA`."),
                ]),
            "ZoneInformationStruct": .init(
                doc: "A zone.", fields: ["zoneType": .init(name: "kind"), "zoneSource": .init(name: "source")]),
            "ZoneTriggerControlStruct": .init(
                doc: "When to tell that something moves in a zone.",
                fields: [
                    "initialDuration": .init(doc: "How long an event lasts, at least."),
                    "augmentationDuration": .init(doc: "How much longer each time it still moves."),
                    "maxDuration": .init(doc: "How long it lasts, at most."),
                    "blindDuration": .init(doc: "Then it doesn't look for so long."),
                    "sensitivity": .init(doc: "From 1 to ``sensitivityMax``."),
                ]),
        ],
        commands: [
            "CreateTwoDCartesianZone": "Draws a zone.", "UpdateTwoDCartesianZone": "Draws a zone again.",
            "RemoveZone": "Forgets a zone that the owner drew.",
            "CreateOrUpdateTrigger": "Says when to tell that something moves in a zone.",
            "RemoveTrigger": "Doesn't tell that something moves in a zone anymore.",
        ],
        events: [
            "ZoneTriggered": .init("Something moves in a zone.", fields: ["zone": .init(name: "zoneID")]),
            "ZoneStopped": .init("Nothing moves in a zone anymore.", fields: ["zone": .init(name: "zoneID")]),
        ])

    // MARK: Chimes

    private static let chime = ClusterNotes(
        source: "Chime",
        doc: "Chime (device management cluster specification, section 11.8): what sounds when someone rings.",
        attributes: [
            "selectedChime": "The `id` of the sound to play.", "enabled": "Whether it may sound.",
        ],
        types: ["ChimeSoundStruct": .init(doc: "A sound.", fields: ["chimeID": .init(name: "id")])],
        commands: [
            "PlayChimeSound": .init(
                "Sounds, if it may.", fields: ["chimeID": .init(doc: "`nil` for ``selectedChime``.")])
        ],
        events: ["ChimeStartedPlaying": .init("It sounds." + provisional)])
}
