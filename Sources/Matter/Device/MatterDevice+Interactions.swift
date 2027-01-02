extension MatterDevice {
    /// Answers one exchange that a peer opened.
    func handle(_ message: Message, on exchange: Exchange) async {
        if message.isSecureChannel(.pbkdfParamRequest) {
            await pair(message.payload, on: exchange)
        } else if message.isSecureChannel(.sigma1) {
            _ = try? await CASE.respond(to: message.payload, exchange: exchange, fabrics: fabrics, on: layer)
        } else if message.protocolID == ProtocolID.interactionModel, let session = await layer.session(exchange.session)
        {
            do {
                try await interact(message, on: exchange, session: session, isTimed: false)
            } catch let error as TLVError {
                _ = error
                try? await layer.sendStatus(.invalidAction, on: exchange)
            } catch let status as InteractionStatus {
                try? await layer.sendStatus(status, on: exchange)
            } catch {
                // The peer is gone or broke the protocol: there is no one to answer.
            }
        }
    }

    /// Carries out a command or a write sent to a group, on each endpoint that is in it. Nothing is answered.
    func handle(_ message: MessageLayer.GroupMessage) async {
        guard message.message.protocolID == ProtocolID.interactionModel,
            let group = groups.first(where: { $0.fabric == message.fabric && $0.id == message.group })
        else { return }
        let peer = SessionPeer.group(group.id, fabric: group.fabric)
        switch InteractionOpcode(rawValue: message.message.opcode) {
        case .invokeRequest:
            guard let request = try? InvokeRequest(message.message.payload, endpoint: 0), !request.isTimed,
                var item = request.items.first, request.items.count == 1
            else { return }
            for endpoint in group.endpoints {
                item.path.endpoint = endpoint
                _ = await invoke(item, peer: peer, session: nil, isTimed: false)
            }
        case .writeRequest:
            guard let request = try? WriteRequest(message.message.payload), !request.isTimed else { return }
            let items = request.items.flatMap { item in
                group.endpoints.map { endpoint in
                    var item = item
                    item.path.endpoint = endpoint
                    return item
                }
            }
            var checked: [AttributePath: InteractionStatus?] = [:]
            _ = write(items, peer: peer, checked: &checked)
            try? await save()
        default: return
        }
    }

    private func pair(_ request: [UInt8], on exchange: Exchange) async {
        guard let window, !isPairing else {
            try? await layer.send(exchange, .statusReport, StatusReport.busy.encoded)
            return
        }
        isPairing = true
        defer { isPairing = false }
        do {
            _ = try await PASE.respond(to: request, exchange: exchange, verifier: window.verifier, on: layer) {
                await self.giveNewcomerTime()
            }
        } catch {
            self.window?.failures += 1
            // Twenty guesses close the window (section 5.5).
            if let failures = self.window?.failures, failures >= 20 { await closeWindow() }
        }
    }

    /// A newcomer has a minute to say how long it needs (section 5.5), unless a commissioning is under way.
    private func giveNewcomerTime() {
        if failSafe == nil { startFailSafe(seconds: 60, fabric: nil) }
    }

    private func interact(
        _ message: Message, on exchange: Exchange, session: SecureSession, isTimed: Bool
    ) async throws {
        switch InteractionOpcode(rawValue: message.opcode) {
        case .readRequest:
            let request = try ReadRequest(message.payload)
            guard request.isValid else { throw InteractionStatus.invalidAction }
            let items = reportItems(for: request, peer: session.peer)
            let events = eventReports(for: request, peer: session.peer)
            try await report(
                ReportData.chunks(of: items, events: events, subscription: nil), on: exchange, isRead: true)
        case .subscribeRequest:
            try await subscribe(SubscribeRequest(message.payload), on: exchange, session: session)
        case .writeRequest:
            try await write(message.payload, on: exchange, session: session, isTimed: isTimed)
        case .invokeRequest:
            let request = try InvokeRequest(message.payload)
            guard request.isTimed == isTimed else { throw InteractionStatus.timedRequestMismatch }
            // MaxPathsPerInvoke is 1.
            guard let item = request.items.first, request.items.count == 1 else {
                throw InteractionStatus.invalidAction
            }
            let result = await invoke(item, peer: session.peer, session: exchange.session, isTimed: isTimed)
            if endingSessions.remove(exchange.session) != nil { await layer.endSession(after: exchange) }
            if !request.suppressesResponse {
                try await layer.send(exchange, .invokeResponse, InvokeResponse(items: [result]).encoded)
            }
        case .timedRequest where !isTimed:
            let milliseconds = try TLVValue(decoding: message.payload).field(0).unsigned(UInt16.self)
            let deadline = ContinuousClock.now + .milliseconds(Int(milliseconds))
            try await layer.sendStatus(.success, on: exchange)
            // It waits past the deadline, to tell a late peer why it is refused.
            let next = try await layer.receive(exchange, timeout: .milliseconds(Int(milliseconds)) + .seconds(30))
            guard .now <= deadline else { throw InteractionStatus.timeout }
            guard
                next.opcode == InteractionOpcode.writeRequest.rawValue
                    || next.opcode == InteractionOpcode.invokeRequest.rawValue
            else { throw InteractionStatus.invalidAction }
            try await interact(next, on: exchange, session: session, isTimed: true)
        default: throw InteractionStatus.invalidAction
        }
    }

    // MARK: Access

    /// The fabric a peer acts for. During commissioning it is the one just added, if any.
    func fabric(of peer: SessionPeer) -> FabricIndex? {
        switch peer {
        case .commissioning: failSafe?.fabric
        case .node(_, let fabric, _), .group(_, let fabric): fabric
        }
    }

    func isAllowed(
        _ privilege: AccessPrivilege, peer: SessionPeer, cluster: ClusterID, endpoint: EndpointID
    ) -> Bool {
        if peer == .commissioning { return true }
        guard case .array(let entries)? = values[Self.accessControlPath] else { return false }
        let deviceTypes = endpoints[endpoint]?.deviceTypes.map(\.id) ?? []
        return entries.contains { entry in
            (try? AccessControlEntry(tlv: entry))?.grants(
                privilege, to: peer, cluster: cluster, endpoint: endpoint, deviceTypes: deviceTypes) ?? false
        }
    }

    // MARK: Read

    /// - Parameter changed: when set, only these attributes are reported.
    func reportItems(
        for request: ReadRequest, peer: SessionPeer, changed: Set<AttributePath>? = nil
    ) -> [AttributeReportItem] {
        var items: [AttributeReportItem] = []
        var seen: Set<AttributePath> = []
        for path in request.paths {
            // A path without wildcards gets an answer even when it leads nowhere.
            let isConcrete = path.endpoint != nil && path.cluster != nil && path.attribute != nil
            func fail(_ status: InteractionStatus) {
                if isConcrete, changed == nil {
                    items.append(AttributeReportItem(path: path, result: .failure(StatusCode(status))))
                }
            }
            let endpoints =
                path.endpoint.map { id in self.endpoints[id].map { [$0] } ?? [] }
                ?? self.endpoints.values.sorted { $0.id < $1.id }
            if endpoints.isEmpty { fail(.unsupportedEndpoint) }
            for endpoint in endpoints {
                let clusters = endpoint.clusters.filter { path.cluster == nil || $0.id == path.cluster }
                if clusters.isEmpty { fail(.unsupportedCluster) }
                for cluster in clusters {
                    let clusterPath = AttributePath(endpoint: endpoint.id, cluster: cluster.id)
                    let version = versions[clusterPath] ?? 0
                    if changed == nil, request.knownVersions[clusterPath] == version { continue }
                    let attributes = cluster.allAttributes.filter { path.attribute == nil || $0 == path.attribute }
                    if attributes.isEmpty { fail(.unsupportedAttribute) }
                    for attribute in attributes {
                        let complete = AttributePath(endpoint: endpoint.id, cluster: cluster.id, attribute: attribute)
                        if let changed, !changed.contains(complete) { continue }
                        let privilege = cluster.attributes[attribute]?.readPrivilege ?? .view
                        guard isAllowed(privilege, peer: peer, cluster: cluster.id, endpoint: endpoint.id) else {
                            fail(.unsupportedAccess)
                            continue
                        }
                        guard seen.insert(complete).inserted else { continue }
                        let value = currentValue(
                            of: cluster, at: complete, fabric: fabric(of: peer),
                            isFabricFiltered: request.isFabricFiltered)
                        items.append(AttributeReportItem(path: complete, dataVersion: version, result: .success(value)))
                    }
                }
            }
        }
        return items
    }

    private func currentValue(
        of cluster: ClusterServer, at path: AttributePath, fabric: FabricIndex?, isFabricFiltered: Bool
    ) -> TLVValue {
        guard let id = path.attribute, let server = cluster.attributes[id] else {
            return cluster.globalValue(path.attribute ?? 0)
        }
        let value: TLVValue =
            switch server.source {
            case .stored(let initial): values[path] ?? initial
            case .computed(let compute): compute(self, path.endpoint ?? 0, fabric)
            }
        guard let sensitive = server.sensitiveFields, case .array(let items) = value else { return value }
        return .array(
            items.compactMap { item in
                if item[0xfe] == fabric?.tlv { return item }
                guard !isFabricFiltered, case .structure(let members) = item else { return nil }
                return .structure(
                    members.filter { if case .context(let tag) = $0.tag { !sensitive.contains(tag) } else { true } })
            })
    }

    /// The refusals for the paths that lead nowhere, then the events from the request's first, in their order.
    private func eventReports(for request: ReadRequest, peer: SessionPeer) -> [EventReport] {
        let refusals = request.events.compactMap { path in
            eventProblem(path, peer: peer).map { EventReport(path: path, failure: $0) }
        }
        return refusals + newEvents(for: request, peer: peer, from: request.firstEvent)
    }

    private func newEvents(for request: ReadRequest, peer: SessionPeer, from first: UInt64) -> [EventReport] {
        guard !request.events.isEmpty else { return [] }
        return eventLog.entries.filter { entry in
            entry.record.number >= first && request.events.contains { $0.covers(entry.record.path) }
                && canRead(entry, peer: peer)
        }.map { EventReport($0.record) }
    }

    /// Another fabric's events stay hidden, whether the peer asks for a fabric filter or not (section 8.5.2).
    func canRead(_ entry: EventLog.Entry, peer: SessionPeer) -> Bool {
        guard let server = server(at: entry.record.path), let endpoint = entry.record.path.endpoint,
            let cluster = entry.record.path.cluster, entry.fabric == nil || entry.fabric == fabric(of: peer)
        else { return false }
        return isAllowed(server.readPrivilege, peer: peer, cluster: cluster, endpoint: endpoint)
    }

    /// Why a path without wildcards leads nowhere.
    private func eventProblem(_ path: EventPath, peer: SessionPeer) -> InteractionStatus? {
        guard let endpoint = path.endpoint, let clusterID = path.cluster, let event = path.event else { return nil }
        guard endpoints[endpoint] != nil else { return .unsupportedEndpoint }
        guard let cluster = cluster(clusterID, on: endpoint) else { return .unsupportedCluster }
        guard let server = cluster.events[event] else { return .unsupportedEvent }
        return isAllowed(server.readPrivilege, peer: peer, cluster: clusterID, endpoint: endpoint)
            ? nil : .unsupportedAccess
    }

    /// Sends a report, waiting for the peer to take each message.
    private func report(_ chunks: [ReportData], on exchange: Exchange, isRead: Bool) async throws {
        for var chunk in chunks {
            chunk.suppressesResponse = isRead && !chunk.hasMore
            try await layer.send(exchange, .reportData, chunk.encoded)
            if !chunk.suppressesResponse {
                _ = try await layer.expect(exchange, .statusResponse, timeout: .seconds(30))
            }
        }
    }

    // MARK: Write

    private func write(
        _ payload: [UInt8], on exchange: Exchange, session: SecureSession, isTimed: Bool
    ) async throws {
        var payload = payload
        // A list is cleared, then filled item by item: the check made before the first write holds for the rest, or
        // the access control list would lock its own writer out.
        var checked: [AttributePath: InteractionStatus?] = [:]
        while true {
            let request = try WriteRequest(payload)
            guard request.isTimed == isTimed else { throw InteractionStatus.timedRequestMismatch }
            let statuses = write(request.items, peer: session.peer, checked: &checked)
            if request.items.contains(where: { $0.path == Self.groupKeyMapPath }) { await updateGroups() }
            try await save()
            if !request.suppressesResponse {
                try await layer.send(exchange, .writeResponse, WriteResponse(statuses: statuses).encoded)
            }
            guard request.hasMore else { return }
            payload = try await layer.expect(exchange, .writeRequest, timeout: .seconds(30)).payload
        }
    }

    private func write(
        _ items: [WriteRequest.Item], peer: SessionPeer, checked: inout [AttributePath: InteractionStatus?]
    ) -> [WriteResponse.AttributeStatus] {
        items.map { item in
            var status = StatusCode(.success)
            do {
                if checked[item.path] == nil { checked[item.path] = .some(writeProblem(item, peer: peer)) }
                if let problem = checked[item.path] ?? nil { throw problem }
                try apply(item, peer: peer)
            } catch {
                status = StatusCode(for: error)
            }
            return WriteResponse.AttributeStatus(path: item.path, appends: item.appends, status: status)
        }
    }

    private func writeProblem(_ item: WriteRequest.Item, peer: SessionPeer) -> InteractionStatus? {
        guard let endpoint = item.path.endpoint, let clusterID = item.path.cluster, let attribute = item.path.attribute
        else { return .invalidAction }
        guard endpoints[endpoint] != nil else { return .unsupportedEndpoint }
        guard let cluster = cluster(clusterID, on: endpoint) else { return .unsupportedCluster }
        if ClusterServer.isGlobal(attribute) { return .unsupportedWrite }
        guard let server = cluster.attributes[attribute] else { return .unsupportedAttribute }
        guard let privilege = server.writePrivilege else { return .unsupportedWrite }
        guard isAllowed(privilege, peer: peer, cluster: clusterID, endpoint: endpoint) else {
            return .unsupportedAccess
        }
        if server.sensitiveFields != nil, fabric(of: peer) == nil { return .unsupportedAccess }
        if let version = item.dataVersion,
            version != versions[AttributePath(endpoint: endpoint, cluster: clusterID)]
        {
            return .dataVersionMismatch
        }
        return nil
    }

    private func apply(_ item: WriteRequest.Item, peer: SessionPeer) throws {
        guard let server = server(at: item.path) else { throw InteractionStatus.unsupportedAttribute }
        let old = values[item.path] ?? .null
        var new = item.value
        var accessChange: (from: [TLVValue], to: [TLVValue])?
        if server.sensitiveFields != nil, let fabric = fabric(of: peer) {
            // A fabric changes its own items only.
            guard case .array(let all) = old else { throw InteractionStatus.failure }
            let others = all.filter { $0[0xfe] != fabric.tlv }
            let own = all.filter { $0[0xfe] == fabric.tlv }
            let written = item.appends ? [item.value] : try item.value.elements()
            let stamped = try written.map { value -> TLVValue in
                guard case .structure(let members) = value else { throw InteractionStatus.invalidDataType }
                return .structure(
                    members.filter { $0.tag != .context(0xfe) } + [TLVElement(tag: .context(0xfe), value: fabric.tlv)])
            }
            let mine = (item.appends ? own : []) + stamped
            try server.validate(.array(mine))
            new = .array(others + mine)
            if item.path == Self.accessControlPath { accessChange = (item.appends ? [] : own, stamped) }
        } else if item.appends {
            guard case .array(let all) = old else { throw InteractionStatus.invalidDataType }
            new = .array(all + [item.value])
            try server.validate(new)
        } else {
            try server.validate(new)
        }
        setValue(new, at: item.path)
        if let accessChange { recordAccessChange(from: accessChange.from, to: accessChange.to, by: peer) }
        if item.path.cluster == Identify.id, item.path.attribute == Identify.identifyTime.id,
            let endpoint = item.path.endpoint
        {
            identify(for: try WholeSeconds(tlv: new), endpoint: endpoint)
        }
        if item.path.cluster == OnOff.id, let endpoint = item.path.endpoint { updateLightTimer(endpoint) }
    }

    // MARK: Invoke

    private func invoke(
        _ item: InvokeRequest.Item, peer: SessionPeer, session: SessionKey?, isTimed: Bool
    ) async -> InvokeResponse.Item {
        func answer(_ status: StatusCode) -> InvokeResponse.Item {
            InvokeResponse.Item(path: item.path, result: .failure(status), reference: item.reference)
        }
        let path = item.path
        guard endpoints[path.endpoint] != nil else { return answer(StatusCode(.unsupportedEndpoint)) }
        guard let cluster = cluster(path.cluster, on: path.endpoint) else {
            return answer(StatusCode(.unsupportedCluster))
        }
        guard let command = cluster.commands[path.command] else { return answer(StatusCode(.unsupportedCommand)) }
        guard isAllowed(command.privilege, peer: peer, cluster: path.cluster, endpoint: path.endpoint) else {
            return answer(StatusCode(.unsupportedAccess))
        }
        guard isTimed || !command.isTimed else { return answer(StatusCode(.needsTimedInteraction)) }
        let context = CommandContext(
            device: self, endpoint: path.endpoint, fabric: fabric(of: peer), session: session)
        guard context.fabric != nil || !command.isFabricScoped else { return answer(StatusCode(.unsupportedAccess)) }
        do {
            let fields = try await command.perform(item.fields ?? .structure([]), context)
            guard let response = command.responseID, let fields else { return answer(StatusCode(.success)) }
            var responsePath = path
            responsePath.command = response
            return InvokeResponse.Item(path: responsePath, result: .success(fields), reference: item.reference)
        } catch is TLVError {
            return answer(StatusCode(.invalidCommand))
        } catch {
            return answer(StatusCode(for: error))
        }
    }

    // MARK: Subscribe

    private func subscribe(_ request: SubscribeRequest, on exchange: Exchange, session: SecureSession) async throws {
        guard request.minInterval <= request.maxInterval, request.maxInterval > 0 else {
            throw InteractionStatus.invalidAction
        }
        // At least one path must lead to something the peer may read.
        var everything = request.read
        everything.knownVersions = [:]
        guard request.read.isValid,
            reportItems(for: everything, peer: session.peer).contains(where: { (try? $0.result.get()) != nil })
                || request.read.events.contains(where: { mayHaveEvents($0, peer: session.peer) })
        else { throw InteractionStatus.invalidAction }
        if !request.keepsOthers {
            for (id, other) in subscriptions where other.peer == session.peer { cancelSubscription(id) }
        }
        guard subscriptions.values.count(where: { $0.peer == session.peer }) < 16 else {
            throw InteractionStatus.resourceExhausted
        }
        var id = UInt32.random(in: 1 ... .max)
        while subscriptions[id] != nil { id = .random(in: 1 ... .max) }
        // It records changes from now on, and reports them once the first report is through.
        subscriptions[id] = Subscription(
            session: session.localID, peer: session.peer, request: request.read,
            minInterval: .seconds(Int(request.minInterval)), maxInterval: .seconds(Int(request.maxInterval)),
            nextEvent: eventLog.nextNumber)
        do {
            let items = reportItems(for: request.read, peer: session.peer)
            let events = eventReports(for: request.read, peer: session.peer)
            try await report(
                ReportData.chunks(of: items, events: events, subscription: id), on: exchange, isRead: false)
            try await layer.send(
                exchange, .subscribeResponse, SubscribeResponse(id: id, maxInterval: request.maxInterval).encoded)
        } catch {
            cancelSubscription(id)
            throw error
        }
        subscriptions[id]?.state = .waiting(since: .now, due: nil)
        scheduleReport(id)
    }

    /// Whether the peer may read the event a path names, or, as the SDK has it, see a cluster when it names none.
    private func mayHaveEvents(_ path: EventPath, peer: SessionPeer) -> Bool {
        endpoints.values.contains { endpoint in
            (path.endpoint ?? endpoint.id) == endpoint.id
                && endpoint.clusters.contains { cluster in
                    guard (path.cluster ?? cluster.id) == cluster.id,
                        let privilege = path.event.map({ cluster.events[$0]?.readPrivilege }) ?? .view
                    else { return false }
                    return isAllowed(privilege, peer: peer, cluster: cluster.id, endpoint: endpoint.id)
                }
        }
    }

    private func cancelSubscription(_ id: UInt32) {
        subscriptions.removeValue(forKey: id)?.timer?.cancel()
    }

    /// Plans the next report: soon after a change, or before the subscriber gives the device up for lost.
    func scheduleReport(_ id: UInt32) {
        guard let subscription = subscriptions[id], case .waiting(let since, let planned) = subscription.state else {
            return
        }
        // The margin leaves time for retransmissions.
        let hasNews = !subscription.changed.isEmpty || subscription.isUrgent
        let interval = hasNews ? subscription.minInterval : subscription.maxInterval * 3 / 4
        // Even at once, changes made together go in one report.
        let due = max(since + interval, .now + .milliseconds(10))
        // Later changes don't put a report off, and one that is due may have started.
        if let planned, planned <= due { return }
        subscription.timer?.cancel()
        subscriptions[id]?.state = .waiting(since: since, due: due)
        subscriptions[id]?.timer = Task { [weak self] in
            do { try await Task.sleep(until: due, clock: .continuous) } catch { return }
            await self?.reportChanges(id)
        }
    }

    private func reportChanges(_ id: UInt32) async {
        guard let session = subscriptions[id]?.session, case .waiting? = subscriptions[id]?.state else { return }
        subscriptions[id]?.state = .reporting
        guard await layer.isOpen(session) else { return cancelSubscription(id) }
        guard let subscription = subscriptions[id] else { return }
        subscriptions[id]?.changed = []
        subscriptions[id]?.nextEvent = eventLog.nextNumber
        subscriptions[id]?.isUrgent = false
        let items = reportItems(for: subscription.request, peer: subscription.peer, changed: subscription.changed)
        let events = newEvents(for: subscription.request, peer: subscription.peer, from: subscription.nextEvent)
        let exchange = await layer.open(on: .secure(session))
        do {
            try await report(
                ReportData.chunks(of: items, events: events, subscription: id), on: exchange, isRead: false)
            await layer.close(exchange)
            subscriptions[id]?.state = .waiting(since: .now, due: nil)
            scheduleReport(id)
        } catch {
            // The subscriber is gone, or no longer knows the subscription.
            await layer.close(exchange)
            cancelSubscription(id)
        }
    }

    /// Reports an event to those who follow it, when nothing may come after it on their sessions. It waits for a second at
    /// most.
    func reportLast<Event: ClusterEvent>(
        _ event: Event.Type, to isConcerned: (SessionPeer) -> Bool
    ) async {
        let path = EventPath(Event.self, endpoint: 0)
        let followers = subscriptions.filter { _, subscription in
            subscription.state != .starting && isConcerned(subscription.peer)
                && subscription.request.events.contains { $0.covers(path) }
        }.keys
        guard !followers.isEmpty else { return }
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                await withTaskGroup(of: Void.self) { group in
                    for id in followers { group.addTask { await self.reportEverything(id) } }
                }
            }
            group.addTask { try? await Task.sleep(for: .seconds(1)) }
            await group.next()
            group.cancelAll()
        }
    }

    /// Reports until there is nothing left, after any report under way.
    private func reportEverything(_ id: UInt32) async {
        while let subscription = subscriptions[id], !Task.isCancelled,
            subscription.state == .reporting || subscription.nextEvent < eventLog.nextNumber
        {
            if subscription.state == .reporting {
                try? await Task.sleep(for: .milliseconds(10))
            } else {
                await reportChanges(id)
            }
        }
    }
}
