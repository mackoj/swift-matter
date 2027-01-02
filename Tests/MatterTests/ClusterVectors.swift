// Made by chip-tool, with Interop/run.sh vectors. Do not edit.

import MatterClusters

extension Vector {
    static let all = [
        messages, wakeOnLan, channel, targetNavigator, mediaPlayback, mediaInput, audioOutput, keypadInput,
        contentLauncher, applicationLauncher, applicationBasic, accountLogin, contentControl, contentAppObserver,
        zoneManagement, cameraAvStreamManagement, cameraAvSettingsUserLevelManagement, webRTCTransportProvider,
        webRTCTransportRequestor, pushAvStreamTransport, chime, wiFiNetworkManagement, threadBorderRouterManagement,
        threadNetworkDirectory, ecosystemInformation, commissionerControl, jointFabricDatastore,
        jointFabricAdministrator, tlsCertificateManagement, tlsClientManagement,
    ].flatMap(\.self)

    static let messages = [
        Vector(
            Messages.messages,
            "1615300010202122232425262728292a2b2c2d2e2f240103240210260375110100270406f2052a010000002c050574657874373606152600791101002c0106746578743130181526007c1101002c010674657874313318181815300010f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff240100240204260382110100270413f2052a010000002c05067465787432303606152600861101002c010674657874323318152600891101002c010674657874323618181818"
        ),
        Vector(Messages.messages, "1615300010202122232425262728292a2b2c2d2e2f240103240210340334042c050574657874351818"),
        Vector(
            Messages.activeMessageIDs, "161010101112131415161718191a1b1c1d1e1f1010202122232425262728292a2b2c2d2e2f18"),
        Vector(Messages.activeMessageIDs, "161010101112131415161718191a1b1c1d1e1f18"),
        Vector(
            Messages.PresentMessagesRequest.self,
            "15300010101112131415161718191a1b1c1d1e1f240102240208260374110100270405f2052a010000002c050574657874363606152600781101002c01057465787439181526007b1101002c0106746578743132181818"
        ),
        Vector(
            Messages.PresentMessagesRequest.self,
            "15300010101112131415161718191a1b1c1d1e1f240102240208340334042c0505746578743418"),
        Vector(
            Messages.CancelMessagesRequest.self,
            "1536001010101112131415161718191a1b1c1d1e1f1010202122232425262728292a2b2c2d2e2f1818"),
        Vector(Messages.CancelMessagesRequest.self, "1536001010101112131415161718191a1b1c1d1e1f1818"),
    ]

    static let wakeOnLan = [
        Vector(WakeOnLan.macAddress, "0c057465787431"),
        Vector(WakeOnLan.linkLocalAddress, "1010101112131415161718191a1b1c1d1e1f"),
    ]

    static let channel = [
        Vector(
            Channel.channelList,
            "161525002e0125012f012c020574657874342c030574657874352c040574657874362c05057465787437240600181525003601250137012c02067465787431322c03067465787431332c04067465787431342c05067465787431352406001818"
        ),
        Vector(Channel.channelList, "161525002e0125012f011818"),
        Vector(Channel.lineup, "152c000574657874322c010574657874332c0205746578743424030018"),
        Vector(Channel.lineup, "14"),
        Vector(
            Channel.currentChannel,
            "1525002e0125012f012c020574657874342c030574657874352c040574657874362c0505746578743724060018"),
        Vector(Channel.currentChannel, "14"),
        Vector(Channel.ChangeChannel.self, "152c0005746578743118"),
        Vector(Channel.ChangeChannelByNumber.self, "1525002d0125012e0118"),
        Vector(Channel.SkipChannel.self, "152100d3fe18"),
        Vector(
            Channel.GetProgramGuide.self,
            "1526007111010026017211010036021525003001250131012c020574657874362c030574657874372c040574657874382c05057465787439240602181525003801250139012c02067465787431342c03067465787431352c04067465787431362c050674657874313724060218183503250040012c01067465787432312c0206746578743232182404043605152c00067465787432352c010674657874323618152c00067465787432382c01067465787432391818300610e0e1e2e3e4e5e6e7e8e9eaebecedeeef18"
        ),
        Vector(Channel.GetProgramGuide.self, "1518"),
        Vector(
            Channel.RecordProgram.self,
            "152c0005746578743129013602152c000574657874342c0105746578743518152c000574657874372c010574657874381818300310909192939495969798999a9b9c9d9e9f18"
        ),
        Vector(
            Channel.RecordProgram.self,
            "152c0005746578743129013602152c000574657874342c010574657874351818300310606162636465666768696a6b6c6d6e6f18"),
        Vector(
            Channel.CancelRecordProgram.self,
            "152c0005746578743129013602152c000574657874342c0105746578743518152c000574657874372c010574657874381818300310909192939495969798999a9b9c9d9e9f18"
        ),
        Vector(
            Channel.CancelRecordProgram.self,
            "152c0005746578743129013602152c000574657874342c010574657874351818300310606162636465666768696a6b6c6d6e6f18"),
    ]

    static let targetNavigator = [
        Vector(TargetNavigator.targetList, "16152400022c0105746578743318152400052c010574657874361818"),
        Vector(TargetNavigator.targetList, "16152400022c010574657874331818"),
        Vector(TargetNavigator.currentTarget, "0401"),
        Vector(TargetNavigator.NavigateTarget.self, "152400012c0105746578743218"),
        Vector(TargetNavigator.NavigateTarget.self, "1524000118"),
    ]

    static let mediaPlayback = [
        Vector(MediaPlayback.currentState, "0401"),
        Vector(MediaPlayback.startTime, "0701f2052a01000000"),
        Vector(MediaPlayback.startTime, "14"),
        Vector(MediaPlayback.duration, "0701f2052a01000000"),
        Vector(MediaPlayback.duration, "14"),
        Vector(MediaPlayback.sampledPosition, "15270002f2052a01000000270103f2052a0100000018"),
        Vector(MediaPlayback.sampledPosition, "14"),
        Vector(MediaPlayback.playbackSpeed, "0a0000c03f"),
        Vector(MediaPlayback.seekRangeEnd, "0701f2052a01000000"),
        Vector(MediaPlayback.seekRangeEnd, "14"),
        Vector(MediaPlayback.seekRangeStart, "0701f2052a01000000"),
        Vector(MediaPlayback.seekRangeStart, "14"),
        Vector(
            MediaPlayback.activeAudioTrack, "152c0005746578743235012c00057465787434360104050406182c020574657874371818"),
        Vector(MediaPlayback.activeAudioTrack, "14"),
        Vector(
            MediaPlayback.availableAudioTracks,
            "16152c0005746578743235012c00057465787434360104050406182c020574657874371818152c0005746578743935012c00067465787431313601040c040d182c0206746578743134181818"
        ),
        Vector(MediaPlayback.availableAudioTracks, "14"),
        Vector(
            MediaPlayback.activeTextTrack, "152c0005746578743235012c00057465787434360104050406182c020574657874371818"),
        Vector(MediaPlayback.activeTextTrack, "14"),
        Vector(
            MediaPlayback.availableTextTracks,
            "16152c0005746578743235012c00057465787434360104050406182c020574657874371818152c0005746578743935012c00067465787431313601040c040d182c0206746578743134181818"
        ),
        Vector(MediaPlayback.availableTextTracks, "14"),
        Vector(MediaPlayback.availableCommands, "160671110100067211010018"),
        Vector(MediaPlayback.availableCommands, "14"),
        Vector(
            MediaPlayback.contentInfo,
            "152400022c010574657874332c020574657874342c030574657874352c040574657874362c050574657874372c060574657874382c070574657874392c080674657874313018"
        ),
        Vector(MediaPlayback.contentInfo, "14"),
        Vector(MediaPlayback.Rewind.self, "15280018"),
        Vector(MediaPlayback.Rewind.self, "1518"),
        Vector(MediaPlayback.FastForward.self, "15280018"),
        Vector(MediaPlayback.FastForward.self, "1518"),
        Vector(MediaPlayback.SkipForward.self, "15270001f2052a0100000018"),
        Vector(MediaPlayback.SkipBackward.self, "15270001f2052a0100000018"),
        Vector(MediaPlayback.Seek.self, "15270001f2052a0100000018"),
        Vector(MediaPlayback.ActivateAudioTrack.self, "152c0005746578743124010218"),
        Vector(MediaPlayback.ActivateTextTrack.self, "152c0005746578743118"),
    ]

    static let mediaInput = [
        Vector(
            MediaInput.inputList,
            "16152400022401032c020574657874342c0305746578743518152400072401082c020574657874392c03067465787431301818"),
        Vector(MediaInput.inputList, "16152400022401032c020574657874342c030574657874351818"),
        Vector(MediaInput.currentInput, "0401"),
        Vector(MediaInput.SelectInput.self, "1524000118"),
        Vector(MediaInput.RenameInput.self, "152400012c0105746578743218"),
    ]

    static let audioOutput = [
        Vector(AudioOutput.outputList, "16152400022401032c0205746578743418152400062401012c020574657874381818"),
        Vector(AudioOutput.outputList, "16152400022401032c020574657874341818"),
        Vector(AudioOutput.currentOutput, "0401"),
        Vector(AudioOutput.SelectOutput.self, "1524000118"),
        Vector(AudioOutput.RenameOutput.self, "152400012c0105746578743218"),
    ]

    static let keypadInput = [
        Vector(KeypadInput.SendKey.self, "1524000118")
    ]

    static let contentLauncher = [
        Vector(ContentLauncher.acceptHeader, "160c0574657874310c05746578743218"),
        Vector(ContentLauncher.acceptHeader, "160c05746578743118"),
        Vector(ContentLauncher.supportedStreamingProtocols, "0402"),
        Vector(ContentLauncher.movable, "08"),
        Vector(ContentLauncher.presets, "16152400022c0105746578743318152400052c010574657874361818"),
        Vector(ContentLauncher.presets, "16152400022c010574657874331818"),
        Vector(
            ContentLauncher.LaunchContent.self,
            "1535003600152400032c010574657874343602152c000574657874362c0105746578743718152c000574657874392c01067465787431301818181524000c2c01067465787431333602152c00067465787431352c010674657874313618152c00067465787431382c0106746578743139181818181829012c02067465787432313503270017f2052a0100000035012c00067465787432353601040804091824021c183602152c00067465787433303601040d040e1824022118152c0006746578743335360104000401182402261818182804250554012506550118"
        ),
        Vector(ContentLauncher.LaunchContent.self, "1535003600152400032c01057465787434181818280118"),
        Vector(
            ContentLauncher.LaunchURL.self,
            "152c000574657874312c0105746578743235022c0005746578743435012c000574657874362c0105746578743735022b0000000000000023402b010000000000002540240201181835022c00067465787431332c010674657874313435022b0000000000008030402b010000000000803140240200181835032c00067465787432302c010674657874323135022b0000000000008037402b010000000000803840240201181835042c00067465787432372c010674657874323835022b000000000000803e402b010000000000803f40240200181835052c00067465787433342c010674657874333535022b000000000000c042402b0100000000004043402402011818183503270029f2052a0100000035012c00067465787434333601040804091824022e183602152c00067465787434383601040d040e1824023318152c0006746578743533360104000401182402381818182c040674657874353736050c067465787435380c06746578743539182606ac1101002407012c080674657874363218"
        ),
        Vector(ContentLauncher.LaunchURL.self, "152c0005746578743118"),
        Vector(ContentLauncher.PlayPreset.self, "1524000118"),
    ]

    static let applicationLauncher = [
        Vector(ApplicationLauncher.catalogList, "16052d01052e0118"),
        Vector(ApplicationLauncher.catalogList, "16052d0118"),
        Vector(ApplicationLauncher.currentApp, "15350025002f012c01057465787434182501310118"),
        Vector(ApplicationLauncher.currentApp, "14"),
        Vector(
            ApplicationLauncher.LaunchApp.self,
            "15350025002e012c0105746578743318300110404142434445464748494a4b4c4d4e4f18"),
        Vector(ApplicationLauncher.LaunchApp.self, "1518"),
        Vector(ApplicationLauncher.StopApp.self, "15350025002e012c010574657874331818"),
        Vector(ApplicationLauncher.StopApp.self, "1518"),
        Vector(ApplicationLauncher.HideApp.self, "15350025002e012c010574657874331818"),
        Vector(ApplicationLauncher.HideApp.self, "1518"),
    ]

    static let applicationBasic = [
        Vector(ApplicationBasic.vendorName, "0c057465787431"),
        Vector(ApplicationBasic.vendorID, "052d01"),
        Vector(ApplicationBasic.applicationName, "0c057465787431"),
        Vector(ApplicationBasic.productID, "052d01"),
        Vector(ApplicationBasic.application, "1525002e012c0105746578743318"),
        Vector(ApplicationBasic.status, "0401"),
        Vector(ApplicationBasic.applicationVersion, "0c057465787431"),
        Vector(ApplicationBasic.allowedVendorList, "16052d01052e0118"),
        Vector(ApplicationBasic.allowedVendorList, "16052d0118"),
    ]

    static let accountLogin = [
        Vector(AccountLogin.GetSetupPIN.self, "152c0005746578743118"),
        Vector(AccountLogin.Login.self, "152c000574657874312c01057465787432270203f2052a0100000018"),
        Vector(AccountLogin.Login.self, "152c000574657874312c0105746578743218"),
        Vector(AccountLogin.Logout.self, "15270001f2052a0100000018"),
        Vector(AccountLogin.Logout.self, "1518"),
    ]

    static let contentControl = [
        Vector(ContentControl.enabled, "08"),
        Vector(
            ContentControl.onDemandRatings,
            "16152c000574657874322c0105746578743318152c000574657874352c010574657874361818"),
        Vector(ContentControl.onDemandRatings, "16152c000574657874321818"),
        Vector(ContentControl.onDemandRatingThreshold, "0c057465787431"),
        Vector(
            ContentControl.scheduledContentRatings,
            "16152c000574657874322c0105746578743318152c000574657874352c010574657874361818"),
        Vector(ContentControl.scheduledContentRatings, "16152c000574657874321818"),
        Vector(ContentControl.scheduledContentRatingThreshold, "0c057465787431"),
        Vector(ContentControl.screenDailyTime, "0671110100"),
        Vector(ContentControl.remainingScreenTime, "0671110100"),
        Vector(ContentControl.blockUnrated, "08"),
        Vector(
            ContentControl.blockChannelList,
            "161525002e0125012f01250230012c0305746578743518152500330125013401250235012c03067465787431301818"),
        Vector(ContentControl.blockChannelList, "1615340025012e0125022f011818"),
        Vector(ContentControl.blockApplicationList, "161525002e012c010574657874331815250031012c010574657874361818"),
        Vector(ContentControl.blockApplicationList, "161525002e012c010574657874331818"),
        Vector(
            ContentControl.blockContentTimeWindow,
            "161525002e01240108360215240005240106240207240308181524000a24010b24020c24030d1818181525003b01240104360215240012240113240214240315181524001724011824021924031a18181818"
        ),
        Vector(ContentControl.blockContentTimeWindow, "1615340024010436021524000424010524020624030718181818"),
        Vector(ContentControl.UpdatePIN.self, "152c000574657874312c0105746578743218"),
        Vector(ContentControl.AddBonusTime.self, "152c0005746578743126017211010018"),
        Vector(ContentControl.AddBonusTime.self, "1526017111010018"),
        Vector(ContentControl.SetScreenDailyTime.self, "1526007111010018"),
        Vector(ContentControl.SetOnDemandRatingThreshold.self, "152c0005746578743118"),
        Vector(ContentControl.SetScheduledContentRatingThreshold.self, "152c0005746578743118"),
        Vector(
            ContentControl.AddBlockChannels.self,
            "1536001525002e0125012f01250230012c0305746578743518152500330125013401250235012c0306746578743130181818"),
        Vector(ContentControl.AddBlockChannels.self, "15360015340025012e0125022f01181818"),
        Vector(ContentControl.RemoveBlockChannels.self, "153600052d01052e011818"),
        Vector(ContentControl.RemoveBlockChannels.self, "153600052d011818"),
        Vector(
            ContentControl.AddBlockApplications.self,
            "1536001525002e012c010574657874331815250031012c01057465787436181818"),
        Vector(ContentControl.AddBlockApplications.self, "1536001525002e012c01057465787433181818"),
        Vector(
            ContentControl.RemoveBlockApplications.self,
            "1536001525002e012c010574657874331815250031012c01057465787436181818"),
        Vector(ContentControl.RemoveBlockApplications.self, "1536001525002e012c01057465787433181818"),
        Vector(
            ContentControl.SetBlockContentTimeWindow.self,
            "15350025002e01240108360215240005240106240207240308181524000a24010b24020c24030d18181818"),
        Vector(ContentControl.SetBlockContentTimeWindow.self, "153500340024010436021524000424010524020624030718181818"),
        Vector(ContentControl.RemoveBlockContentTimeWindow.self, "153600052d01052e011818"),
        Vector(ContentControl.RemoveBlockContentTimeWindow.self, "153600052d011818"),
    ]

    static let contentAppObserver = [
        Vector(ContentAppObserver.ContentAppMessage.self, "152c000574657874312c0105746578743218"),
        Vector(ContentAppObserver.ContentAppMessage.self, "152c0105746578743118"),
    ]

    static let zoneManagement = [
        Vector(ZoneManagement.maxUserDefinedZones, "0401"),
        Vector(ZoneManagement.maxZones, "0401"),
        Vector(
            ZoneManagement.zones,
            "161525002e0124010024020035032c0005746578743624010136021525003501250136011815250038012501390118182c030674657874313418181525003c0124010024020035032c000674657874323024010036021525004301250144011815250046012501470118182c0306746578743238181818"
        ),
        Vector(ZoneManagement.zones, "161525002e012401002402001818"),
        Vector(
            ZoneManagement.triggers,
            "161525002e0126017311010026027411010026037511010026047611010024050718152500350126017a11010026027b11010026037c11010026047d11010024050e1818"
        ),
        Vector(ZoneManagement.triggers, "161525002e012601731101002602741101002603751101002604761101001818"),
        Vector(ZoneManagement.sensitivityMax, "0401"),
        Vector(ZoneManagement.sensitivity, "0401"),
        Vector(ZoneManagement.twoDCartesianMax, "1525002e0125012f0118"),
        Vector(
            ZoneManagement.CreateTwoDCartesianZone.self,
            "1535002c0005746578743224010036021525003101250132011815250034012501350118182c03067465787431301818"),
        Vector(
            ZoneManagement.CreateTwoDCartesianZone.self, "1535002c00057465787432240100360215250031012501320118181818"),
        Vector(
            ZoneManagement.UpdateTwoDCartesianZone.self,
            "1525002d0135012c0005746578743324010136021525003201250133011815250035012501360118182c03067465787431311818"),
        Vector(
            ZoneManagement.UpdateTwoDCartesianZone.self,
            "1525002d0135012c00057465787433240101360215250032012501330118181818"),
        Vector(ZoneManagement.RemoveZone.self, "1525002d0118"),
        Vector(
            ZoneManagement.CreateOrUpdateTrigger.self,
            "15350025002e012601731101002602741101002603751101002604761101002405071818"),
        Vector(
            ZoneManagement.CreateOrUpdateTrigger.self,
            "15350025002e012601731101002602741101002603751101002604761101001818"),
        Vector(ZoneManagement.RemoveTrigger.self, "1525002d0118"),
    ]

    static let cameraAvStreamManagement = [
        Vector(CameraAvStreamManagement.maxConcurrentEncoders, "0401"),
        Vector(CameraAvStreamManagement.maxEncodedPixelRate, "0671110100"),
        Vector(CameraAvStreamManagement.videoSensorParams, "1525002e0125012f01250230012503310118"),
        Vector(CameraAvStreamManagement.videoSensorParams, "1525002e0125012f012502300118"),
        Vector(CameraAvStreamManagement.nightVisionUsesInfrared, "08"),
        Vector(CameraAvStreamManagement.minViewportResolution, "1525002e0125012f0118"),
        Vector(
            CameraAvStreamManagement.rateDistortionTradeOffPoints,
            "161524000235012500300125013101182602761101001815240000350125003601250137011826027c1101001818"),
        Vector(
            CameraAvStreamManagement.rateDistortionTradeOffPoints, "161524000235012500300125013101182602761101001818"),
        Vector(CameraAvStreamManagement.maxContentBufferSize, "0671110100"),
        Vector(
            CameraAvStreamManagement.microphoneCapabilities,
            "1524000236010401040018360206751101000676110100183603040704081818"),
        Vector(CameraAvStreamManagement.microphoneCapabilities, "1524000236010401183602067411010018360304051818"),
        Vector(
            CameraAvStreamManagement.speakerCapabilities,
            "1524000236010401040018360206751101000676110100183603040704081818"),
        Vector(CameraAvStreamManagement.speakerCapabilities, "1524000236010401183602067411010018360304051818"),
        Vector(CameraAvStreamManagement.twoWayTalkSupport, "0401"),
        Vector(
            CameraAvStreamManagement.snapshotCapabilities,
            "1615350025002f01250130011825013101240200280329041815350025003701250138011825013901240200280329041818"),
        Vector(CameraAvStreamManagement.snapshotCapabilities, "1615350025002f0125013001182501310124020028031818"),
        Vector(CameraAvStreamManagement.maxNetworkBandwidth, "0671110100"),
        Vector(CameraAvStreamManagement.currentFrameRate, "052d01"),
        Vector(CameraAvStreamManagement.hdrModeEnabled, "08"),
        Vector(CameraAvStreamManagement.supportedStreamUsages, "160401040218"),
        Vector(CameraAvStreamManagement.supportedStreamUsages, "16040118"),
        Vector(
            CameraAvStreamManagement.allocatedVideoStreams,
            "161525002e0124010324020025033101250432013505250034012501350118350625003701250138011826077d11010026087e11010025093b01290a280b240c121815250040012401012402022503430125044401350525004601250147011835062500490125014a011826078f11010026089011010025094d01290a280b240c241818"
        ),
        Vector(
            CameraAvStreamManagement.allocatedVideoStreams,
            "161525002e0124010324020025033101250432013505250034012501350118350625003701250138011826077d11010026087e11010025093b01240c101818"
        ),
        Vector(
            CameraAvStreamManagement.allocatedAudioStreams,
            "161525002e0124010324020024030526047611010026057711010024060824070918152500370124010024020124030e26047f1101002605801101002406112407121818"
        ),
        Vector(
            CameraAvStreamManagement.allocatedAudioStreams,
            "161525002e012401032402002403052604761101002605771101002406082407091818"),
        Vector(
            CameraAvStreamManagement.allocatedSnapshotStreams,
            "161525002e01240101250230013503250032012501330118350425003501250136011824050b24060c280729082809290a181525003e01240101250240013503250042012501430118350425004501250146011824051b24061c280729082809290a1818"
        ),
        Vector(
            CameraAvStreamManagement.allocatedSnapshotStreams,
            "161525002e01240101250230013503250032012501330118350425003501250136011824050b24060c280729081818"),
        Vector(CameraAvStreamManagement.streamUsagePriorities, "160401040218"),
        Vector(CameraAvStreamManagement.streamUsagePriorities, "16040118"),
        Vector(CameraAvStreamManagement.softRecordingPrivacyModeEnabled, "08"),
        Vector(CameraAvStreamManagement.softLivestreamPrivacyModeEnabled, "08"),
        Vector(CameraAvStreamManagement.hardPrivacyModeOn, "08"),
        Vector(CameraAvStreamManagement.nightVision, "0401"),
        Vector(CameraAvStreamManagement.nightVisionIllumination, "0401"),
        Vector(CameraAvStreamManagement.viewport, "1525002e0125012f01250230012503310118"),
        Vector(CameraAvStreamManagement.speakerMuted, "08"),
        Vector(CameraAvStreamManagement.speakerVolumeLevel, "0401"),
        Vector(CameraAvStreamManagement.speakerMaxLevel, "0401"),
        Vector(CameraAvStreamManagement.speakerMinLevel, "0401"),
        Vector(CameraAvStreamManagement.microphoneMuted, "08"),
        Vector(CameraAvStreamManagement.microphoneVolumeLevel, "0401"),
        Vector(CameraAvStreamManagement.microphoneMaxLevel, "0401"),
        Vector(CameraAvStreamManagement.microphoneMinLevel, "0401"),
        Vector(CameraAvStreamManagement.microphoneAGCEnabled, "08"),
        Vector(CameraAvStreamManagement.imageRotation, "052d01"),
        Vector(CameraAvStreamManagement.imageFlipHorizontal, "08"),
        Vector(CameraAvStreamManagement.imageFlipVertical, "08"),
        Vector(CameraAvStreamManagement.localVideoRecordingEnabled, "08"),
        Vector(CameraAvStreamManagement.localSnapshotRecordingEnabled, "08"),
        Vector(CameraAvStreamManagement.statusLightEnabled, "08"),
        Vector(CameraAvStreamManagement.statusLightBrightness, "0401"),
        Vector(CameraAvStreamManagement.imageRotationDiscreteAngles, "052d01"),
        Vector(
            CameraAvStreamManagement.AudioStreamAllocate.self, "1524000124010024020326037411010026047511010024050618"),
        Vector(CameraAvStreamManagement.AudioStreamDeallocate.self, "1525002d0118"),
        Vector(
            CameraAvStreamManagement.VideoStreamAllocate.self,
            "1524000124010225022f01250330013504250032012501330118350525003501250136011826067b11010026077c110100250839012909280a18"
        ),
        Vector(
            CameraAvStreamManagement.VideoStreamAllocate.self,
            "1524000124010225022f01250330013504250032012501330118350525003501250136011826067b11010026077c1101002508390118"
        ),
        Vector(CameraAvStreamManagement.VideoStreamModify.self, "1525002d012901280218"),
        Vector(CameraAvStreamManagement.VideoStreamModify.self, "1525002d0118"),
        Vector(CameraAvStreamManagement.VideoStreamDeallocate.self, "1525002d0118"),
        Vector(
            CameraAvStreamManagement.SnapshotStreamAllocate.self,
            "1524000125012e01350225003001250131011835032500330125013401182404092905280618"),
        Vector(
            CameraAvStreamManagement.SnapshotStreamAllocate.self,
            "1524000125012e013502250030012501310118350325003301250134011824040918"),
        Vector(CameraAvStreamManagement.SnapshotStreamModify.self, "1525002d012901280218"),
        Vector(CameraAvStreamManagement.SnapshotStreamModify.self, "1525002d0118"),
        Vector(CameraAvStreamManagement.SnapshotStreamDeallocate.self, "1525002d0118"),
        Vector(CameraAvStreamManagement.SetStreamPriorities.self, "153600040104021818"),
        Vector(CameraAvStreamManagement.SetStreamPriorities.self, "15360004011818"),
        Vector(CameraAvStreamManagement.CaptureSnapshot.self, "1525002d01350125002f01250130011818"),
        Vector(CameraAvStreamManagement.CaptureSnapshot.self, "153400350125002e0125012f011818"),
    ]

    static let cameraAvSettingsUserLevelManagement = [
        Vector(CameraAvSettingsUserLevelManagement.mptzPosition, "152100d2fe2101d1fe24020418"),
        Vector(CameraAvSettingsUserLevelManagement.mptzPosition, "1518"),
        Vector(CameraAvSettingsUserLevelManagement.maxPresets, "0401"),
        Vector(
            CameraAvSettingsUserLevelManagement.mptzPresets,
            "16152400022c0105746578743335022100cffe2101cefe2402071818152400092c010674657874313035022100c8fe2101c7fe24020e181818"
        ),
        Vector(CameraAvSettingsUserLevelManagement.mptzPresets, "16152400022c010574657874333502181818"),
        Vector(
            CameraAvSettingsUserLevelManagement.dptzStreams,
            "161525002e0135012500300125013101250232012503330118181525003501350125003701250138012502390125033a01181818"),
        Vector(
            CameraAvSettingsUserLevelManagement.dptzStreams, "161525002e01350125003001250131012502320125033301181818"),
        Vector(CameraAvSettingsUserLevelManagement.zoomMax, "0401"),
        Vector(CameraAvSettingsUserLevelManagement.tiltMin, "01d3fe"),
        Vector(CameraAvSettingsUserLevelManagement.tiltMax, "01d3fe"),
        Vector(CameraAvSettingsUserLevelManagement.panMin, "01d3fe"),
        Vector(CameraAvSettingsUserLevelManagement.panMax, "01d3fe"),
        Vector(CameraAvSettingsUserLevelManagement.movementState, "0401"),
        Vector(CameraAvSettingsUserLevelManagement.MPTZSetPosition.self, "152100d3fe2101d2fe24020318"),
        Vector(CameraAvSettingsUserLevelManagement.MPTZSetPosition.self, "1518"),
        Vector(CameraAvSettingsUserLevelManagement.MPTZRelativeMove.self, "152100d3fe2101d2fe2002fd18"),
        Vector(CameraAvSettingsUserLevelManagement.MPTZRelativeMove.self, "1518"),
        Vector(CameraAvSettingsUserLevelManagement.MPTZMoveToPreset.self, "1524000118"),
        Vector(CameraAvSettingsUserLevelManagement.MPTZSavePreset.self, "152400012c0105746578743218"),
        Vector(CameraAvSettingsUserLevelManagement.MPTZSavePreset.self, "152c0105746578743118"),
        Vector(CameraAvSettingsUserLevelManagement.MPTZRemovePreset.self, "1524000118"),
        Vector(
            CameraAvSettingsUserLevelManagement.DPTZSetViewport.self,
            "1525002d01350125002f012501300125023101250332011818"),
        Vector(CameraAvSettingsUserLevelManagement.DPTZRelativeMove.self, "1525002d012101d2fe2102d1fe2003fc18"),
        Vector(CameraAvSettingsUserLevelManagement.DPTZRelativeMove.self, "1525002d0118"),
    ]

    static let webRTCTransportProvider = [
        Vector(
            WebRTCTransportProvider.currentSessions,
            "161525002e01270103f2052a010000002502300124030125043201250533012906360705350105360118360805370105380118181525003a0127010ff2052a0100000025023c0124030125043e0125053f0129063607054101054201183608054301054401181818"
        ),
        Vector(
            WebRTCTransportProvider.currentSessions, "161525002e01270103f2052a01000000250230012403013404340529061818"),
        Vector(
            WebRTCTransportProvider.SolicitOffer.self,
            "1524000125012e0125022f012503300136041536000c0574657874360c057465787437182c010574657874382c0205746578743925033601181536000c067465787431320c06746578743133182c01067465787431342c020674657874313525033c0118182c05067465787431372906350725004001300120505152535455565758595a5b5c5d5e5f606162636465666768696a6b6c6d6e6f30020860616263646566671836080543010544011836090545010546011818"
        ),
        Vector(WebRTCTransportProvider.SolicitOffer.self, "1524000125012e0118"),
        Vector(
            WebRTCTransportProvider.ProvideOffer.self,
            "1525002d012c0105746578743224020325033001250431012505320136061536000c0574657874380c057465787439182c01067465787431302c020674657874313125033801181536000c067465787431340c06746578743135182c01067465787431362c020674657874313725033e0118182c07067465787431392908350925004201300120707172737475767778797a7b7c7d7e7f808182838485868788898a8b8c8d8e8f300208808182838485868718360a05450105460118360b0547010548011818"
        ),
        Vector(WebRTCTransportProvider.ProvideOffer.self, "1534002c0105746578743124020225032f0118"),
        Vector(WebRTCTransportProvider.ProvideAnswer.self, "1525002d012c0105746578743218"),
        Vector(
            WebRTCTransportProvider.ProvideICECandidates.self,
            "1525002d013601152c000574657874332c010574657874342502310118152c000574657874372c0105746578743825023501181818"
        ),
        Vector(WebRTCTransportProvider.ProvideICECandidates.self, "1525002d013601152c0005746578743334013402181818"),
        Vector(WebRTCTransportProvider.EndSession.self, "1525002d0124010218"),
    ]

    static let webRTCTransportRequestor = [
        Vector(
            WebRTCTransportRequestor.currentSessions,
            "161525002e01270103f2052a010000002502300124030125043201250533012906360705350105360118360805370105380118181525003a0127010ff2052a0100000025023c0124030125043e0125053f0129063607054101054201183608054301054401181818"
        ),
        Vector(
            WebRTCTransportRequestor.currentSessions, "161525002e01270103f2052a01000000250230012403013404340529061818"),
        Vector(
            WebRTCTransportRequestor.Offer.self,
            "1525002d012c0105746578743236021536000c0574657874340c057465787435182c010574657874362c0205746578743725033401181536000c067465787431300c06746578743131182c01067465787431322c020674657874313325033a0118182c030674657874313518"
        ),
        Vector(WebRTCTransportRequestor.Offer.self, "1525002d012c0105746578743218"),
        Vector(WebRTCTransportRequestor.Answer.self, "1525002d012c0105746578743218"),
        Vector(
            WebRTCTransportRequestor.ICECandidates.self,
            "1525002d013601152c000574657874332c010574657874342502310118152c000574657874372c0105746578743825023501181818"
        ),
        Vector(WebRTCTransportRequestor.ICECandidates.self, "1525002d013601152c0005746578743334013402181818"),
        Vector(WebRTCTransportRequestor.End.self, "1525002d0124010218"),
    ]

    static let pushAvStreamTransport = [
        Vector(PushAvStreamTransport.supportedFormats, "161524000024010018152400002401001818"),
        Vector(PushAvStreamTransport.supportedFormats, "16152400002401001818"),
        Vector(
            PushAvStreamTransport.currentConnections,
            "161525002e0124010135022400012501320125023301250334012c0405746578743935052400033601152500390124010e181525003c01240111181824021235032500400125014101260286110100250343011825044401182406003507240000350124000225014a0125024b012403202c0406746578743333290718182608931101003609152c00067465787433372501520118152c0006746578743430250155011818360a152c00067465787434332501580118152c000674657874343625015b01181818181525005d0124010035022400002501610125026201250363012c040674657874353635052400023601152500680124013d181525006b012401401818240241350325006f01250170012602b511010025037201182504730118240600350724000035012400012501790125027a0124034f2c0406746578743830280718182608c21101003609152c00067465787438342501810118152c0006746578743837250184011818360a152c00067465787439302501870118152c000674657874393325018a011818181818"
        ),
        Vector(PushAvStreamTransport.currentConnections, "161525002e012401011818"),
        Vector(
            PushAvStreamTransport.AllocatePushTransport.self,
            "15350024000225012f0125023001250331012c0405746578743635052400003601152500360124010b18152500390124010e181824020f350325003d0125013e012602831101002503400118250441011824060035072400003501240002250147012502480124031d2c0406746578743330280718182608901101003609152c000674657874333425014f0118152c0006746578743337250152011818360a152c00067465787434302501550118152c00067465787434332501580118181818"
        ),
        Vector(
            PushAvStreamTransport.AllocatePushTransport.self,
            "15350024000225032f012c040574657874343505240002182406003507240000181818"),
        Vector(PushAvStreamTransport.DeallocatePushTransport.self, "1525002d0118"),
        Vector(
            PushAvStreamTransport.ModifyPushTransport.self,
            "1525002d0135012400032501300125023101250332012c0405746578743735052400013601152500370124010c181525003a0124010f1818240210350325003e0125013f012602841101002503410118250442011824060035072400003501240000250148012502490124031e2c0406746578743331290718182608911101003609152c00067465787433352501500118152c0006746578743338250153011818360a152c00067465787434312501560118152c00067465787434342501590118181818"
        ),
        Vector(
            PushAvStreamTransport.ModifyPushTransport.self,
            "1525002d013501240003250330012c040574657874353505240003182406003507240000181818"),
        Vector(PushAvStreamTransport.SetTransportStatus.self, "1525002d0124010018"),
        Vector(PushAvStreamTransport.SetTransportStatus.self, "15340024010118"),
        Vector(
            PushAvStreamTransport.ManuallyTriggerTransport.self,
            "1525002d01240102350225003001250131012602761101002503330118300320808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f18"
        ),
        Vector(PushAvStreamTransport.ManuallyTriggerTransport.self, "1525002d0124010218"),
        Vector(PushAvStreamTransport.FindTransport.self, "1525002d0118"),
        Vector(PushAvStreamTransport.FindTransport.self, "15340018"),
    ]

    static let chime = [
        Vector(Chime.installedChimeSounds, "16152400022c0105746578743318152400052c010574657874361818"),
        Vector(Chime.installedChimeSounds, "16152400022c010574657874331818"),
        Vector(Chime.selectedChime, "0401"),
        Vector(Chime.enabled, "08"),
        Vector(Chime.PlayChimeSound.self, "1524000118"),
        Vector(Chime.PlayChimeSound.self, "1518"),
    ]

    static let wiFiNetworkManagement = [
        Vector(WiFiNetworkManagement.ssid, "1020101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f"),
        Vector(WiFiNetworkManagement.ssid, "14"),
        Vector(WiFiNetworkManagement.passphraseSurrogate, "0701f2052a01000000"),
        Vector(WiFiNetworkManagement.passphraseSurrogate, "14"),
    ]

    static let threadBorderRouterManagement = [
        Vector(ThreadBorderRouterManagement.borderRouterName, "0c057465787431"),
        Vector(ThreadBorderRouterManagement.borderAgentID, "1010101112131415161718191a1b1c1d1e1f"),
        Vector(ThreadBorderRouterManagement.threadVersion, "052d01"),
        Vector(ThreadBorderRouterManagement.interfaceEnabled, "08"),
        Vector(ThreadBorderRouterManagement.activeDatasetTimestamp, "0701f2052a01000000"),
        Vector(ThreadBorderRouterManagement.activeDatasetTimestamp, "14"),
        Vector(ThreadBorderRouterManagement.pendingDatasetTimestamp, "0701f2052a01000000"),
        Vector(ThreadBorderRouterManagement.pendingDatasetTimestamp, "14"),
        Vector(
            ThreadBorderRouterManagement.SetActiveDatasetRequest.self,
            "15300020101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f270102f2052a0100000018"),
        Vector(
            ThreadBorderRouterManagement.SetActiveDatasetRequest.self,
            "15300020101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f18"),
        Vector(
            ThreadBorderRouterManagement.SetPendingDatasetRequest.self,
            "15300020101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f18"),
    ]

    static let threadNetworkDirectory = [
        Vector(ThreadNetworkDirectory.preferredExtendedPanID, "10081011121314151617"),
        Vector(ThreadNetworkDirectory.preferredExtendedPanID, "14"),
        Vector(
            ThreadNetworkDirectory.threadNetworks,
            "161530000820212223242526272c0105746578743325023001270305f2052a01000000181530000870717273747576772c010574657874382502350127030af2052a010000001818"
        ),
        Vector(
            ThreadNetworkDirectory.threadNetworks,
            "161530000820212223242526272c0105746578743325023001270305f2052a010000001818"),
        Vector(ThreadNetworkDirectory.threadNetworkTableSize, "0401"),
        Vector(
            ThreadNetworkDirectory.AddNetwork.self,
            "15300020101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f18"),
        Vector(ThreadNetworkDirectory.RemoveNetwork.self, "15300008101112131415161718"),
        Vector(ThreadNetworkDirectory.GetOperationalDataset.self, "15300008101112131415161718"),
    ]

    static let ecosystemInformation = [
        Vector(
            EcosystemInformation.deviceDirectory,
            "16152c00057465787432270103f2052a01000000250230012503310136041526007711010025013401181526007a11010025013701181836050c067465787431320c067465787431331827060ef2052a0100000018152c0006746578743136270111f2052a0100000025023e0125033f0136041526008511010025014201181526008811010025014501181836050c067465787432360c067465787432371827061cf2052a010000001818"
        ),
        Vector(
            EcosystemInformation.deviceDirectory,
            "161525022e0125032f0136041526007511010025013201181836050c05746578743718270608f2052a010000001818"),
        Vector(
            EcosystemInformation.locationDirectory,
            "16152c0005746578743235012c000574657874342101cffe24020618270207f2052a0100000018152c0005746578743935012c00067465787431312101c8fe24020d1827020ef2052a010000001818"
        ),
        Vector(
            EcosystemInformation.locationDirectory,
            "16152c0005746578743235012c000574657874343401340218270205f2052a010000001818"),
    ]

    static let commissionerControl = [
        Vector(CommissionerControl.supportedDeviceCategories, "0401"),
        Vector(
            CommissionerControl.RequestCommissioningApproval.self,
            "15270001f2052a0100000025012e0125022f012c0305746578743418"),
        Vector(CommissionerControl.RequestCommissioningApproval.self, "15270001f2052a0100000025012e0125022f0118"),
        Vector(CommissionerControl.CommissionNode.self, "15270001f2052a0100000025012e0118"),
    ]

    static let jointFabricDatastore = [
        Vector(
            JointFabricDatastore.anchorRootCA, "1020101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f"),
        Vector(JointFabricDatastore.anchorNodeID, "0701f2052a01000000"),
        Vector(JointFabricDatastore.anchorVendorID, "052d01"),
        Vector(JointFabricDatastore.friendlyName, "0c057465787431"),
        Vector(
            JointFabricDatastore.groupKeySetList,
            "161525002e01240100300210404142434445464748494a4b4c4d4e4f270305f2052a01000000300410606162636465666768696a6b6c6d6e6f270507f2052a01000000300610808182838485868788898a8b8c8d8e8f270709f2052a01000000181525003701240100300210d0d1d2d3d4d5d6d7d8d9dadbdcdddedf27030ef2052a01000000300410f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff270510f2052a01000000300610101112131415161718191a1b1c1d1e1f270712f2052a010000001818"
        ),
        Vector(JointFabricDatastore.groupKeySetList, "161525002e012401003402340334043405340634071818"),
        Vector(
            JointFabricDatastore.groupList,
            "1615270002f2052a010000002c010574657874332502300125033101250432012405051815270009f2052a010000002c01067465787431302502370125033801250439012405041818"
        ),
        Vector(JointFabricDatastore.groupList, "1615270002f2052a010000002c010574657874333402340334042405011818"),
        Vector(
            JointFabricDatastore.nodeList,
            "1615270002f2052a010000002c010574657874333502240001260176110100240207181815270009f2052a010000002c0106746578743130350224000026017d11010024020e181818"
        ),
        Vector(
            JointFabricDatastore.nodeList, "1615270002f2052a010000002c010574657874333502240001260176110100240207181818"),
        Vector(
            JointFabricDatastore.adminList,
            "1615270002f2052a010000002c0105746578743325023001300320505152535455565758595a5b5c5d5e5f606162636465666768696a6b6c6d6e6f1815270007f2052a010000002c0105746578743825023501300320a0a1a2a3a4a5a6a7a8a9aaabacadaeafb0b1b2b3b4b5b6b7b8b9babbbcbdbebf1818"
        ),
        Vector(
            JointFabricDatastore.adminList,
            "1615270002f2052a010000002c0105746578743325023001300320505152535455565758595a5b5c5d5e5f606162636465666768696a6b6c6d6e6f1818"
        ),
        Vector(JointFabricDatastore.status, "1524000226017311010024020418"),
        Vector(
            JointFabricDatastore.endpointGroupIDList,
            "1615270002f2052a0100000025012f0125023001350324000226017711010024020818181527000af2052a010000002501370125023801350324000226017f110100240210181818"
        ),
        Vector(
            JointFabricDatastore.endpointGroupIDList,
            "1615270002f2052a0100000025012f01250230013503240002260177110100240208181818"),
        Vector(
            JointFabricDatastore.endpointBindingList,
            "1615270002f2052a0100000025012f01250230013503270106f2052a01000000250233012503340126047911010018350424000326017c11010024020d18181527000ff2052a0100000025013c0125023d013503270113f2052a01000000250240012503410126048611010018350424000026018911010024021a181818"
        ),
        Vector(
            JointFabricDatastore.endpointBindingList,
            "1615270002f2052a0100000025012f01250230013503183504240003260178110100240209181818"),
        Vector(
            JointFabricDatastore.nodeKeySetList,
            "1615270002f2052a0100000025012f013502240001260176110100240207181815270009f2052a0100000025013601350224000026017d11010024020e181818"
        ),
        Vector(
            JointFabricDatastore.nodeKeySetList, "1615270002f2052a0100000025012f013502240001260176110100240207181818"),
        Vector(
            JointFabricDatastore.nodeACLList,
            "1615270002f2052a0100000025012f01350224010324020136030707f2052a010000000708f2052a010000001836041526007a1101002501370126027c110100181526007e11010025013b012602801101001818183503240002260183110100240214181815270016f2052a010000002501430135022401032402033603071bf2052a01000000071cf2052a010000001836041526008e11010025014b01260290110100181526009211010025014f012602941101001818183503240002260197110100240228181818"
        ),
        Vector(
            JointFabricDatastore.nodeACLList,
            "1615270002f2052a0100000025012f0135022401032402013403340418350324000026017911010024020a181818"),
        Vector(
            JointFabricDatastore.nodeEndpointList,
            "161525002e01270103f2052a010000002c02057465787434181525003201270107f2052a010000002c020574657874381818"),
        Vector(JointFabricDatastore.nodeEndpointList, "161525002e01270103f2052a010000002c020574657874341818"),
        Vector(
            JointFabricDatastore.AddKeySet.self,
            "15350025002e01240100300210404142434445464748494a4b4c4d4e4f270305f2052a01000000300410606162636465666768696a6b6c6d6e6f270507f2052a01000000300610808182838485868788898a8b8c8d8e8f270709f2052a010000001818"
        ),
        Vector(JointFabricDatastore.AddKeySet.self, "15350025002e012401003402340334043405340634071818"),
        Vector(
            JointFabricDatastore.UpdateKeySet.self,
            "15350025002e01240100300210404142434445464748494a4b4c4d4e4f270305f2052a01000000300410606162636465666768696a6b6c6d6e6f270507f2052a01000000300610808182838485868788898a8b8c8d8e8f270709f2052a010000001818"
        ),
        Vector(JointFabricDatastore.UpdateKeySet.self, "15350025002e012401003402340334043405340634071818"),
        Vector(JointFabricDatastore.RemoveKeySet.self, "1525002d0118"),
        Vector(JointFabricDatastore.AddGroup.self, "1525002d012c0105746578743225022f01250330012504310124050418"),
        Vector(JointFabricDatastore.AddGroup.self, "1525002d012c0105746578743234023403340424050518"),
        Vector(JointFabricDatastore.UpdateGroup.self, "1525002d012c0105746578743225022f01250330012504310124050418"),
        Vector(JointFabricDatastore.UpdateGroup.self, "1525002d013401340234033404340518"),
        Vector(JointFabricDatastore.RemoveGroup.self, "1525002d0118"),
        Vector(
            JointFabricDatastore.AddAdmin.self,
            "15270001f2052a010000002c0105746578743225022f01300320404142434445464748494a4b4c4d4e4f505152535455565758595a5b5c5d5e5f18"
        ),
        Vector(
            JointFabricDatastore.UpdateAdmin.self,
            "15270001f2052a010000002c01057465787432300220303132333435363738393a3b3c3d3e3f404142434445464748494a4b4c4d4e4f18"
        ),
        Vector(JointFabricDatastore.UpdateAdmin.self, "15270001f2052a0100000018"),
        Vector(JointFabricDatastore.RemoveAdmin.self, "15270001f2052a0100000018"),
        Vector(JointFabricDatastore.AddPendingNode.self, "15270001f2052a010000002c0105746578743218"),
        Vector(JointFabricDatastore.RefreshNode.self, "15270001f2052a0100000018"),
        Vector(JointFabricDatastore.UpdateNode.self, "15270001f2052a010000002c0105746578743218"),
        Vector(JointFabricDatastore.RemoveNode.self, "15270001f2052a0100000018"),
        Vector(JointFabricDatastore.UpdateEndpointForNode.self, "1525002d01270102f2052a010000002c0205746578743318"),
        Vector(JointFabricDatastore.AddGroupIDToEndpointForNode.self, "15270001f2052a0100000025012e0125022f0118"),
        Vector(JointFabricDatastore.RemoveGroupIDFromEndpointForNode.self, "15270001f2052a0100000025012e0125022f0118"),
        Vector(
            JointFabricDatastore.AddBindingToEndpointForNode.self,
            "15270001f2052a0100000025012e013502270104f2052a0100000025023101250332012604771101001818"),
        Vector(JointFabricDatastore.AddBindingToEndpointForNode.self, "15270001f2052a0100000025012e0135021818"),
        Vector(JointFabricDatastore.RemoveBindingFromEndpointForNode.self, "1525002d0125012e01270203f2052a0100000018"),
        Vector(
            JointFabricDatastore.AddACLToNode.self,
            "15270001f2052a01000000350124010524020236030705f2052a010000000706f2052a01000000183604152600781101002501350126027a110100181526007c1101002501390126027e11010018181818"
        ),
        Vector(JointFabricDatastore.AddACLToNode.self, "15270001f2052a010000003501240105240202340334041818"),
        Vector(JointFabricDatastore.RemoveACLFromNode.self, "1525002d01270102f2052a0100000018"),
    ]

    static let jointFabricAdministrator = [
        Vector(JointFabricAdministrator.administratorFabricIndex, "0401"),
        Vector(JointFabricAdministrator.administratorFabricIndex, "14"),
        Vector(
            JointFabricAdministrator.AddICAC.self,
            "15300020101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f18"),
        Vector(
            JointFabricAdministrator.OpenJointCommissioningWindow.self,
            "1525002d01300120202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f25022f01260374110100300420505152535455565758595a5b5c5d5e5f606162636465666768696a6b6c6d6e6f18"
        ),
        Vector(JointFabricAdministrator.AnnounceJointFabricAdministrator.self, "1525002d0118"),
    ]

    static let tlsCertificateManagement = [
        Vector(TlsCertificateManagement.maxRootCertificates, "0401"),
        Vector(
            TlsCertificateManagement.provisionedRootCertificates,
            "161525002e01300120303132333435363738393a3b3c3d3e3f404142434445464748494a4b4c4d4e4f181525003101300120606162636465666768696a6b6c6d6e6f707172737475767778797a7b7c7d7e7f1818"
        ),
        Vector(TlsCertificateManagement.provisionedRootCertificates, "161525002e011818"),
        Vector(TlsCertificateManagement.maxClientCertificates, "0401"),
        Vector(
            TlsCertificateManagement.provisionedClientCertificates,
            "161525002e01300120303132333435363738393a3b3c3d3e3f404142434445464748494a4b4c4d4e4f36021010404142434445464748494a4b4c4d4e4f1010505152535455565758595a5b5c5d5e5f18181525003301300120808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f36021010909192939495969798999a9b9c9d9e9f1010a0a1a2a3a4a5a6a7a8a9aaabacadaeaf181818"
        ),
        Vector(TlsCertificateManagement.provisionedClientCertificates, "161525002e011818"),
        Vector(
            TlsCertificateManagement.ProvisionRootCertificate.self,
            "15300020101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f25012e0118"),
        Vector(
            TlsCertificateManagement.ProvisionRootCertificate.self,
            "15300020101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f340118"),
        Vector(TlsCertificateManagement.FindRootCertificate.self, "1525002d0118"),
        Vector(TlsCertificateManagement.FindRootCertificate.self, "15340018"),
        Vector(
            TlsCertificateManagement.LookupRootCertificate.self,
            "15300020101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f18"),
        Vector(TlsCertificateManagement.RemoveRootCertificate.self, "1525002d0118"),
        Vector(
            TlsCertificateManagement.ClientCSR.self,
            "15300020101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f25012e0118"),
        Vector(
            TlsCertificateManagement.ClientCSR.self,
            "15300020101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f340118"),
        Vector(
            TlsCertificateManagement.ProvisionClientCertificate.self,
            "1525002d01300120202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f36021010303132333435363738393a3b3c3d3e3f1010404142434445464748494a4b4c4d4e4f1818"
        ),
        Vector(
            TlsCertificateManagement.ProvisionClientCertificate.self,
            "1525002d01300120202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f36021010303132333435363738393a3b3c3d3e3f1818"
        ),
        Vector(TlsCertificateManagement.FindClientCertificate.self, "1525002d0118"),
        Vector(TlsCertificateManagement.FindClientCertificate.self, "15340018"),
        Vector(
            TlsCertificateManagement.LookupClientCertificate.self,
            "15300020101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f18"),
        Vector(TlsCertificateManagement.RemoveClientCertificate.self, "1525002d0118"),
    ]

    static let tlsClientManagement = [
        Vector(TlsClientManagement.maxProvisioned, "0401"),
        Vector(
            TlsClientManagement.provisionedEndpoints,
            "161525002e01300120303132333435363738393a3b3c3d3e3f404142434445464748494a4b4c4d4e4f250230012503310125043201240507181525003501300120a0a1a2a3a4a5a6a7a8a9aaabacadaeafb0b1b2b3b4b5b6b7b8b9babbbcbdbebf25023701250338012504390124050e1818"
        ),
        Vector(
            TlsClientManagement.provisionedEndpoints,
            "161525002e01300120303132333435363738393a3b3c3d3e3f404142434445464748494a4b4c4d4e4f250230012503310134042405061818"
        ),
        Vector(
            TlsClientManagement.ProvisionEndpoint.self,
            "15300020101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f25012e0125022f01250330012504310118"
        ),
        Vector(
            TlsClientManagement.ProvisionEndpoint.self,
            "15300020101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f25012e0125022f013403340418"),
        Vector(TlsClientManagement.FindEndpoint.self, "1525002d0118"),
        Vector(TlsClientManagement.RemoveEndpoint.self, "1525002d0118"),
    ]
}
