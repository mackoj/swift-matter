/// The client's side of the interactions, over one session.
struct InteractionClient: Sendable {
    let layer: MessageLayer
    let session: UInt16
    /// Covers a slow device, such as one that connects to a network before it answers.
    var timeout = Duration.seconds(30)

    private func withExchange<T: Sendable>(_ body: (Exchange) async throws -> T) async throws -> T {
        let exchange = await layer.open(on: .secure(session))
        do {
            let result = try await body(exchange)
            await layer.close(exchange)
            return result
        } catch {
            await layer.close(exchange)
            throw error
        }
    }

    func read(_ paths: [AttributePath], isFabricFiltered: Bool = true) async throws -> [AttributeReport] {
        try await withExchange { exchange in
            try await layer.send(
                exchange, .readRequest, ReadRequest(paths: paths, isFabricFiltered: isFabricFiltered).encoded)
            return try await collectReports(exchange).attributes
        }
    }

    func readEvents(_ paths: [EventPath], from firstEvent: UInt64) async throws -> [EventReport] {
        try await withExchange { exchange in
            let request = ReadRequest(paths: [], events: paths, firstEvent: firstEvent)
            try await layer.send(exchange, .readRequest, request.encoded)
            return try await collectReports(exchange).events
        }
    }

    /// A whole report.
    struct Report: Sendable {
        var attributes: [AttributeReport] = []
        var events: [EventReport] = []
        var subscription: UInt32?
    }

    /// Reads the messages of a report, and acknowledges each.
    ///
    /// - Parameter first: the first message, when it has been read already.
    func collectReports(
        _ exchange: Exchange, first: ReportData? = nil
    ) async throws -> Report {
        var events: [EventReport] = []
        var items: [AttributeReportItem] = []
        var report: ReportData
        if let first { report = first } else { report = try await nextReport(exchange) }
        while true {
            items += report.items
            events += report.events
            if !report.suppressesResponse { try await layer.sendStatus(.success, on: exchange) }
            if !report.hasMore {
                return Report(
                    attributes: ReportData.reports(from: items), events: events, subscription: report.subscription)
            }
            report = try await nextReport(exchange)
        }
    }

    private func nextReport(_ exchange: Exchange) async throws -> ReportData {
        try ReportData(await layer.expect(exchange, .reportData, timeout: timeout).payload)
    }

    func write(_ value: TLVValue, to path: AttributePath) async throws {
        // A long list goes one item at a time, after an empty one that clears it (section 10.6.4.3.1).
        var items = [WriteRequest.Item(path: path, value: value)]
        if case .array(let values) = value {
            items = [WriteRequest.Item(path: path, value: .array([]))]
            items += values.map { WriteRequest.Item(path: path, appends: true, value: $0) }
        }
        let request = WriteRequest(items: items).encoded
        guard request.count <= ReportData.budget else { throw MatterError.status(.resourceExhausted, clusterCode: nil) }
        try await withExchange { exchange in
            try await layer.send(exchange, .writeRequest, request)
            let response = try WriteResponse(await layer.expect(exchange, .writeResponse, timeout: timeout).payload)
            for item in response.statuses where item.status.status != .success {
                throw MatterError.status(item.status.status, clusterCode: item.status.clusterCode)
            }
        }
    }

    /// Returns the response command's fields, or `nil` when the answer is a mere success.
    func invoke(_ path: CommandPath, fields: TLVValue, isTimed: Bool) async throws -> TLVValue? {
        try await withExchange { exchange in
            if isTimed {
                try await layer.sendTimedRequest(milliseconds: 10_000, on: exchange)
                _ = try await layer.expect(exchange, .statusResponse, timeout: timeout)
            }
            let request = InvokeRequest(items: [.init(path: path, fields: fields)], isTimed: isTimed)
            try await layer.send(exchange, .invokeRequest, request.encoded)
            let response = try InvokeResponse(await layer.expect(exchange, .invokeResponse, timeout: timeout).payload)
            guard let item = response.items.first else { throw MatterError.protocolViolation("empty response") }
            switch item.result {
            case .success(let fields): return fields
            case .failure(let code) where code.status == .success: return nil
            case .failure(let code): throw MatterError.status(code.status, clusterCode: code.clusterCode)
            }
        }
    }

    func invoke<Command: ClusterCommand>(_ command: Command, endpoint: EndpointID) async throws -> Command.Response {
        let fields = try await invoke(
            CommandPath(endpoint: endpoint, cluster: Command.Cluster.id, command: Command.id), fields: command.tlv,
            isTimed: Command.isTimed)
        return try Command.Response(tlv: fields ?? .structure([]))
    }

    /// Opens a subscription. `register` is called with its identifier as soon as it is known, before any update can
    /// arrive.
    func subscribe(
        to read: ReadRequest, minInterval: UInt16, maxInterval: UInt16,
        register: @Sendable (UInt32) async -> Void
    ) async throws -> (report: Report, response: SubscribeResponse) {
        try await withExchange { exchange in
            let request = SubscribeRequest(
                read: read, keepsOthers: true, minInterval: minInterval, maxInterval: maxInterval)
            try await layer.send(exchange, .subscribeRequest, request.encoded)
            let report = try await collectReports(exchange)
            if let id = report.subscription { await register(id) }
            let response = try SubscribeResponse(
                await layer.expect(exchange, .subscribeResponse, timeout: timeout).payload)
            return (report, response)
        }
    }
}
