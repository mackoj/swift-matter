import Matter
import MatterClusters

/// Reads the clusters of media, cameras, network gear and certificates, and returns those that are there.
func readMediaClusters(of node: MatterNode) async throws -> Set<ClusterID> {
    var reader = ClusterReader(reports: Array(try await node.read([AttributePath()])))
    try reader.read(Messages.self, Messages.messages, Messages.activeMessageIDs)
    try reader.read(WakeOnLan.self, WakeOnLan.macAddress, WakeOnLan.linkLocalAddress)
    try reader.read(Channel.self, Channel.channelList, Channel.lineup, Channel.currentChannel)
    try reader.read(TargetNavigator.self, TargetNavigator.targetList, TargetNavigator.currentTarget)
    try reader.read(
        MediaPlayback.self, MediaPlayback.currentState, MediaPlayback.startTime, MediaPlayback.duration,
        MediaPlayback.sampledPosition, MediaPlayback.playbackSpeed, MediaPlayback.seekRangeEnd,
        MediaPlayback.seekRangeStart, MediaPlayback.activeAudioTrack, MediaPlayback.availableAudioTracks,
        MediaPlayback.activeTextTrack, MediaPlayback.availableTextTracks, MediaPlayback.availableCommands,
        MediaPlayback.contentInfo)
    try reader.read(MediaInput.self, MediaInput.inputList, MediaInput.currentInput)
    try reader.read(AudioOutput.self, AudioOutput.outputList, AudioOutput.currentOutput)
    try reader.read(KeypadInput.self)
    try reader.read(
        ContentLauncher.self, ContentLauncher.acceptHeader, ContentLauncher.supportedStreamingProtocols,
        ContentLauncher.movable, ContentLauncher.presets)
    try reader.read(ApplicationLauncher.self, ApplicationLauncher.catalogList, ApplicationLauncher.currentApp)
    try reader.read(
        ApplicationBasic.self, ApplicationBasic.vendorName, ApplicationBasic.vendorID, ApplicationBasic.applicationName,
        ApplicationBasic.productID, ApplicationBasic.application, ApplicationBasic.status,
        ApplicationBasic.applicationVersion, ApplicationBasic.allowedVendorList)
    try reader.read(AccountLogin.self)
    try reader.read(
        ContentControl.self, ContentControl.enabled, ContentControl.onDemandRatings,
        ContentControl.onDemandRatingThreshold, ContentControl.scheduledContentRatings,
        ContentControl.scheduledContentRatingThreshold, ContentControl.screenDailyTime,
        ContentControl.remainingScreenTime, ContentControl.blockUnrated, ContentControl.blockChannelList,
        ContentControl.blockApplicationList, ContentControl.blockContentTimeWindow)
    try reader.read(ContentAppObserver.self)
    try reader.read(
        ZoneManagement.self, ZoneManagement.maxUserDefinedZones, ZoneManagement.maxZones, ZoneManagement.zones,
        ZoneManagement.triggers, ZoneManagement.sensitivityMax, ZoneManagement.sensitivity,
        ZoneManagement.twoDCartesianMax)
    try reader.read(
        CameraAvStreamManagement.self, CameraAvStreamManagement.maxConcurrentEncoders,
        CameraAvStreamManagement.maxEncodedPixelRate, CameraAvStreamManagement.videoSensorParams,
        CameraAvStreamManagement.nightVisionUsesInfrared, CameraAvStreamManagement.minViewportResolution,
        CameraAvStreamManagement.rateDistortionTradeOffPoints, CameraAvStreamManagement.maxContentBufferSize,
        CameraAvStreamManagement.microphoneCapabilities, CameraAvStreamManagement.speakerCapabilities,
        CameraAvStreamManagement.twoWayTalkSupport, CameraAvStreamManagement.snapshotCapabilities,
        CameraAvStreamManagement.maxNetworkBandwidth, CameraAvStreamManagement.currentFrameRate,
        CameraAvStreamManagement.hdrModeEnabled, CameraAvStreamManagement.supportedStreamUsages,
        CameraAvStreamManagement.allocatedVideoStreams, CameraAvStreamManagement.allocatedAudioStreams,
        CameraAvStreamManagement.allocatedSnapshotStreams, CameraAvStreamManagement.streamUsagePriorities,
        CameraAvStreamManagement.softRecordingPrivacyModeEnabled,
        CameraAvStreamManagement.softLivestreamPrivacyModeEnabled, CameraAvStreamManagement.hardPrivacyModeOn,
        CameraAvStreamManagement.nightVision, CameraAvStreamManagement.nightVisionIllumination,
        CameraAvStreamManagement.viewport, CameraAvStreamManagement.speakerMuted,
        CameraAvStreamManagement.speakerVolumeLevel, CameraAvStreamManagement.speakerMaxLevel,
        CameraAvStreamManagement.speakerMinLevel, CameraAvStreamManagement.microphoneMuted,
        CameraAvStreamManagement.microphoneVolumeLevel, CameraAvStreamManagement.microphoneMaxLevel,
        CameraAvStreamManagement.microphoneMinLevel, CameraAvStreamManagement.microphoneAGCEnabled,
        CameraAvStreamManagement.imageRotation, CameraAvStreamManagement.imageFlipHorizontal,
        CameraAvStreamManagement.imageFlipVertical, CameraAvStreamManagement.localVideoRecordingEnabled,
        CameraAvStreamManagement.localSnapshotRecordingEnabled, CameraAvStreamManagement.statusLightEnabled,
        CameraAvStreamManagement.statusLightBrightness, CameraAvStreamManagement.imageRotationDiscreteAngles)
    try reader.read(
        CameraAvSettingsUserLevelManagement.self, CameraAvSettingsUserLevelManagement.mptzPosition,
        CameraAvSettingsUserLevelManagement.maxPresets, CameraAvSettingsUserLevelManagement.mptzPresets,
        CameraAvSettingsUserLevelManagement.dptzStreams, CameraAvSettingsUserLevelManagement.zoomMax,
        CameraAvSettingsUserLevelManagement.tiltMin, CameraAvSettingsUserLevelManagement.tiltMax,
        CameraAvSettingsUserLevelManagement.panMin, CameraAvSettingsUserLevelManagement.panMax,
        CameraAvSettingsUserLevelManagement.movementState)
    try reader.read(WebRTCTransportProvider.self, WebRTCTransportProvider.currentSessions)
    try reader.read(WebRTCTransportRequestor.self, WebRTCTransportRequestor.currentSessions)
    try reader.read(
        PushAvStreamTransport.self, PushAvStreamTransport.supportedFormats, PushAvStreamTransport.currentConnections)
    try reader.read(Chime.self, Chime.installedChimeSounds, Chime.selectedChime, Chime.enabled)
    try reader.read(WiFiNetworkManagement.self, WiFiNetworkManagement.ssid, WiFiNetworkManagement.passphraseSurrogate)
    try reader.read(
        ThreadBorderRouterManagement.self, ThreadBorderRouterManagement.borderRouterName,
        ThreadBorderRouterManagement.borderAgentID, ThreadBorderRouterManagement.threadVersion,
        ThreadBorderRouterManagement.interfaceEnabled, ThreadBorderRouterManagement.activeDatasetTimestamp,
        ThreadBorderRouterManagement.pendingDatasetTimestamp)
    try reader.read(
        ThreadNetworkDirectory.self, ThreadNetworkDirectory.preferredExtendedPanID,
        ThreadNetworkDirectory.threadNetworks, ThreadNetworkDirectory.threadNetworkTableSize)
    try reader.read(
        EcosystemInformation.self, EcosystemInformation.deviceDirectory, EcosystemInformation.locationDirectory)
    try reader.read(CommissionerControl.self, CommissionerControl.supportedDeviceCategories)
    try reader.read(
        JointFabricDatastore.self, JointFabricDatastore.anchorRootCA, JointFabricDatastore.anchorNodeID,
        JointFabricDatastore.anchorVendorID, JointFabricDatastore.friendlyName, JointFabricDatastore.groupKeySetList,
        JointFabricDatastore.groupList, JointFabricDatastore.nodeList, JointFabricDatastore.adminList,
        JointFabricDatastore.status, JointFabricDatastore.endpointGroupIDList, JointFabricDatastore.endpointBindingList,
        JointFabricDatastore.nodeKeySetList, JointFabricDatastore.nodeACLList, JointFabricDatastore.nodeEndpointList)
    try reader.read(JointFabricAdministrator.self, JointFabricAdministrator.administratorFabricIndex)
    try reader.read(
        TlsCertificateManagement.self, TlsCertificateManagement.maxRootCertificates,
        TlsCertificateManagement.provisionedRootCertificates, TlsCertificateManagement.maxClientCertificates,
        TlsCertificateManagement.provisionedClientCertificates)
    try reader.read(
        TlsClientManagement.self, TlsClientManagement.maxProvisioned, TlsClientManagement.provisionedEndpoints)
    try reader.read(LowPower.self)
    return reader.found
}

extension Scenario {
    /// What the SDK's televisions, cameras and network gear must have, and what to do with them.
    static let media: [String: Scenario] = [
        "television": Scenario(
            clusters: [
                WakeOnLan.id, Channel.id, TargetNavigator.id, MediaPlayback.id, MediaInput.id, LowPower.id,
                KeypadInput.id, ContentLauncher.id, AudioOutput.id, ApplicationLauncher.id, ApplicationBasic.id,
                AccountLogin.id, ContentControl.id, Messages.id,
            ], drive: watchTelevision),
        "camera": Scenario(
            clusters: [
                CameraAvStreamManagement.id, ZoneManagement.id, WebRTCTransportProvider.id, PushAvStreamTransport.id,
                Chime.id, TlsCertificateManagement.id, TlsClientManagement.id,
            ], drive: useACamera),
        "router": Scenario(
            clusters: [WiFiNetworkManagement.id, ThreadBorderRouterManagement.id, ThreadNetworkDirectory.id],
            drive: useARouter),
        "administrator": Scenario(clusters: [JointFabricDatastore.id, JointFabricAdministrator.id]),
        "aggregator": Scenario(clusters: [CommissionerControl.id], drive: askToAddADevice),
    ]
}

private func watchTelevision(_ node: MatterNode) async throws {
    let player: EndpointID = 1
    let played = try await node.invoke(MediaPlayback.Play(), endpoint: player)
    try check(played.status == .success, "play")
    try check(try await node.read(MediaPlayback.currentState, endpoint: player) == .playing, "read that it plays")
    let paused = try await node.invoke(MediaPlayback.Pause(), endpoint: player)
    try check(paused.status == .success, "pause")
    try check(try await node.read(MediaPlayback.currentState, endpoint: player) == .paused, "read that it is paused")
    let key = try await node.invoke(KeypadInput.SendKey(keyCode: .up), endpoint: player)
    print("ok press a key:", key.status)
    let launch = ContentLauncher.LaunchURL(
        contentURL: "https://example.com/film.m3u8", displayString: "Film",
        brandingInformation: .init(
            providerName: "Example",
            logo: .init(imageURL: "https://example.com/logo", size: .init(width: 1, height: 2, metric: .pixels))))
    print("ok launch an address:", try await node.invoke(launch, endpoint: player).status)
    let search = ContentLauncher.LaunchContent(
        search: .init(parameters: [.init(type: .actor, value: "Someone")]), autoPlay: true)
    print("ok search:", try await node.invoke(search, endpoint: player).status)
    let guide = try await node.invoke(Channel.GetProgramGuide(), endpoint: player)
    print("ok read the guide:", guide.programs.count, "programs")
}

private func useACamera(_ node: MatterNode) async throws {
    let camera: EndpointID = 1
    let zone = ZoneManagement.TwoDCartesianZone(
        name: "Door", use: .motion, vertices: [.init(x: 0, y: 0), .init(x: 100, y: 0), .init(x: 100, y: 100)])
    let zoneID = try await node.invoke(ZoneManagement.CreateTwoDCartesianZone(zone: zone), endpoint: camera).zoneID
    let zones = try await node.read(ZoneManagement.zones, endpoint: camera)
    try check(zones.first { $0.zoneID == zoneID }?.twoDCartesianZone == zone, "draw a zone")
    try await node.invoke(ZoneManagement.RemoveZone(zoneID: zoneID), endpoint: camera)

    let sizes = try await node.read(CameraAvStreamManagement.rateDistortionTradeOffPoints, endpoint: camera)
    guard let size = sizes.first else { throw Failure(step: "read the sizes of a video") }
    let video = CameraAvStreamManagement.VideoStreamAllocate(
        streamUsage: .liveView, videoCodec: size.codec, minFrameRate: 30, maxFrameRate: 60,
        minResolution: size.resolution, maxResolution: size.resolution, minBitRate: size.minBitRate,
        maxBitRate: size.minBitRate, keyFrameInterval: 4_000, watermarkEnabled: false, osdEnabled: false)
    let videoID = try await node.invoke(video, endpoint: camera).videoStreamID
    let streams = try await node.read(CameraAvStreamManagement.allocatedVideoStreams, endpoint: camera)
    try check(streams.first { $0.videoStreamID == videoID }?.videoCodec == size.codec, "get a video ready")
    try await node.invoke(CameraAvStreamManagement.VideoStreamDeallocate(videoStreamID: videoID), endpoint: camera)
}

private func useARouter(_ node: MatterNode) async throws {
    let router: EndpointID = 1
    let passphrase = try await node.invoke(WiFiNetworkManagement.NetworkPassphraseRequest(), endpoint: router)
    try check(!passphrase.passphrase.bytes.isEmpty, "ask for the password")
    _ = try await node.invoke(ThreadBorderRouterManagement.GetActiveDatasetRequest(), endpoint: router)
    print("ok ask for the Thread network")
}

private func askToAddADevice(_ node: MatterNode) async throws {
    try await node.invoke(
        CommissionerControl.RequestCommissioningApproval(
            requestID: 1, vendorID: .test, productID: 0x8000, label: "Swift Lamp"), endpoint: 1)
    print("ok ask to add a device")
}
