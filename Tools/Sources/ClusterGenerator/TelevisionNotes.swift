extension Generator {
    /// What a television, a speaker or a box does, and the apps that it runs.
    static let television = [
        messages, wakeOnLan, lowPower, channel, targetNavigator, mediaPlayback, mediaInput, audioOutput, keypadInput,
        contentLauncher, applicationLauncher, applicationBasic, accountLogin, contentControl, contentAppObserver,
    ]

    private static let provisional = " Provisional in Matter 1.6.1 itself, so it can still change."
    private static let newer = " Others may come from a newer device."
    private static let appData = FieldNote(doc: "For the app, which says what it means.")

    // MARK: Messages

    private static let messages = ClusterNotes(
        source: "Messages",
        doc: "Messages (application cluster specification, section 1.16): what a device shows to the people near it.",
        features: [
            "kReceivedConfirmation": "It can ask a person to confirm.",
            "kConfirmationResponse": "It can offer a choice of answers.",
            "kConfirmationReply": "It can take an answer in free text.",
            "kProtectedMessages": "It can ask for a password before it shows a message.",
        ],
        attributes: [
            "messages": "Those that wait or are shown. A device may keep back those of other controllers, for privacy.",
            "activeMessageIDs": "Those that are shown now.",
        ],
        types: [
            "FutureMessagePreferenceEnum": .init(
                doc: "What a person thinks of more messages like this one." + newer,
                values: ["kBanned": "No message at all, like this one or not."]),
            "MessagePriorityEnum": .init(doc: "Which messages to show first, when they don't all fit." + newer),
            "MessageControlBitmap": .init(
                doc: "What a message asks for." + newer,
                values: [
                    "kConfirmationRequired": "A person has to confirm.",
                    "kResponseRequired": "A person has to choose an answer.",
                    "kReplyMessage": "A person can answer in free text.",
                    "kMessageConfirmed": "A person has confirmed already, maybe on another device.",
                    "kMessageProtected": "It is shown after a password.",
                ]),
            "MessageStruct": .init(
                doc: "What to show, and when.",
                fields: [
                    "messageID": .init(doc: "16 bytes, different for each message."),
                    "startTime": .init(doc: "`nil` for now."),
                    "duration": .init(doc: "In milliseconds. `nil` until something changes."),
                    "messageText": .init(doc: "256 bytes at most."),
                    "responses": .init(doc: "The answers to choose from."),
                ]),
            "MessageResponseOptionStruct": .init(
                doc: "An answer to choose.",
                fields: [
                    "messageResponseID": .init(doc: "Different for each answer.", name: "id"),
                    "label": .init(doc: "Such as `Yes`: 32 bytes at most."),
                ]),
        ],
        fields: [
            "messageID": .init(doc: "16 bytes, different for each message."),
            "startTime": .init(doc: "`nil` for now."),
            "duration": .init(doc: "In milliseconds. `nil` until something changes."),
            "messageText": .init(doc: "256 bytes at most."),
            "responses": .init(doc: "The answers to choose from."),
        ],
        commands: [
            "PresentMessagesRequest": "Shows a message, or puts it in the queue.",
            "CancelMessagesRequest": "Takes messages away, shown or not.",
        ],
        events: [
            "MessageQueued": "A message came.", "MessagePresented": "A message is shown.",
            "MessageComplete": .init(
                "A person confirmed a message, or its time is over.",
                fields: [
                    "responseID": .init(doc: "The answer that was chosen."),
                    "reply": .init(doc: "What a person wrote."),
                ]),
        ])

    // MARK: Power

    private static let wakeOnLan = ClusterNotes(
        source: "WakeOnLan",
        doc:
            "Wake on LAN (application cluster specification, section 1.12): how to wake a device that is off, with a magic "
            + "packet.",
        attributes: [
            "MACAddress": "12 hexadecimal digits, without separators.",
            "linkLocalAddress": .init("The 16 bytes of an IPv6 address." + provisional),
        ])

    private static let lowPower = ClusterNotes(
        source: "LowPower",
        doc: "Low Power (application cluster specification, section 1.11): puts a device to sleep.",
        commands: ["Sleep": "Goes to sleep. ``WakeOnLan`` can wake it."])

    // MARK: Channels

    private static let channel = ClusterNotes(
        source: "Channel",
        doc: "Channel (application cluster specification, section 6.6): the channels of a television, and its guide.",
        features: [
            "kChannelList": "It lists its channels.", "kLineupInfo": "It names a list of channels kept elsewhere.",
            "kElectronicGuide": "It has a program guide.", "kRecordProgram": "It can record.",
        ],
        attributes: ["currentChannel": "`nil` when it isn't tuned to any, such as in an app."],
        types: [
            "ChannelTypeEnum": .init(doc: "Where a channel comes from." + newer, values: ["kOTT": "The internet."]),
            "LineupInfoTypeEnum": .init(
                doc: "A kind of list of channels." + newer,
                values: ["kMSO": "That of an operator with several networks."]),
            "StatusEnum": .init(
                doc: "How a change of channel went." + newer,
                values: [
                    "kMultipleMatches": "Several channels match as well.", "kNoMatches": "No channel matches.",
                ]),
            "RecordingFlagBitmap": .init(
                doc: "What is recorded, or will be." + newer, name: "Recording",
                values: [
                    "kScheduled": "It will be recorded.", "kRecordSeries": "So will the whole series.",
                    "kRecorded": "It is recorded, and can be played.",
                ]),
            "ChannelInfoStruct": .init(
                doc: "A channel. Its two numbers are zero when it goes by its ``identifier``.",
                fields: [
                    "majorNumber": .init(doc: "13 for the channel 13.1."),
                    "minorNumber": .init(doc: "1 for the channel 13.1, and 0 for the channel 256."),
                    "callSign": .init(doc: "Such as `PBS`."),
                    "affiliateCallSign": .init(doc: "That of the local station, such as `KCTS`."),
                ]),
            "LineupInfoStruct": .init(
                doc: "A list of channels that another service keeps. Its first three values tell which.",
                fields: [
                    "lineupInfoType": .init(name: "type"), "postalCode": .init(doc: "Where the device is."),
                ]),
            "ProgramStruct": .init(
                doc: "A program of the guide.",
                fields: [
                    "identifier": .init(doc: "Different for each program, on all the channels."),
                    "subtitle": .init(doc: "Such as the name of the episode."),
                    "audioLanguages": .init(doc: "Tags of RFC 5646, such as `fr`."),
                    "ratings": .init(doc: "Who it is for, in the words of the country."),
                    "thumbnailUrl": .init(name: "thumbnailURL"), "posterArtUrl": .init(name: "posterArtURL"),
                    "dvbiUrl": .init(name: "dvbiURL"),
                    "releaseDate": .init(doc: "In the form of ISO 8601, such as `2026` or `2026-10-04`."),
                    "parentalGuidanceText": .init(doc: "Why it has these ``ratings``."),
                    "recordingFlag": .init(name: "recording"), "categoryList": .init(name: "categories"),
                    "castList": .init(name: "cast"), "externalIDList": .init(name: "externalIDs"),
                ]),
            "ProgramCategoryStruct": .init(
                doc: "What a program is about.",
                fields: ["category": .init(doc: "Such as `News`."), "subCategory": .init(doc: "Such as `Local`.")]),
            "SeriesInfoStruct": .init(doc: "Where a program is in its series."),
            "ProgramCastStruct": .init(
                doc: "Someone who made a program, or plays in it.",
                fields: ["role": .init(doc: "Such as `Director`.")]),
            "PageTokenStruct": .init(
                doc: "Which page of the guide to get.",
                fields: [
                    "limit": .init(doc: "How many programs at most."),
                    "after": .init(doc: "The page starts after this place, which only the device understands."),
                    "before": .init(doc: "The page ends before this place, which only the device understands."),
                ]),
            "ChannelPagingStruct": .init(
                doc: "The pages around the one that came.",
                fields: [
                    "previousToken": .init(doc: "`nil` for the first page.", name: "previous"),
                    "nextToken": .init(doc: "`nil` for the last page.", name: "next"),
                ]),
            "AdditionalInfoStruct": .init(doc: "A name of something in another catalog, and the name of the catalog."),
            "ProgramGuideResponse": .init(
                doc: "A page of the guide.", fields: ["programList": .init(name: "programs")]),
        ],
        fields: [
            "programIdentifier": .init(doc: "The ``Program/identifier`` of the program."),
            "externalIDList": .init(name: "externalIDs"), "data": appData,
        ],
        commands: [
            "ChangeChannel": .init(
                "Goes to the channel with this name.",
                fields: [
                    "match": .init(
                        doc: "An identifier, a call sign, a name or a number, whatever the case of its letters.")
                ]),
            "ChangeChannelByNumber": "Goes to the channel with this number.",
            "SkipChannel": .init(
                "Goes some channels up or down.", fields: ["count": .init(doc: "Negative to go down.")]),
            "GetProgramGuide": .init(
                "Gets what is on.",
                fields: [
                    "startTime": .init(doc: "Programs that start from here."),
                    "endTime": .init(doc: "Programs that end before this."),
                    "channelList": .init(doc: "All the channels without it.", name: "channels"),
                    "pageToken": .init(name: "page"),
                    "recordingFlag": .init(doc: "Only those that are recorded so.", name: "recording"),
                ]),
            "RecordProgram": "Records a program, or its series.",
            "CancelRecordProgram": "Doesn't record a program, or its series.",
        ])

    private static let targetNavigator = ClusterNotes(
        source: "TargetNavigator",
        doc: "Target Navigator (application cluster specification, section 6.11): the places of an app to go to.",
        attributes: [
            "targetList": "The places, such as the settings or the search.",
            "currentTarget": "The `identifier` of the one that is shown, or 255.",
        ],
        types: [
            "StatusEnum": .init(
                doc: "How a move went." + newer,
                values: [
                    "kTargetNotFound": "There is no such place.", "kNotAllowed": "Not now.",
                ]),
            "TargetInfoStruct": .init(doc: "A place of an app.", fields: ["identifier": .init(doc: "Below 255.")]),
        ],
        commands: [
            "NavigateTarget": .init(
                "Goes to a place.",
                fields: ["target": .init(doc: "The ``TargetInfo/identifier`` of the place."), "data": appData])
        ],
        events: [
            "TargetUpdated": .init("The places changed, or the one that is shown did.", fields: ["data": appData])
        ])

    // MARK: Playing

    private static let mediaPlayback = ClusterNotes(
        source: "MediaPlayback",
        doc:
            "Media Playback (application cluster specification, section 6.10): plays and pauses. Times are in "
            + "milliseconds from the start of the media.",
        features: [
            "kAdvancedSeek": "It can go to any time.", "kVariableSpeed": "It can go faster, slower or backwards.",
            "kTextTracks": "It has subtitles.", "kAudioTracks": "It has several sounds, such as languages.",
            "kAudioAdvance": "It can be heard at another speed than the normal one.",
        ],
        attributes: [
            "currentState": "Playing too while it goes forward or backwards.",
            "startTime": "When a broadcast started. `nil` for something else, such as a film on demand.",
            "duration": "In milliseconds. `nil` when it isn't known, such as for a live stream.",
            "sampledPosition":
                "Where it was at some time. Now it is there plus the time since then, times ``playbackSpeed``.",
            "playbackSpeed": "1 for normal, 0 for paused, and negative for backwards.",
            "seekRangeEnd":
                "The furthest time to go to, in milliseconds. `nil` for now, in a broadcast, and otherwise if it can't go forward.",
            "seekRangeStart": "The earliest time to go to, in milliseconds. `nil` if it can't go back.",
            "activeAudioTrack": "`nil` when there is none.",
            "availableAudioTracks": "`nil` when there are none.",
            "activeTextTrack": "`nil` when no subtitles are shown.",
            "availableTextTracks": "`nil` when there are none.",
            "availableCommands": .init("What the media allows now." + provisional, type: "CommandID"),
            "contentInfo": .init("What is playing." + provisional),
        ],
        types: [
            "CharacteristicEnum": .init(
                doc: "What a track is for." + newer,
                values: [
                    "kForcedSubtitles": "What can't be understood without it, such as another language.",
                    "kDescribesVideo": "It tells what is to be seen.",
                    "kEasyToRead": "Its words are simple.",
                    "kFrameBased": "It may only be played at the normal speed.",
                    "kCaption": "It writes the sounds too, for those who don't hear.",
                    "kSubtitle": "It writes what is said.",
                    "kSupplementary": "It goes with another track.",
                    "kEnhancedAudioIntelligibility": "Speech is easier to hear in it.",
                ]),
            "MediaType": .init(doc: "A kind of media." + newer),
            "PlaybackStateEnum": .init(
                doc: "What the player does." + newer, values: ["kBuffering": "It will play once it has enough."]),
            "StatusEnum": .init(
                doc: "How a command went." + newer,
                values: [
                    "kInvalidStateForCommand": "Not now: there is nothing to pause, for example.",
                    "kNotAllowed": "The media doesn't allow it.", "kNotActive": "Nothing is playing.",
                    "kSpeedOutOfRange": "It can't go faster.", "kSeekOutOfRange": "There is no such time.",
                ]),
            "TrackAttributesStruct": .init(
                doc: "What a track is.",
                fields: ["languageCode": .init(doc: "A tag of RFC 5646, such as `fr`.")]),
            "TrackStruct": .init(
                doc: "Subtitles, or a sound.",
                fields: ["trackAttributes": .init(name: "attributes")]),
            "ContentInfoStruct": .init(
                doc: "What is playing." + provisional,
                fields: [
                    "provider": .init(doc: "Who it comes from.")
                ]),
            "PlaybackPositionStruct": .init(
                doc: "Where the media was at some time.",
                fields: ["position": .init(doc: "In milliseconds. `nil` when it isn't known.")]),
        ],
        fields: [
            "trackID": .init(doc: "The ``Track/id`` of the track."),
            "audioAdvanceUnmuted": .init(doc: "Whether to hear it meanwhile."),
            "deltaPositionMilliseconds": .init(doc: "In milliseconds.", name: "milliseconds"),
        ],
        commands: [
            "Play": "Plays, at the normal speed.", "Pause": "Stays where it is.",
            "Stop": "Ends. What is shown then depends on the app.", "StartOver": "Plays from the start.",
            "Previous": "Plays what came before.", "Next": "Plays what comes next.",
            "Rewind": "Goes backwards, and faster each time.", "FastForward": "Goes forward, and faster each time.",
            "SkipForward": "Jumps forward, to the end at most.", "SkipBackward": "Jumps back, to the start at most.",
            "Seek": .init("Goes to a time.", fields: ["position": .init(doc: "In milliseconds from the start.")]),
            "ActivateAudioTrack": .init(
                "Chooses a sound.",
                fields: [
                    "audioOutputIndex": .init(doc: "Where to play it: an `index` of ``AudioOutput/outputList``.")
                ]),
            "ActivateTextTrack": "Shows these subtitles.", "DeactivateTextTrack": "Shows no subtitles.",
        ],
        events: [
            "StateChanged": .init(
                "An attribute changed. What is `nil` there is zero here.",
                fields: [
                    "duration": .init(doc: "In milliseconds."), "data": appData,
                    "seekRangeEnd": .init(doc: "In milliseconds."), "seekRangeStart": .init(doc: "In milliseconds."),
                    "audioAdvanceUnmuted": .init(doc: "Whether it is heard at another speed than the normal one."),
                ])
        ])

    // MARK: Inputs and outputs

    private static let mediaInput = ClusterNotes(
        source: "MediaInput",
        doc: "Media Input (application cluster specification, section 6.9): the sockets that a picture can come from.",
        features: ["kNameUpdates": "They can be renamed."],
        attributes: ["currentInput": "The `index` of the one that is shown."],
        types: [
            "InputTypeEnum": .init(
                doc: "A kind of socket." + newer, values: ["kInternal": "None: the device itself."]),
            "InputInfoStruct": .init(
                doc: "A socket.",
                fields: [
                    "index": .init(doc: "Different for each socket."), "name": .init(doc: "Such as `HDMI 1`."),
                    "description": .init(doc: "What the owner calls it, such as `Living room console`."),
                ]),
        ],
        fields: ["index": .init(doc: "The ``InputInfo/index`` of the socket.")],
        commands: [
            "SelectInput": "Shows what comes from this socket.",
            "ShowInputStatus": "Shows the list of the sockets on the screen.",
            "HideInputStatus": "Takes the list off the screen.", "RenameInput": "Gives a name to a socket.",
        ])

    private static let audioOutput = ClusterNotes(
        source: "AudioOutput",
        doc: "Audio Output (application cluster specification, section 6.5): where the sound goes.",
        features: ["kNameUpdates": "They can be renamed."],
        attributes: ["currentOutput": "The `index` of the one that plays."],
        types: [
            "OutputTypeEnum": .init(
                doc: "A kind of output." + newer, values: ["kBT": .init(name: "bluetooth")]),
            "OutputInfoStruct": .init(
                doc: "Somewhere the sound can go.", fields: ["index": .init(doc: "Different for each output.")]),
        ],
        fields: ["index": .init(doc: "The ``OutputInfo/index`` of the output.")],
        commands: ["SelectOutput": "Plays there.", "RenameOutput": "Gives a name to an output."])

    private static let keypadInput = ClusterNotes(
        source: "KeypadInput",
        doc: "Keypad Input (application cluster specification, section 6.8): the keys of a remote control.",
        features: [
            "kNavigationKeyCodes": "The arrows, the menus, and the keys to select and go back.",
            "kLocationKeys": "The keys of places, such as the settings.", "kNumberKeys": "The digits.",
        ],
        types: [
            "CECKeyCodeEnum": .init(
                doc: "A key, with its number in HDMI CEC." + newer,
                values: [
                    "kExit": "Back.", "kNumber11": .init(name: "number11"),
                    "kNumbers1": .init(name: "number1"), "kNumbers2": .init(name: "number2"),
                    "kNumbers3": .init(name: "number3"), "kNumbers4": .init(name: "number4"),
                    "kNumbers5": .init(name: "number5"), "kNumbers6": .init(name: "number6"),
                    "kNumbers7": .init(name: "number7"), "kNumbers8": .init(name: "number8"),
                    "kNumbers9": .init(name: "number9"),
                    "kPower": "On or off: ``powerOnFunction`` and ``powerOffFunction`` do only one.",
                ]),
            "StatusEnum": .init(
                doc: "How a key went." + newer,
                values: [
                    "kUnsupportedKey": "The device doesn't have this key.",
                    "kInvalidKeyInCurrentState": "This key does nothing now.",
                ]),
        ],
        commands: ["SendKey": "Presses a key."])

    // MARK: Apps

    private static let contentLauncher = ClusterNotes(
        source: "ContentLauncher",
        doc: "Content Launcher (application cluster specification, section 6.7): finds something and plays it.",
        features: [
            "kContentSearch": "It can search.", "kURLPlayback": "It can play an address.",
            "kAdvancedSeek": "It can start anywhere.", "kTextTracks": "It has subtitles.",
            "kAudioTracks": "It has several sounds, such as languages.",
            "kContentReplication": "What it plays can go to another device.",
            "kContentQueueing": "It can play one thing after another.",
            "kPresets": "It remembers some things to play.",
        ],
        attributes: [
            "acceptHeader": "The types of media that it plays, such as `video/mp4`.",
            "movable": .init("Whether what plays can go to another device." + provisional),
            "presets": .init("What it remembers." + provisional),
        ],
        types: [
            "MetricTypeEnum": .init(
                doc: "The unit of a size." + newer, values: ["kPercentage": "Of the size of the screen."]),
            "ParameterEnum": .init(
                doc: "What to search by." + newer, name: "ParameterKind",
                values: [
                    "kActor": "A name.", "kChannel": "Such as `PBS`.",
                    "kCharacter": "Someone who doesn't exist, such as Snow White.", "kDirector": "A name.",
                    "kEvent": "Such as a match.", "kFranchise": "Films and series of one world.",
                    "kGenre": "Such as comedy.", "kLeague": "Such as NCAA.",
                    "kPopularity": "What many people watch.", "kProvider": "The service to play it with.",
                    "kSport": "Such as football.", "kSportsTeam": "A name.",
                    "kType": .init(
                        "`Movie`, `MovieSeries`, `TVSeries`, `TVSeason`, `TVEpisode`, `Trailer`, `SportsEvent`, "
                            + "`LiveEvent` or `Video`."),
                    "kVideo": "A title.", "kSeason": "A number.", "kEpisode": "A number.",
                    "kAny": "Any of the others.",
                ]),
            "QueueTypeEnum": .init(
                doc: "When to play something, if something plays already." + newer,
                values: [
                    "kReplace": "Now.", "kNext": "After what plays.", "kLast": "After all that waits.",
                ]),
            "StatusEnum": .init(
                doc: "How it went." + newer,
                values: [
                    "kURLNotAvailable": "The device can't reach the address.",
                    "kAuthFailed": "The address asks for an account.",
                    "kAccountMismatch": "The other device has another account.",
                ]),
            "SupportedProtocolsBitmap": .init(doc: "How media can be streamed." + newer),
            "DimensionStruct": .init(doc: "A size."),
            "ContentAppInfo": .init(
                doc: "What an app plays, for the same app on another device.",
                fields: [
                    "contentAppVendorID": .init(name: "vendorID", type: "VendorID"),
                    "contentAppProductID": .init(name: "productID"), "data": appData,
                ]),
            "LaunchUrlInfo": .init(
                doc: "What plays from an address.", name: "LaunchURLInfo",
                fields: [
                    "data": appData, "contentType": .init(doc: "Such as `video/mp4`."),
                    "contentHeaders": .init(doc: "The HTTP headers to send."),
                    "offsetMillisecs": .init(doc: "Where to start, in milliseconds.", name: "offsetMilliseconds"),
                    "nextUrl": .init(name: "nextURL"),
                ]),
            "ReplicationInfo": .init(
                doc: "What plays, for another device to play it. One of the two.",
                fields: ["launchUrlInfo": .init(name: "launchURLInfo")]),
            "TrackPreferenceStruct": .init(
                doc: "A track that the person likes.",
                fields: [
                    "languageCode": .init(doc: "A tag of RFC 5646, such as `fr`."),
                    "characteristics": .init(type: "MediaPlayback.Characteristic"),
                    "audioOutputIndex": .init(doc: "Where to play it: an `index` of ``AudioOutput/outputList``."),
                ]),
            "PlaybackPreferencesStruct": .init(
                doc: "How to play.",
                fields: ["playbackPosition": .init(doc: "Where to start, in milliseconds.")]),
            "AdditionalInfoStruct": .init(doc: "A name of something in another catalog, and the name of the catalog."),
            "ParameterStruct": .init(
                doc: "Something to search by.", name: "Parameter",
                fields: [
                    "value": .init(doc: "Such as the name of an actor."), "externalIDList": .init(name: "externalIDs"),
                ]),
            "ContentSearchStruct": .init(
                doc: "What to search.",
                fields: ["parameterList": .init(doc: "It must match all of them.", name: "parameters")]),
            "StyleInformationStruct": .init(
                doc: "How a part of the player looks.",
                fields: ["color": .init(doc: "As in CSS: `#RRGGBB` or `#RRGGBBAA`.")]),
            "BrandingInformationStruct": .init(
                doc: "How the player looks.",
                fields: [
                    "providerName": .init(doc: "Who the media comes from."),
                    "splash": .init(doc: "When nothing plays."), "waterMark": .init(name: "watermark"),
                ]),
            "ContentPresetStruct": .init(
                doc: "Something to play that the device remembers.",
                fields: ["presetID": .init(name: "id"), "presetName": .init(name: "name")]),
        ],
        fields: [
            "data": appData,
            "contentAppVendorID": .init(doc: "The app to use." + provisional, type: "VendorID"),
            "contentAppProductID": .init(doc: "The app to use." + provisional),
            "contentType": .init(doc: "Such as `video/mp4`." + provisional),
            "contentHeaders": .init(doc: "The HTTP headers to send." + provisional),
            "offsetMillisecs": .init(
                doc: "Where to start, in milliseconds." + provisional, name: "offsetMilliseconds"),
            "queueType": .init(doc: "When to play it." + provisional),
            "nextUrl": .init(doc: "What to play after it." + provisional, name: "nextURL"),
        ],
        commands: [
            "LaunchContent": .init(
                "Searches, and plays what it finds.",
                fields: [
                    "autoPlay": .init(doc: "Whether to play the best match at once, and not show the matches."),
                    "useCurrentContext": .init(doc: "Whether what plays now says what is meant, such as the series."),
                ]),
            "LaunchURL": .init(
                "Plays an address.",
                fields: [
                    "contentURL": .init(doc: "It starts with `https`."),
                    "displayString": .init(doc: "What to call it on the screen."),
                ]),
            "ContentReplicationRequest": .init("Asks for what plays, to play it on another device." + provisional),
            "PlayPreset": .init("Plays something that the device remembers." + provisional),
        ],
        events: ["ContentReplication": .init("What played went to another device, or couldn't." + provisional)])

    private static let application = FieldNote(
        doc: "`nil` for the app of the endpoint.", type: "ApplicationBasic.Application")

    private static let applicationLauncher = ClusterNotes(
        source: "ApplicationLauncher",
        doc: "Application Launcher (application cluster specification, section 6.4): starts and stops apps.",
        features: [
            "kApplicationPlatform": "It runs any app of its ``catalogList``, and not only that of its endpoint."
        ],
        attributes: [
            "catalogList": .init("Where its apps come from. 0 is for the DIAL registry.", type: "VendorID"),
            "currentApp": "`nil` when none is in front.",
        ],
        types: [
            "StatusEnum": .init(
                doc: "How it went." + newer,
                values: [
                    "kAppNotAvailable": "The device doesn't have this app.", "kSystemBusy": "The device can't now.",
                    "kPendingUserApproval": "Someone has to allow the download.",
                ]),
            "ApplicationEPStruct": .init(
                doc: "An app, and the endpoint that stands for it.", name: "ApplicationEndpoint",
                fields: ["application": .init(type: "ApplicationBasic.Application")]),
        ],
        fields: ["application": application, "data": appData],
        commands: [
            "LaunchApp": "Starts an app, or puts it in front.", "StopApp": "Stops an app.",
            "HideApp": "Puts an app away, which may still run.",
        ])

    private static let applicationBasic = ClusterNotes(
        source: "ApplicationBasic",
        doc: "Application Basic (application cluster specification, section 6.3): what an app is.",
        attributes: [
            "productID": "The number that its maker gave to it.",
            "allowedVendorList": "Whose controllers may use it without asking.",
        ],
        types: [
            "ApplicationStatusEnum": .init(
                doc: "What an app is doing." + newer,
                values: [
                    "kActiveVisibleFocus": "It is seen, and gets the keys.", "kActiveHidden": "It runs, out of sight.",
                    "kActiveVisibleNotFocus": "It is seen, and doesn't get the keys.",
                ]),
            "ApplicationStruct": .init(
                doc: "An app, by its name in a catalog.",
                fields: [
                    "catalogVendorID": .init(
                        doc: "Who keeps the catalog. 0 is for the DIAL registry.", type: "VendorID"),
                    "applicationID": .init(doc: "Different for each app of the catalog."),
                ]),
        ])

    private static let accountLogin = ClusterNotes(
        source: "AccountLogin",
        doc: "Account Login (application cluster specification, section 6.2): who uses an app.",
        fields: [
            "tempAccountIdentifier": .init(
                doc: "What stands for the account, for a while: 16 characters at least.",
                name: "temporaryAccountIdentifier"),
            "setupPIN": .init(doc: "8 digits at least."),
            "node": .init(doc: "The node of the person."),
        ],
        commands: [
            "GetSetupPIN": "Asks for the passcode of a node which has the same account. Empty when it hasn't.",
            "Login": "Uses the account of a node, whose passcode shows that it may.",
            "Logout": "Leaves the account.",
        ],
        events: ["LoggedOut": .init("Someone left.", fields: ["node": .init(doc: "`nil` when it isn't known.")])])

    private static let contentControl = ClusterNotes(
        source: "ContentControl",
        doc:
            "Content Control (application cluster specification, section 6.13): what may be watched, and how long."
            + provisional,
        features: [
            "kScreenTime": "It limits the time of each day.", "kPINManagement": "Its settings are behind a code.",
            "kBlockUnrated": "It can refuse what has no rating.",
            "kOnDemandContentRating": "It limits the rating of films and series.",
            "kScheduledContentRating": "It limits the rating of what is broadcast.",
            "kBlockChannels": "It can refuse channels.", "kBlockApplications": "It can refuse apps.",
            "kBlockContentTimeWindow": "It can refuse everything at some hours.",
        ],
        attributes: [
            "enabled": "Whether the limits apply.",
            "onDemandRatings": "The ratings of films and series in this country.",
            "onDemandRatingThreshold": "From this rating, films and series are refused.",
            "scheduledContentRatings": "The ratings of what is broadcast in this country.",
            "scheduledContentRatingThreshold": "From this rating, what is broadcast is refused.",
            "screenDailyTime": "How long is allowed each day.", "remainingScreenTime": "How long is left today.",
            "blockUnrated": "Whether what has no rating is refused.",
            "blockChannelList": "The channels that are refused.", "blockApplicationList": "The apps that are refused.",
            "blockContentTimeWindow": "When everything is refused.",
        ],
        types: [
            "DayOfWeekBitmap": .init(doc: "Days of the week."),
            "TimePeriodStruct": .init(
                doc: "A part of a day.", fields: ["endMinute": .init(doc: "59 with the hour 23 for midnight.")]),
            "TimeWindowStruct": .init(
                doc: "When everything is refused.",
                fields: [
                    "timeWindowIndex": .init(doc: "`nil` for a new one: the device chooses.", name: "index"),
                    "dayOfWeek": .init(doc: "One day.", name: "day"), "timePeriod": .init(name: "periods"),
                ]),
            "AppInfoStruct": .init(
                doc: "An app, by its name in a catalog.",
                fields: [
                    "catalogVendorID": .init(
                        doc: "Who keeps the catalog. 0 is for the DIAL registry.", type: "VendorID")
                ]),
            "BlockChannelStruct": .init(
                doc: "A channel that is refused.",
                fields: ["blockChannelIndex": .init(doc: "`nil` for a new one: the device chooses.", name: "index")]),
            "RatingNameStruct": .init(
                doc: "A rating.",
                fields: ["ratingName": .init(name: "name"), "ratingNameDesc": .init(name: "description")]),
        ],
        fields: [
            "PINCode": .init(doc: "6 characters at most. Those who may manage the device can do without."),
            "rating": .init(doc: "The name of one of the ratings of the device."),
        ],
        commands: [
            "UpdatePIN": "Changes the code.", "ResetPIN": "Asks for a new code, which the device draws.",
            "Enable": "Makes the limits apply.", "Disable": "Makes the limits not apply.",
            "AddBonusTime": "Gives more time today.",
            "SetScreenDailyTime": .init(
                "Says how long is allowed each day.", fields: ["screenTime": .init(doc: "A day at most.")]),
            "BlockUnratedContent": "Refuses what has no rating.",
            "UnblockUnratedContent": "Doesn't refuse what has no rating.",
            "SetOnDemandRatingThreshold": "Refuses films and series from this rating.",
            "SetScheduledContentRatingThreshold": "Refuses what is broadcast from this rating.",
            "AddBlockChannels": "Refuses channels.",
            "RemoveBlockChannels": .init(
                "Doesn't refuse channels anymore.",
                fields: ["channelIndexes": .init(doc: "The ``BlockChannel/index`` of each.")]),
            "AddBlockApplications": "Refuses apps.", "RemoveBlockApplications": "Doesn't refuse apps anymore.",
            "SetBlockContentTimeWindow": "Refuses everything at some hours.",
            "RemoveBlockContentTimeWindow": .init(
                "Doesn't refuse everything at these hours anymore.",
                fields: ["timeWindowIndexes": .init(doc: "The ``TimeWindow/index`` of each.")]),
        ],
        events: [
            "RemainingScreenTimeExpired": "No time is left today.",
            "EnteringBlockContentTimeWindow": "Everything is refused from now.",
        ])

    private static let contentAppObserver = ClusterNotes(
        source: "ContentAppObserver",
        doc:
            "Content App Observer (application cluster specification, section 6.12): what an app of a television says to "
            + "the app of a phone.",
        types: [
            "StatusEnum": .init(
                doc: "How it went." + newer, values: ["kUnexpectedData": "The app doesn't understand the message."])
        ],
        commands: [
            "ContentAppMessage": .init(
                "Sends a message, which only the two apps understand.",
                fields: ["encodingHint": .init(doc: "How to read the message.")])
        ])
}
