import Foundation
import Matter
import MatterClusters

/// Reads what a node has of some clusters as the library's types.
struct ClusterReader {
    let reports: [AttributeReport]
    private(set) var found: Set<ClusterID> = []
    /// What the SDK's programs have and Matter 1.6.1 doesn't: they are built from its development branch.
    static let newer: [ClusterID: Set<AttributeID>] = [
        // The sensors of a thermostat, and its protections from frost and heat.
        Thermostat.id: [0x57, 0x58, 0x59, 0x5a, 0x5b, 0x5c, 0x5d],
        // The languages and the formats of a message, and whether someone is logged in.
        Messages.id: [0x02, 0x03], AccountLogin.id: [0x00],
        // The humidistat, which was provisional and has other numbers now.
        0x0205: [0x0b, 0x0c, 0x0d],
    ]
    /// The mode of a thermostat.
    static let newerClusters: Set<ClusterID> = [0x0063]

    /// The list has to be complete: an attribute that it leaves out is a failure too.
    mutating func read<C: Cluster, each Value>(
        _ cluster: C.Type, _ attributes: repeat Attribute<C, each Value>
    ) throws {
        let reports = reports.filter { $0.path.cluster == C.id }
        guard !reports.isEmpty else { return }
        // Every cluster has the last ones.
        var left = Set(reports.compactMap(\.path.attribute).filter { $0 < 0xfff8 })
        func read<T>(_ attribute: Attribute<C, T>) throws {
            left.remove(attribute.id)
            for report in reports where report.path.attribute == attribute.id {
                // An attribute may be there for administrators of another kind only.
                guard case .success(let raw) = report.result else { continue }
                let value: T
                do { value = try report.value() } catch {
                    throw Failure(step: "read \(C.self) \(attribute.id): \(raw), \(error)")
                }
                // Nothing of it is lost on the way.
                try check(raw: raw, value.tlv, "\(C.self) \(attribute.id)")
            }
        }
        repeat try read(each attributes)
        left.subtract(Self.newer[C.id] ?? [])
        guard left.isEmpty else { throw Failure(step: "\(C.self) has more attributes: \(left)") }
        print("ok read \(C.self)")
        found.insert(C.id)
    }

    private func check(raw: TLVValue, _ typed: TLVValue, _ name: String) throws {
        guard raw == typed else { throw Failure(step: "\(name) was \(raw) and is now \(typed)") }
    }
}

/// Reads the clusters that any node can have, and returns those that are there.
func readNodeClusters(
    of node: MatterNode, _ path: AttributePath = AttributePath()
) async throws -> Set<ClusterID> {
    var reader = ClusterReader(reports: Array(try await node.read([path])))
    try reader.read(
        AccessControl.self, AccessControl.acl, AccessControl.extension, AccessControl.subjectsPerAccessControlEntry,
        AccessControl.targetsPerAccessControlEntry, AccessControl.accessControlEntriesPerFabric,
        AccessControl.commissioningARL, AccessControl.arl, AccessControl.auxiliaryACL)
    try reader.read(
        GeneralCommissioning.self, GeneralCommissioning.breadcrumb, GeneralCommissioning.basicCommissioningInfo,
        GeneralCommissioning.regulatoryConfig, GeneralCommissioning.locationCapability,
        GeneralCommissioning.supportsConcurrentConnection, GeneralCommissioning.tcAcceptedVersion,
        GeneralCommissioning.tcMinRequiredVersion, GeneralCommissioning.tcAcknowledgements,
        GeneralCommissioning.tcAcknowledgementsRequired, GeneralCommissioning.tcUpdateDeadline,
        GeneralCommissioning.recoveryIdentifier, GeneralCommissioning.networkRecoveryReason,
        GeneralCommissioning.isCommissioningWithoutPower)
    try reader.read(
        AdministratorCommissioning.self, AdministratorCommissioning.windowStatus,
        AdministratorCommissioning.adminFabricIndex, AdministratorCommissioning.adminVendorID)
    try reader.read(
        OperationalCredentials.self, OperationalCredentials.certificates, OperationalCredentials.fabrics,
        OperationalCredentials.supportedFabrics, OperationalCredentials.commissionedFabrics,
        OperationalCredentials.trustedRootCertificates, OperationalCredentials.currentFabricIndex)
    try reader.read(
        GroupKeyManagement.self, GroupKeyManagement.groupKeyMap, GroupKeyManagement.groupTable,
        GroupKeyManagement.maxGroupsPerFabric, GroupKeyManagement.maxGroupKeysPerFabric,
        GroupKeyManagement.groupcastAdoption)
    try reader.read(Actions.self, Actions.actions, Actions.endpointLists, Actions.setupURL)
    try reader.read(Binding.self, Binding.binding)
    try reader.read(
        BridgedDeviceBasicInformation.self, BridgedDeviceBasicInformation.vendorName,
        BridgedDeviceBasicInformation.vendorID, BridgedDeviceBasicInformation.productName,
        BridgedDeviceBasicInformation.productID, BridgedDeviceBasicInformation.nodeLabel,
        BridgedDeviceBasicInformation.hardwareVersion, BridgedDeviceBasicInformation.hardwareVersionString,
        BridgedDeviceBasicInformation.softwareVersion, BridgedDeviceBasicInformation.softwareVersionString,
        BridgedDeviceBasicInformation.manufacturingDate, BridgedDeviceBasicInformation.partNumber,
        BridgedDeviceBasicInformation.productURL, BridgedDeviceBasicInformation.productLabel,
        BridgedDeviceBasicInformation.serialNumber, BridgedDeviceBasicInformation.reachable,
        BridgedDeviceBasicInformation.uniqueID, BridgedDeviceBasicInformation.productAppearance,
        BridgedDeviceBasicInformation.deviceLocation, BridgedDeviceBasicInformation.configurationVersion)
    try reader.read(
        EthernetNetworkDiagnostics.self, EthernetNetworkDiagnostics.phyRate, EthernetNetworkDiagnostics.fullDuplex,
        EthernetNetworkDiagnostics.packetRxCount, EthernetNetworkDiagnostics.packetTxCount,
        EthernetNetworkDiagnostics.txErrCount, EthernetNetworkDiagnostics.collisionCount,
        EthernetNetworkDiagnostics.overrunCount, EthernetNetworkDiagnostics.carrierDetect,
        EthernetNetworkDiagnostics.timeSinceReset)
    try reader.read(FixedLabel.self, FixedLabel.labelList)
    try reader.read(
        Groupcast.self, Groupcast.membership, Groupcast.maxMembershipCount, Groupcast.maxMcastAddrCount,
        Groupcast.usedMcastAddrCount, Groupcast.fabricUnderTest)
    try reader.read(
        IcdManagement.self, IcdManagement.idleModeDuration, IcdManagement.activeModeDuration,
        IcdManagement.activeModeThreshold, IcdManagement.registeredClients, IcdManagement.icdCounter,
        IcdManagement.clientsSupportedPerFabric, IcdManagement.userActiveModeTriggerHint,
        IcdManagement.userActiveModeTriggerInstruction, IcdManagement.operatingMode, IcdManagement.maximumCheckInBackOff
    )
    try reader.read(
        LocalizationConfiguration.self, LocalizationConfiguration.activeLocale,
        LocalizationConfiguration.supportedLocales)
    try reader.read(
        OtaSoftwareUpdateRequestor.self, OtaSoftwareUpdateRequestor.defaultOTAProviders,
        OtaSoftwareUpdateRequestor.updatePossible, OtaSoftwareUpdateRequestor.updateState,
        OtaSoftwareUpdateRequestor.updateStateProgress)
    try reader.read(
        PowerSource.self, PowerSource.status, PowerSource.order, PowerSource.description,
        PowerSource.wiredAssessedInputVoltage, PowerSource.wiredAssessedInputFrequency, PowerSource.wiredCurrentType,
        PowerSource.wiredAssessedCurrent, PowerSource.wiredNominalVoltage, PowerSource.wiredMaximumCurrent,
        PowerSource.wiredPresent, PowerSource.activeWiredFaults, PowerSource.batVoltage,
        PowerSource.batPercentRemaining, PowerSource.batTimeRemaining, PowerSource.batChargeLevel,
        PowerSource.batReplacementNeeded, PowerSource.batReplaceability, PowerSource.batPresent,
        PowerSource.activeBatFaults, PowerSource.batReplacementDescription, PowerSource.batCommonDesignation,
        PowerSource.batANSIDesignation, PowerSource.batIECDesignation, PowerSource.batApprovedChemistry,
        PowerSource.batCapacity, PowerSource.batQuantity, PowerSource.batChargeState, PowerSource.batTimeToFullCharge,
        PowerSource.batFunctionalWhileCharging, PowerSource.batChargingCurrent, PowerSource.activeBatChargeFaults,
        PowerSource.endpointList)
    try reader.read(PowerSourceConfiguration.self, PowerSourceConfiguration.sources)
    try reader.read(ScenesManagement.self, ScenesManagement.sceneTableSize, ScenesManagement.fabricSceneInfo)
    try reader.read(
        SoftwareDiagnostics.self, SoftwareDiagnostics.threadMetrics, SoftwareDiagnostics.currentHeapFree,
        SoftwareDiagnostics.currentHeapUsed, SoftwareDiagnostics.currentHeapHighWatermark)
    try reader.read(
        ThreadNetworkDiagnostics.self, ThreadNetworkDiagnostics.channel, ThreadNetworkDiagnostics.routingRole,
        ThreadNetworkDiagnostics.networkName, ThreadNetworkDiagnostics.panId, ThreadNetworkDiagnostics.extendedPanId,
        ThreadNetworkDiagnostics.meshLocalPrefix, ThreadNetworkDiagnostics.overrunCount,
        ThreadNetworkDiagnostics.neighborTable, ThreadNetworkDiagnostics.routeTable,
        ThreadNetworkDiagnostics.partitionId, ThreadNetworkDiagnostics.weighting, ThreadNetworkDiagnostics.dataVersion,
        ThreadNetworkDiagnostics.stableDataVersion, ThreadNetworkDiagnostics.leaderRouterId,
        ThreadNetworkDiagnostics.detachedRoleCount, ThreadNetworkDiagnostics.childRoleCount,
        ThreadNetworkDiagnostics.routerRoleCount, ThreadNetworkDiagnostics.leaderRoleCount,
        ThreadNetworkDiagnostics.attachAttemptCount, ThreadNetworkDiagnostics.partitionIdChangeCount,
        ThreadNetworkDiagnostics.betterPartitionAttachAttemptCount, ThreadNetworkDiagnostics.parentChangeCount,
        ThreadNetworkDiagnostics.txTotalCount, ThreadNetworkDiagnostics.txUnicastCount,
        ThreadNetworkDiagnostics.txBroadcastCount, ThreadNetworkDiagnostics.txAckRequestedCount,
        ThreadNetworkDiagnostics.txAckedCount, ThreadNetworkDiagnostics.txNoAckRequestedCount,
        ThreadNetworkDiagnostics.txDataCount, ThreadNetworkDiagnostics.txDataPollCount,
        ThreadNetworkDiagnostics.txBeaconCount, ThreadNetworkDiagnostics.txBeaconRequestCount,
        ThreadNetworkDiagnostics.txOtherCount, ThreadNetworkDiagnostics.txRetryCount,
        ThreadNetworkDiagnostics.txDirectMaxRetryExpiryCount, ThreadNetworkDiagnostics.txIndirectMaxRetryExpiryCount,
        ThreadNetworkDiagnostics.txErrCcaCount, ThreadNetworkDiagnostics.txErrAbortCount,
        ThreadNetworkDiagnostics.txErrBusyChannelCount, ThreadNetworkDiagnostics.rxTotalCount,
        ThreadNetworkDiagnostics.rxUnicastCount, ThreadNetworkDiagnostics.rxBroadcastCount,
        ThreadNetworkDiagnostics.rxDataCount, ThreadNetworkDiagnostics.rxDataPollCount,
        ThreadNetworkDiagnostics.rxBeaconCount, ThreadNetworkDiagnostics.rxBeaconRequestCount,
        ThreadNetworkDiagnostics.rxOtherCount, ThreadNetworkDiagnostics.rxAddressFilteredCount,
        ThreadNetworkDiagnostics.rxDestAddrFilteredCount, ThreadNetworkDiagnostics.rxDuplicatedCount,
        ThreadNetworkDiagnostics.rxErrNoFrameCount, ThreadNetworkDiagnostics.rxErrUnknownNeighborCount,
        ThreadNetworkDiagnostics.rxErrInvalidSrcAddrCount, ThreadNetworkDiagnostics.rxErrSecCount,
        ThreadNetworkDiagnostics.rxErrFcsCount, ThreadNetworkDiagnostics.rxErrOtherCount,
        ThreadNetworkDiagnostics.activeTimestamp, ThreadNetworkDiagnostics.pendingTimestamp,
        ThreadNetworkDiagnostics.delay, ThreadNetworkDiagnostics.securityPolicy,
        ThreadNetworkDiagnostics.channelPage0Mask, ThreadNetworkDiagnostics.operationalDatasetComponents,
        ThreadNetworkDiagnostics.activeNetworkFaults, ThreadNetworkDiagnostics.extAddress,
        ThreadNetworkDiagnostics.rloc16)
    try reader.read(
        TimeFormatLocalization.self, TimeFormatLocalization.hourFormat, TimeFormatLocalization.activeCalendarType,
        TimeFormatLocalization.supportedCalendarTypes)
    try reader.read(
        TimeSynchronization.self, TimeSynchronization.utcTime, TimeSynchronization.granularity,
        TimeSynchronization.timeSource, TimeSynchronization.trustedTimeSource, TimeSynchronization.defaultNTP,
        TimeSynchronization.timeZone, TimeSynchronization.dstOffset, TimeSynchronization.localTime,
        TimeSynchronization.timeZoneDatabase, TimeSynchronization.ntpServerAvailable,
        TimeSynchronization.timeZoneListMaxSize, TimeSynchronization.dstOffsetListMaxSize,
        TimeSynchronization.supportsDNSResolve)
    try reader.read(UnitLocalization.self, UnitLocalization.temperatureUnit, UnitLocalization.supportedTemperatureUnits)
    try reader.read(UserLabel.self, UserLabel.labelList)
    try reader.read(
        WiFiNetworkDiagnostics.self, WiFiNetworkDiagnostics.bssid, WiFiNetworkDiagnostics.securityType,
        WiFiNetworkDiagnostics.wiFiVersion, WiFiNetworkDiagnostics.channelNumber, WiFiNetworkDiagnostics.rssi,
        WiFiNetworkDiagnostics.beaconLostCount, WiFiNetworkDiagnostics.beaconRxCount,
        WiFiNetworkDiagnostics.packetMulticastRxCount, WiFiNetworkDiagnostics.packetMulticastTxCount,
        WiFiNetworkDiagnostics.packetUnicastRxCount, WiFiNetworkDiagnostics.packetUnicastTxCount,
        WiFiNetworkDiagnostics.currentMaxRate, WiFiNetworkDiagnostics.overrunCount)
    return reader.found
}

/// Those of the SDK's app that has nearly all of them. Its lock sleeps, its bridge has devices, and its provider of
/// software has commands only.
let clustersOfAnyNode: Set<ClusterID> = [
    AccessControl.id, GeneralCommissioning.id, AdministratorCommissioning.id, OperationalCredentials.id,
    GroupKeyManagement.id, Actions.id, Binding.id, EthernetNetworkDiagnostics.id, FixedLabel.id, Groupcast.id,
    LocalizationConfiguration.id, OtaSoftwareUpdateRequestor.id, PowerSource.id, PowerSourceConfiguration.id,
    ScenesManagement.id, SoftwareDiagnostics.id, ThreadNetworkDiagnostics.id, TimeFormatLocalization.id,
    TimeSynchronization.id, UnitLocalization.id, UserLabel.id, WiFiNetworkDiagnostics.id,
]

/// Uses the clusters that have more commands than attributes.
func useNodeCommands(_ node: MatterNode) async throws {
    let logs = try await node.invoke(DiagnosticLogs.RetrieveLogsRequest(intent: .endUserSupport), endpoint: 0)
    try check([.success, .noLogs, .exhausted].contains(logs.status), "ask for logs")

    // Its clock is that of the container, as ours.
    let told = try await node.read(TimeSynchronization.utcTime, endpoint: 0)?.date.since1970
    let now = Duration.seconds(Date().timeIntervalSince1970)
    try check(told.map { (.seconds(-5) ... .seconds(5)).contains(now - $0) } ?? false, "tell the time")

    // Endpoint 1 remembers how it is, and comes back to it.
    try await node.invoke(OnOff.On(), endpoint: 1)
    let stored = try await node.invoke(ScenesManagement.StoreScene(groupID: 0, sceneID: 1), endpoint: 1)
    try check(stored.status == .success, "store a scene")
    try await node.invoke(OnOff.Off(), endpoint: 1)
    try await node.invoke(ScenesManagement.RecallScene(groupID: 0, sceneID: 1), endpoint: 1)
    try await Task.sleep(for: .seconds(1))
    try check(try await node.read(OnOff.onOff, endpoint: 1), "come back to a scene")
}

/// Asks the SDK's provider for the new software of a product that it knows.
func askForSoftware(_ provider: MatterNode) async throws {
    let answer = try await provider.invoke(
        OtaSoftwareUpdateProvider.QueryImage(
            vendorID: .test, productID: 0x8000, softwareVersion: 1, protocolsSupported: [.bdxSynchronous]),
        endpoint: 0)
    try check(answer.status == .updateAvailable && answer.softwareVersion == 2, "ask for new software")
}
