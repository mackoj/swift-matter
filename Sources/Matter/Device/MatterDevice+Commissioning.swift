/// The status codes of Operational Credentials (section 11.18.4.4).
enum CredentialStatus: UInt8 {
    case ok = 0
    case invalidPublicKey = 1
    case invalidNodeID = 2
    case invalidCertificate = 3
    case missingRequest = 4
    case tableFull = 5
    case invalidAdministrator = 6
    case fabricConflict = 9
    case labelConflict = 10
    case invalidFabricIndex = 11
}

/// The error codes of General Commissioning (section 11.10.5.1).
enum CommissioningCode: UInt8 {
    case ok = 0
    case valueOutsideRange = 1
    case invalidAuthentication = 2
    case noFailSafe = 3
    case busyWithOtherAdministrator = 4

    /// Every response of the cluster has these fields.
    var tlv: TLVValue { .fields([0: rawValue.tlv, 1: .string("")]) }
}

private let maximumFabrics = 5

/// The clusters of endpoint 0.
extension MatterDevice {
    static func descriptor(of id: EndpointID, in endpoints: [EndpointID: DeviceEndpoint]) -> ClusterServer {
        var cluster = ClusterServer.Builder<Descriptor>(revision: 3)
        cluster.add(Descriptor.deviceTypes, endpoints[id]?.deviceTypes ?? [])
        cluster.add(
            Descriptor.serverClusters, ((endpoints[id]?.clusters.map(\.id) ?? []) + [Descriptor.id]).sorted())
        cluster.add(Descriptor.clientClusters, [])
        cluster.add(Descriptor.parts, id == 0 ? endpoints.keys.filter { $0 != 0 }.sorted() : [])
        return cluster.server
    }

    /// - Parameter others: the device's other endpoints.
    static func rootEndpoint(_ configuration: DeviceConfiguration, others: [DeviceEndpoint]) -> DeviceEndpoint {
        DeviceEndpoint(
            id: 0, deviceTypes: [.init(id: 0x0016, revision: 3)],
            clusters: [
                accessControl(), basicInformation(configuration), generalCommissioning(), networkCommissioning(),
                generalDiagnostics(), administratorCommissioning(), operationalCredentials(),
                groupKeyManagement(others),
            ])
    }

    private static func accessControl() -> ClusterServer {
        var cluster = ClusterServer(id: 0x001f, revision: 2)
        cluster.attributes[0x0000] = ClusterServer.AttributeServer(
            source: .stored(.array([])), readPrivilege: .administer, writePrivilege: .administer, isPersistent: true,
            sensitiveFields: [1, 2, 3, 4],
            validate: { value in
                let entries = try value.elements()
                guard entries.count <= AccessControlEntry.maximumEntriesPerFabric else {
                    throw InteractionStatus.resourceExhausted
                }
                for entry in entries {
                    let parsed: AccessControlEntry
                    do { parsed = try AccessControlEntry(tlv: entry) } catch { throw InteractionStatus.constraintError }
                    try parsed.validate()
                }
            })
        cluster.add(0x0002, .uint(UInt64(AccessControlEntry.maximumSubjects)))
        cluster.add(0x0003, .uint(UInt64(AccessControlEntry.maximumTargets)))
        cluster.add(0x0004, .uint(UInt64(AccessControlEntry.maximumEntriesPerFabric)))
        cluster.add(0x0000, priority: .info, read: .administer)
        return cluster
    }

    private static func basicInformation(_ configuration: DeviceConfiguration) -> ClusterServer {
        var cluster = ClusterServer.Builder<BasicInformation>(revision: 5)
        // Data model revision 19 and specification 1.4.2, the first where the lights must have scenes.
        cluster.server.add(0x0000, .uint(19))
        cluster.add(BasicInformation.vendorName, configuration.vendorName)
        cluster.add(BasicInformation.vendorID, configuration.vendorID)
        cluster.add(BasicInformation.productName, configuration.productName)
        cluster.add(BasicInformation.productID, configuration.productID)
        cluster.add(
            BasicInformation.nodeLabel, "", write: .manage, isPersistent: true, accepts: { $0.utf8.count <= 32 })
        cluster.add(
            BasicInformation.location, "XX", write: .administer, isPersistent: true, accepts: { $0.utf8.count == 2 })
        cluster.add(BasicInformation.hardwareVersion, configuration.hardwareVersion)
        cluster.server.add(0x0008, .string(configuration.hardwareVersionName))
        cluster.add(BasicInformation.softwareVersion, configuration.softwareVersion)
        cluster.add(BasicInformation.softwareVersionString, configuration.softwareVersionName)
        cluster.add(BasicInformation.serialNumber, configuration.serialNumber)
        cluster.server.add(0x0012, .string(configuration.uniqueID))
        // Three sessions and three subscriptions per fabric, the least a device may offer.
        cluster.server.add(0x0013, .fields([0: .uint(3), 1: .uint(3)]))
        cluster.server.add(0x0015, .uint(0x0104_0200))
        cluster.server.add(0x0016, .uint(1))
        cluster.add(BasicInformation.StartUp.self)
        cluster.add(BasicInformation.ShutDown.self)
        cluster.add(BasicInformation.Leave.self)
        return cluster.server
    }

    private static func generalCommissioning() -> ClusterServer {
        var cluster = ClusterServer.Builder<GeneralCommissioning>(revision: 2)
        cluster.add(GeneralCommissioning.breadcrumb, 0, write: .administer)
        // A fail-safe lasts 60 seconds by default and 900 in all.
        cluster.server.add(0x0001, .fields([0: .uint(60), 1: .uint(900)]))
        cluster.server.add(0x0002, .uint(0))
        // Indoor and outdoor.
        cluster.server.add(0x0003, .uint(2))
        cluster.server.add(0x0004, .bool(true))
        cluster.server.on(0x00, response: 0x01) { fields, context in
            try await context.device.armFailSafe(
                seconds: fields.field(0).unsigned(), breadcrumb: fields.field(1), context: context)
        }
        cluster.server.on(0x02, response: 0x03) { fields, context in
            try await context.device.setRegulatoryConfiguration(fields)
        }
        cluster.server.on(0x04, response: 0x05, isFabricScoped: true) { _, context in
            try await context.device.completeCommissioning(context)
        }
        return cluster.server
    }

    /// The device is on the network already, by means the library does not manage: it says it has an Ethernet link.
    private static func networkCommissioning() -> ClusterServer {
        var cluster = ClusterServer(id: 0x0031, revision: 2, features: 0x04)
        cluster.add(0x0000, .uint(1), read: .administer)
        cluster.add(
            0x0001, .array([.fields([0: .bytes(Array("network".utf8)), 1: .bool(true)])]), read: .administer)
        // Disabling the only way to the device is refused (section 11.9.6.5).
        cluster.attributes[0x0004] = ClusterServer.AttributeServer(
            source: .stored(.bool(true)), writePrivilege: .administer,
            validate: { value in guard try value.boolean() else { throw InteractionStatus.invalidAction } })
        for attribute in [0x0005, 0x0006, 0x0007] as [AttributeID] {
            cluster.add(attribute, .null, read: .administer)
        }
        return cluster
    }

    private static func generalDiagnostics() -> ClusterServer {
        var cluster = ClusterServer(id: 0x0033, revision: 2)
        cluster.add(0x0000, .array([]))
        cluster.add(0x0001) { device, _ in device.rebootCount.tlv }
        cluster.add(0x0002) { device, _ in
            UInt64((ContinuousClock.now - device.startTime).components.seconds).tlv
        }
        cluster.add(0x0008, .bool(false))
        cluster.add(0x0003, priority: .critical)
        cluster.on(0x00, privilege: .manage) { _, _ in throw InteractionStatus.constraintError }
        cluster.on(0x01, response: 0x02, privilege: .operate) { _, context in
            .fields([0: UInt64.milliseconds(of: await context.device.uptime).tlv, 1: .null])
        }
        return cluster
    }

    private static func administratorCommissioning() -> ClusterServer {
        var cluster = ClusterServer(id: 0x003c, revision: 1, features: 0x01)
        cluster.add(0x0000) { device, _ in
            .uint(device.window == nil ? 0 : device.window?.opener == nil ? 2 : 1)
        }
        cluster.add(0x0001) { device, _ in (device.window?.opener?.fabric).tlv }
        cluster.add(0x0002) { device, _ in (device.window?.opener?.vendor).tlv }
        cluster.on(0x00, isTimed: true) { fields, context in
            try await context.device.openEnhancedWindow(fields, context: context)
            return nil
        }
        cluster.on(0x01, isTimed: true) { fields, context in
            try await context.device.openBasicWindow(seconds: fields.field(0).unsigned())
            return nil
        }
        cluster.on(0x02, isTimed: true) { _, context in
            try await context.device.revokeWindow(context)
            return nil
        }
        return cluster
    }

    private static func operationalCredentials() -> ClusterServer {
        var cluster = ClusterServer(id: 0x003e, revision: 2)
        // An administrator sees those of the other fabrics too, to verify their vendors.
        cluster.add(0x0000, read: .administer, sensitive: []) { device, _ in
            .array(
                device.fabrics.map {
                    .fields([
                        1: .bytes($0.certificate.encoded), 2: $0.intermediate.map { .bytes($0.encoded) } ?? .null,
                        3: $0.vendorSigner.map { .bytes($0) }, 0xfe: $0.index.tlv,
                    ])
                })
        }
        cluster.add(0x0001, sensitive: []) { device, _ in
            .array(
                device.fabrics.map {
                    .fields([
                        1: .bytes($0.root.publicKey), 2: $0.vendorID.tlv, 3: $0.fabricID.tlv, 4: $0.nodeID.tlv,
                        5: .string($0.label), 6: $0.vendorStatement.map { .bytes($0) }, 0xfe: $0.index.tlv,
                    ])
                })
        }
        cluster.add(0x0002, .uint(UInt64(maximumFabrics)))
        cluster.add(0x0003) { device, _ in .uint(UInt64(device.fabrics.count)) }
        cluster.add(0x0004) { device, _ in
            var roots = device.fabrics.map(\.root)
            if case .pending(let root?, _)? = device.failSafe?.credentials { roots.append(root) }
            return .array(roots.map { .bytes($0.encoded) })
        }
        cluster.add(0x0005) { _, fabric in (fabric ?? 0).tlv }

        cluster.on(0x00, response: 0x01) { fields, context in
            let elements = TLVValue.fields([
                1: .bytes(context.device.attestation.declaration), 2: .bytes(try fields.field(0).octets(count: 32)),
                3: .uint(0),
            ])
            return try await context.device.attest(elements, context)
        }
        cluster.on(0x02, response: 0x03) { fields, context in
            switch try fields.field(0).unsigned(UInt8.self) {
            case 1: .fields([0: .bytes(context.device.attestation.certificate)])
            case 2: .fields([0: .bytes(context.device.attestation.intermediate)])
            default: throw InteractionStatus.invalidCommand
            }
        }
        cluster.on(0x04, response: 0x05) { fields, context in
            let nonce = try fields.field(0).octets(count: 32)
            let request = try await context.device.makeSigningRequest(
                isForUpdate: fields[1]?.boolean() ?? false, context: context)
            return try await context.device.attest(.fields([1: .bytes(request), 2: .bytes(nonce)]), context)
        }
        cluster.on(0x06, response: 0x08) { fields, context in
            try await context.device.addFabric(fields, context: context)
        }
        cluster.on(0x07, response: 0x08, isFabricScoped: true) { fields, context in
            try await context.device.updateFabric(fields, context: context)
        }
        cluster.on(0x09, response: 0x08, isFabricScoped: true) { fields, context in
            try await context.device.updateLabel(fields.field(0).text(), context: context)
        }
        cluster.on(0x0a, response: 0x08) { fields, context in
            try await context.device.removeFabric(FabricIndex(tlv: fields.field(0)), context: context)
        }
        cluster.on(0x0b) { fields, context in
            try await context.device.addRoot(fields.field(0).octets(), context: context)
            return nil
        }
        cluster.on(0x0c, isFabricScoped: true) { fields, context in
            try await context.device.setVendorProof(.init(tlv: fields), context: context)
            return nil
        }
        cluster.on(0x0d, response: 0x0e) { fields, context in
            try await context.device.signVendorProof(.init(tlv: fields), context: context).tlv
        }
        return cluster
    }

    /// Keeps the key sets that administrators write. The library does not take part in group messaging.
}

// MARK: - Commands

extension MatterDevice {
    private func markFabricsChanged() {
        for attribute in [0, 1, 3, 4] as [AttributeID] {
            markChanged(AttributePath(endpoint: 0, cluster: 0x003e, attribute: attribute))
        }
    }

    private enum AccessChange: UInt8 {
        case changed = 0
        case added = 1
        case removed = 2
    }

    /// Records the AccessControlEntryChanged events of a write, entry by entry as the SDK does (section 9.10.9.1).
    func recordAccessChange(from old: [TLVValue], to new: [TLVValue], by peer: SessionPeer) {
        for (index, entry) in new.enumerated() {
            recordAccessChange(index < old.count ? .changed : .added, entry, by: peer)
        }
        for entry in old.dropFirst(new.count).reversed() { recordAccessChange(.removed, entry, by: peer) }
    }

    private func recordAccessChange(_ change: AccessChange, _ entry: TLVValue, by peer: SessionPeer) {
        guard let index = entry[0xfe] else { return }
        // Who made it: a node, or the newcomer that holds the passcode, whose identifier is 0.
        let (node, passcode): (TLVValue, TLVValue) =
            if case .node(let node, _, _) = peer { (node.tlv, .null) } else { (.null, .uint(0)) }
        record(
            .fields([1: node, 2: passcode, 3: change.rawValue.tlv, 4: entry, 0xfe: index]),
            at: EventPath(endpoint: 0, cluster: 0x001f, event: 0x0000), fabric: try? FabricIndex(tlv: index))
    }

    private func setBreadcrumb(_ value: TLVValue) {
        setValue(value, at: AttributePath(endpoint: 0, cluster: 0x0030, attribute: 0x0000))
    }

    // General Commissioning

    fileprivate func armFailSafe(
        seconds: UInt16, breadcrumb: TLVValue, context: CommandContext
    ) async throws -> TLVValue {
        let isCommissioning = await layer.session(context.session)?.peer == .commissioning
        if let failSafe {
            guard isCommissioning || failSafe.fabric == context.fabric else {
                return CommissioningCode.busyWithOtherAdministrator.tlv
            }
        } else if window != nil, !isCommissioning {
            // The window is for the newcomer.
            return CommissioningCode.busyWithOtherAdministrator.tlv
        }
        guard seconds > 0 else {
            await abandonCommissioning(context)
            return CommissioningCode.ok.tlv
        }
        startFailSafe(seconds: seconds, fabric: context.fabric)
        setBreadcrumb(breadcrumb)
        return CommissioningCode.ok.tlv
    }

    /// Arms the fail-safe, or gives the one that is armed more time.
    func startFailSafe(seconds: UInt16, fabric: FabricIndex?) {
        if failSafe == nil {
            failSafe = FailSafe(
                fabrics: fabrics, accessControl: values[Self.accessControlPath] ?? .array([]),
                identityProtectionKeys: groupKeySets.compactMapValues { $0[0] }, fabric: fabric)
        }
        failSafe?.timer?.cancel()
        let end = min(.now + .seconds(Int(seconds)), failSafe?.deadline ?? .now)
        failSafe?.timer = Task { [weak self] in
            do { try await Task.sleep(until: end, clock: .continuous) } catch { return }
            await self?.expireFailSafe()
        }
    }

    /// Expires the fail-safe at the request of a peer, which may be the newcomer.
    private func abandonCommissioning(_ context: CommandContext) async {
        await expireFailSafe(keeping: context.session)
        // The answer goes out first. The newcomer may also start again on its session.
        Task {
            try? await Task.sleep(for: .seconds(1))
            if failSafe == nil { await layer.closeSessions { $0 == .commissioning } }
        }
    }

    /// Undoes what was done since the fail-safe was armed (section 11.10.7.2.2).
    func expireFailSafe(keeping session: SessionKey? = nil) async {
        guard let failSafe else { return }
        failSafe.timer?.cancel()
        self.failSafe = nil
        let added = Set(fabrics.map(\.index)).subtracting(failSafe.fabrics.map(\.index))
        fabrics = failSafe.fabrics
        // The other fabrics' group keys have nothing to do with it, but the identity protection key goes with the fabric.
        for index in groupKeySets.keys { groupKeySets[index]?[0] = failSafe.identityProtectionKeys[index] }
        for index in added {
            eventLog.forget(index)
            forgetGroups(of: index)
        }
        setValue(failSafe.accessControl, at: Self.accessControlPath)
        setBreadcrumb(.uint(0))
        markFabricsChanged()
        await layer.closeSessions(except: session) {
            if case .node(_, let fabric, _) = $0 { added.contains(fabric) } else { true }
        }
        await layer.keepResumptions(of: fabrics)
        await updateGroups()
        try? await save()
        try? await advertise()
    }

    fileprivate func setRegulatoryConfiguration(_ fields: TLVValue) throws -> TLVValue {
        let configuration = try fields.field(0).unsigned(UInt8.self)
        let country = try fields.field(1).text()
        guard failSafe != nil else { return CommissioningCode.noFailSafe.tlv }
        guard configuration <= 2 else { return CommissioningCode.valueOutsideRange.tlv }
        guard country.utf8.count == 2 else { throw InteractionStatus.constraintError }
        setValue(configuration.tlv, at: AttributePath(endpoint: 0, cluster: 0x0030, attribute: 0x0002))
        setValue(country.tlv, at: AttributePath(BasicInformation.location, endpoint: 0))
        setBreadcrumb(try fields.field(2))
        return CommissioningCode.ok.tlv
    }

    fileprivate func completeCommissioning(_ context: CommandContext) async throws -> TLVValue {
        guard let failSafe else { return CommissioningCode.noFailSafe.tlv }
        guard case .node(_, let fabric, _)? = await layer.session(context.session)?.peer, fabric == failSafe.fabric
        else { return CommissioningCode.invalidAuthentication.tlv }
        failSafe.timer?.cancel()
        self.failSafe = nil
        setBreadcrumb(.uint(0))
        try await save()
        await closeWindow()
        await layer.closeSessions { $0 == .commissioning }
        return CommissioningCode.ok.tlv
    }

    // Administrator Commissioning

    /// The cluster's codes: 2 busy, 3 bad parameters, 4 no window.
    private static func windowError(_ code: UInt8) -> MatterError { .status(.failure, clusterCode: code) }

    fileprivate func openEnhancedWindow(_ fields: TLVValue, context: CommandContext) async throws {
        let seconds = try fields.field(0).unsigned(UInt16.self)
        let discriminator = try? Discriminator(try fields.field(2).unsigned())
        let iterations = try fields.field(3).unsigned(UInt32.self)
        guard window == nil, failSafe == nil else { throw Self.windowError(2) }
        guard let index = context.fabric, let fabric = fabrics.first(where: { $0.index == index }) else {
            throw InteractionStatus.unsupportedAccess
        }
        guard (180...900).contains(seconds), let discriminator else { throw InteractionStatus.invalidCommand }
        guard
            let verifier = try? PasscodeVerifier(
                serialized: fields.field(1).octets(), salt: fields.field(4).octets(), iterations: iterations)
        else { throw Self.windowError(3) }
        openWindow(
            verifier: verifier, discriminator: discriminator, opener: (index, fabric.vendorID),
            for: .seconds(Int(seconds)))
        try await advertise()
    }

    fileprivate func openBasicWindow(seconds: UInt16) async throws {
        guard window == nil, failSafe == nil else { throw Self.windowError(2) }
        guard (180...900).contains(seconds) else { throw InteractionStatus.invalidCommand }
        try await openCommissioningWindow(for: .seconds(Int(seconds)))
    }

    fileprivate func revokeWindow(_ context: CommandContext) async throws {
        guard window != nil else { throw Self.windowError(4) }
        await closeWindow()
        await abandonCommissioning(context)
    }

    // Operational Credentials

    private static func response(
        _ status: CredentialStatus, fabric: FabricIndex? = nil, _ text: String = ""
    ) -> TLVValue {
        .fields([0: status.rawValue.tlv, 1: fabric?.tlv, 2: .string(text)])
    }

    /// Signs elements with the attestation key, for this session only.
    fileprivate func attest(_ elements: TLVValue, _ context: CommandContext) async throws -> TLVValue {
        guard let session = await layer.session(context.session) else { throw ProtocolError.closed }
        let bytes = elements.encoded()
        let signature = try await attestation.sign(bytes + session.attestationChallenge)
        return .fields([0: .bytes(bytes), 1: .bytes(signature)])
    }

    fileprivate func makeSigningRequest(isForUpdate: Bool, context: CommandContext) async throws -> [UInt8] {
        let isCommissioning = await layer.session(context.session)?.peer == .commissioning
        guard let failSafe else { throw InteractionStatus.failsafeRequired }
        guard case .pending(let root, _) = failSafe.credentials else { throw InteractionStatus.constraintError }
        if isForUpdate, isCommissioning { throw InteractionStatus.invalidCommand }
        let key = SigningKey()
        self.failSafe?.credentials = .pending(root: root, key: (key, isForUpdate))
        return try SigningRequest.encode(key: key)
    }

    fileprivate func addRoot(_ encoded: [UInt8], context: CommandContext) throws {
        guard let failSafe else { throw InteractionStatus.failsafeRequired }
        guard case .pending(nil, let key) = failSafe.credentials else { throw InteractionStatus.constraintError }
        guard let root = try? MatterCertificate(encoded: encoded), (try? root.checkIsSelfSignedRoot()) != nil else {
            throw InteractionStatus.invalidCommand
        }
        self.failSafe?.credentials = .pending(root: root, key: key)
        markChanged(AttributePath(endpoint: 0, cluster: 0x003e, attribute: 0x0004))
    }

    fileprivate func addFabric(_ fields: TLVValue, context: CommandContext) async throws -> TLVValue {
        guard let failSafe else { throw InteractionStatus.failsafeRequired }
        guard case .pending(let root, let key) = failSafe.credentials else { throw InteractionStatus.constraintError }
        let epochKey = try fields.field(2).octets(count: 16)
        let administrator = try NodeID(tlv: fields.field(3))
        let vendor = try VendorID(tlv: fields.field(4))
        guard let key else { return Self.response(.missingRequest) }
        guard !key.isForUpdate else { throw InteractionStatus.constraintError }
        guard let root else { return Self.response(.invalidCertificate, "no root certificate") }
        guard administrator.isOperational || (administrator.authenticatedTag.map { $0 & 0xffff != 0 } ?? false) else {
            return Self.response(.invalidAdministrator)
        }
        guard
            let index = (0..<254).lazy.map({ FabricIndex(rawValue: UInt8((Int(self.lastFabricIndex) + $0) % 254 + 1)) })
                .first(where: { candidate in
                    !fabrics.contains { $0.index == candidate }
                }), fabrics.count < maximumFabrics
        else { return Self.response(.tableFull) }

        let fabric: Fabric
        switch Self.fabric(fields, index: index, root: root, key: key.key, epochKey: epochKey, vendor: vendor) {
        case .success(let value): fabric = value
        case .failure(let refusal): return refusal.response
        }
        guard !fabrics.contains(where: { $0.root.publicKey == root.publicKey && $0.fabricID == fabric.fabricID }) else {
            return Self.response(.fabricConflict)
        }
        let peer = await layer.session(context.session)?.peer ?? .commissioning
        fabrics.append(fabric)
        lastFabricIndex = index.rawValue
        self.failSafe?.credentials = .used
        self.failSafe?.fabric = index
        guard case .array(let entries)? = values[Self.accessControlPath] else { throw InteractionStatus.failure }
        let entry = AccessControlEntry.administrator(administrator, fabric: index).tlv
        setValue(.array(entries + [entry]), at: Self.accessControlPath)
        recordAccessChange(.added, entry, by: peer)
        groupKeySets[index] = [0: .fields([0: .uint(0), 1: .uint(0), 2: .bytes(epochKey), 3: .uint(0)])]
        markFabricsChanged()
        try await advertise()
        return Self.response(.ok, fabric: index)
    }

    private struct Refusal: Error {
        var response: TLVValue
    }

    /// Checks the certificates of AddNOC or UpdateNOC.
    private static func fabric(
        _ fields: TLVValue, index: FabricIndex, root: MatterCertificate, key: SigningKey, epochKey: [UInt8],
        vendor: VendorID, label: String = ""
    ) -> Result<Fabric, Refusal> {
        do {
            let certificate = try MatterCertificate(encoded: fields.field(0).octets())
            let intermediate = try fields[1].map { try MatterCertificate(encoded: $0.octets()) }
            guard certificate.publicKey == key.publicKey else {
                return .failure(Refusal(response: response(.invalidPublicKey)))
            }
            return .success(
                try Fabric(
                    index: index, root: root, intermediate: intermediate, certificate: certificate, key: key,
                    epochKey: epochKey, vendorID: vendor, label: label))
        } catch MatterError.invalidCertificate(let reason) {
            return .failure(Refusal(response: response(.invalidCertificate, reason)))
        } catch {
            return .failure(Refusal(response: response(.invalidCertificate)))
        }
    }

    fileprivate func updateFabric(_ fields: TLVValue, context: CommandContext) async throws -> TLVValue {
        guard let failSafe else { throw InteractionStatus.failsafeRequired }
        guard case .pending(nil, let key) = failSafe.credentials else { throw InteractionStatus.constraintError }
        guard let key else { return Self.response(.missingRequest) }
        guard key.isForUpdate else { throw InteractionStatus.constraintError }
        guard let position = fabrics.firstIndex(where: { $0.index == context.fabric }) else {
            return Self.response(.invalidFabricIndex)
        }
        let old = fabrics[position]
        switch Self.fabric(
            fields, index: old.index, root: old.root, key: key.key, epochKey: old.epochKey, vendor: old.vendorID,
            label: old.label)
        {
        case .failure(let refusal): return refusal.response
        case .success(var new):
            guard new.fabricID == old.fabricID else { return Self.response(.invalidCertificate) }
            // There is an intermediate certificate or a signer of the vendor's statement, not both.
            guard new.intermediate == nil || old.vendorSigner == nil else { return Self.response(.missingRequest) }
            new.vendorStatement = old.vendorStatement
            new.vendorSigner = old.vendorSigner
            fabrics[position] = new
            self.failSafe?.credentials = .used
            markFabricsChanged()
            await layer.keepResumptions(of: fabrics)
            try await advertise()
            return Self.response(.ok, fabric: new.index)
        }
    }

    fileprivate func updateLabel(_ label: String, context: CommandContext) async throws -> TLVValue {
        guard label.utf8.count <= 32 else { throw InteractionStatus.constraintError }
        guard let position = fabrics.firstIndex(where: { $0.index == context.fabric }) else {
            return Self.response(.invalidFabricIndex)
        }
        guard label.isEmpty || !fabrics.contains(where: { $0.label == label && $0.index != context.fabric }) else {
            return Self.response(.labelConflict)
        }
        fabrics[position].label = label
        markFabricsChanged()
        try await save()
        return Self.response(.ok, fabric: context.fabric)
    }

    /// Keeps what proves the vendor of a fabric (section 11.18.6.14). Empty bytes remove it.
    fileprivate func setVendorProof(
        _ proof: OperationalCredentials.SetVIDVerificationStatement, context: CommandContext
    ) async throws {
        guard proof.vendorID != nil || proof.vidVerificationStatement != nil || proof.vendorVerification != nil else {
            throw InteractionStatus.invalidCommand
        }
        let (statement, signer) = (proof.vidVerificationStatement?.bytes, proof.vendorVerification?.bytes)
        guard proof.vendorID.map({ (1...0xfff4).contains($0.rawValue) }) ?? true,
            [nil, 0, Self.vendorStatementSize].contains(statement?.count), signer?.count ?? 0 <= 400,
            let position = fabrics.firstIndex(where: { $0.index == context.fabric })
        else { throw InteractionStatus.constraintError }
        let old = fabrics[position]
        guard signer == nil || old.intermediate == nil else { throw InteractionStatus.invalidCommand }

        var new = old
        if let vendor = proof.vendorID { new.vendorID = vendor }
        if let statement { new.vendorStatement = statement.isEmpty ? nil : statement }
        if let signer { new.vendorSigner = signer.isEmpty ? nil : signer }
        guard new != old else { return }
        fabrics[position] = new
        // The fail-safe of another fabric must not undo it.
        if let saved = failSafe?.fabrics.firstIndex(of: old) { failSafe?.fabrics[saved] = new }
        markFabricsChanged()
        try await save()
    }

    /// A version, the identifier of the signer's key and a signature.
    private static var vendorStatementSize: Int { 1 + 20 + 64 }

    /// Signs with the key of a fabric, so that an administrator of any fabric can verify its vendor (section 6.4.10).
    fileprivate func signVendorProof(
        _ request: OperationalCredentials.SignVIDVerificationRequest, context: CommandContext
    ) async throws -> OperationalCredentials.SignVIDVerificationResponse {
        guard request.challenge.bytes.count == 32,
            let fabric = fabrics.first(where: { $0.index == request.fabricIndex })
        else { throw InteractionStatus.constraintError }
        guard let session = await layer.session(context.session) else { throw ProtocolError.closed }
        let version: UInt8 = 1
        let binding =
            [version] + fabric.root.publicKey + fabric.fabricID.rawValue.bigEndianBytes
            + fabric.vendorID.rawValue.bigEndianBytes
        let message =
            [version] + request.challenge.bytes + session.attestationChallenge + [fabric.index.rawValue] + binding
            + (fabric.vendorStatement ?? [])
        return .init(
            fabricIndex: fabric.index, fabricBindingVersion: version,
            signature: OctetString(try fabric.key.sign(message)))
    }

    fileprivate func removeFabric(_ index: FabricIndex, context: CommandContext) async throws -> TLVValue {
        guard fabrics.contains(where: { $0.index == index }) else { return Self.response(.invalidFabricIndex) }
        try await removeFabric(index, keeping: context.session)
        if index == context.fabric, let session = context.session { endingSessions.insert(session) }
        return Self.response(.ok, fabric: index)
    }

    func removeFabric(_ index: FabricIndex, keeping session: SessionKey?) async throws {
        func without(_ list: TLVValue) -> TLVValue {
            guard case .array(let items) = list else { return list }
            return .array(items.filter { $0[0xfe] != index.tlv })
        }
        record(BasicInformation.Leave(fabric: index))
        await reportLast(BasicInformation.Leave.self) { if case .node(_, index, _) = $0 { true } else { false } }
        eventLog.forget(index)
        fabrics.removeAll { $0.index == index }
        forgetGroups(of: index)
        if let list = values[Self.accessControlPath] { setValue(without(list), at: Self.accessControlPath) }
        // An armed fail-safe must not bring it back.
        if let armed = failSafe {
            failSafe?.fabrics.removeAll { $0.index == index }
            failSafe?.identityProtectionKeys[index] = nil
            failSafe?.accessControl = without(armed.accessControl)
        }
        markFabricsChanged()
        if window?.opener?.fabric == index {
            window?.opener?.fabric = nil
            markWindowChanged()
        }
        await layer.closeSessions(except: session) { if case .node(_, index, _) = $0 { true } else { false } }
        await layer.keepResumptions(of: fabrics)
        await updateGroups()
        try await save()
        // Without a fabric, nobody could open the window again.
        if fabrics.isEmpty, window == nil { try await openCommissioningWindow(for: configuration.commissioningTimeout) }
        try await advertise()
    }
}
