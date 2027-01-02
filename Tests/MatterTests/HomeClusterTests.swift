import Matter
import MatterClusters
import MatterTesting
import Testing

/// The clusters of sensors, closures, climate and appliances.
@Suite("Home clusters")
struct HomeClusterTests {
    // MARK: Families

    /// What an app writes once for every appliance.
    private func describe<C: ModeCluster>(_ cluster: C.Type, of node: MatterNode) async throws -> String? {
        let current = try await node.read(C.currentMode, endpoint: 1)
        return try await node.read(C.supportedModes, endpoint: 1).first { $0.mode == current }?.label
    }

    private func change<C: ModeCluster>(_ cluster: C.Type, of node: MatterNode, to mode: UInt8) async throws -> Bool {
        try await node.invoke(ModeBase.ChangeToMode<C>(newMode: mode), endpoint: 1).status == .success
    }

    private func server<C: ModeCluster>(_ cluster: C.Type, _ modes: [C.ModeOption]) -> ClusterServer {
        ClusterServer(C.self, revision: 3) { cluster in
            cluster.add(C.supportedModes, modes)
            cluster.add(C.currentMode, modes[0].mode)
            cluster.on(ModeBase.ChangeToMode<C>.self) { command, context in
                guard modes.contains(where: { $0.mode == command.newMode }) else {
                    return .init(status: .unsupportedMode)
                }
                try await context.set(C.currentMode, to: command.newMode)
                return .init(status: .success)
            }
        }
    }

    @Test func oneFunctionChangesTheModeOfAnyAppliance() async throws {
        // Given
        let oven = server(
            OvenMode.self,
            [
                .init(label: "Bake", mode: 1, modeTags: [.init(value: .bake)]),
                .init(label: "Grill", mode: 2, modeTags: [.init(value: .grill)]),
            ])
        let washer = server(
            LaundryWasherMode.self,
            [
                .init(label: "Cotton", mode: 7, modeTags: [.init(value: .normal)]),
                .init(label: "Wool", mode: 8, modeTags: [.init(value: .delicate), .init(value: .quiet)]),
            ])
        let home = Home()
        _ = try await home.device(
            endpoints: [.init(id: 1, deviceTypes: [.init(id: 0x007b, revision: 2)], clusters: [oven, washer])])
        let node = try await home.controller().commission(code: code(), attestation: policy)

        // When, then
        #expect(try await describe(OvenMode.self, of: node) == "Bake")
        #expect(try await change(OvenMode.self, of: node, to: 2))
        #expect(try await describe(OvenMode.self, of: node) == "Grill")
        #expect(try await change(LaundryWasherMode.self, of: node, to: 8))
        #expect(try await describe(LaundryWasherMode.self, of: node) == "Wool")
        #expect(try await !change(LaundryWasherMode.self, of: node, to: 2))
    }

    /// The same number is another thing for another appliance, so the types differ.
    @Test func eachApplianceHasItsOwnTags() throws {
        let tag = TLVValue.fields([1: .uint(16384)])
        #expect(try OvenMode.Tag(tlv: tag).value == .bake)
        #expect(try RvcRunMode.Tag(tlv: tag).value == .idle)
        #expect(try OvenMode.Tag(tlv: .fields([0: .uint(0xfff1), 1: .uint(3)])).vendorID == .test)
    }

    @Test func aRobotSharesTheStatesOfAnAppliance() throws {
        #expect(OperationalState.operationalState.id == RvcOperationalState.operationalState.id)
        #expect(RvcOperationalState.Pause.Cluster.id == 0x0061)
        #expect(OvenCavityOperationalState.Start.Cluster.id == 0x0048)
        #expect(RvcOperationalState.GoHome.id == 0x80)
        #expect(try RvcOperationalState.State(tlv: .uint(66)) == .docked)
        let response = TLVValue.fields([0: .fields([0: .uint(3), 2: .string("Close the door")])])
        let answer = try OperationalState.Start.Response(tlv: response)
        #expect(answer.error.code == .commandInvalidInState && answer.error.details == "Close the door")
        #expect(answer.tlv == response)
    }

    @Test func alarmsKeepTheirOwnBits() throws {
        let fields = TLVValue.fields([0: .uint(1), 1: .uint(0), 2: .uint(0x81), 3: .uint(1)])
        let notice = try RefrigeratorAlarm.Notify(tlv: fields)
        #expect(notice.active == .doorOpen && notice.state.contains(.doorOpen))
        #expect(notice.tlv == fields)
        #expect(DishwasherAlarm.Reset(alarms: [.drainError, .doorError]).tlv == .fields([0: .uint(6)]))
        #expect(TemperatureAlarm.id == 0x0064 && TemperatureAlarm.state.id == 0x0002)
    }

    // MARK: Lock and thermostat

    @Test func aLockTakesTheDigitsOfACode() {
        let code = OctetString(Array("1234".utf8))
        #expect(DoorLock.UnlockDoor(pinCode: code).tlv == .fields([0: .bytes([0x31, 0x32, 0x33, 0x34])]))
        #expect(DoorLock.UnlockDoor.isTimed && !DoorLock.GetUser.isTimed)
        #expect(
            DoorLock.UnlockWithTimeout(timeout: .seconds(30)).tlv == .fields([0: .uint(30)]))
    }

    /// The field has the number of a field that is left out elsewhere, but here it says who did it.
    @Test func aLockTellsWhoOpenedIt() throws {
        let fields = TLVValue.fields([
            0: .uint(1), 1: .uint(7), 2: .null, 3: .uint(2), 4: .uint(9),
            5: .array([.fields([0: .uint(1), 1: .uint(4)])]),
        ])
        let event = try DoorLock.LockOperation(tlv: fields)
        #expect(event.operationSource == .remote && event.userIndex == nil && event.sourceNode == NodeID(rawValue: 9))
        #expect(event.credentials == [.init(type: .pin, index: 4)])
        #expect(event.tlv == fields)
    }

    @Test func aValveTellsNothingFromForever() throws {
        #expect(ValveConfigurationAndControl.Open().tlv == .fields([:]))
        #expect(ValveConfigurationAndControl.Open(duration: .some(nil)).tlv == .fields([0: .null]))
        #expect(
            ValveConfigurationAndControl.Open(duration: .seconds(60), level: 50).tlv
                == .fields([0: .uint(60), 1: .uint(50)]))
    }

    /// The SDK has no program with these two, so the numbers are those of its description.
    @Test func aClosureMovesAndTellsWhereItIs() throws {
        #expect(
            ClosureControl.MoveTo(position: .moveToFullyOpen, latch: false, speed: .high).tlv
                == .fields([0: .uint(1), 1: .bool(false), 2: .uint(3)]))
        #expect(
            ClosureDimension.SetTarget(position: .percent(50)).tlv == .fields([0: .uint(5000)]))
        #expect(ClosureControl.MoveTo.isTimed && !ClosureControl.GroupedMoveTo.isTimed)
        let state = TLVValue.fields([0: .uint(0), 1: .null, 3: .bool(true)])
        let value = try ClosureControl.OverallCurrentState(tlv: state)
        #expect(value.position == .fullyClosed && value.latch == .some(nil) && value.isSecure == true)
        #expect(value.tlv == state)
    }

    @Test func anAlarmOfTemperaturesHasItsThresholds() {
        let command = TemperatureAlarm.SetTemperatureAlarmThresholds(criticalOverTemperatureThreshold: .celsius(8))
        #expect(type(of: command).id == 0x80 && command.tlv == .fields([0: .int(800)]))
    }

    // MARK: Units

    @Test(arguments: [(0, 0), (1, 1), (10, 10_001), (500, 26_991), (100_000, 50_001), (.infinity, 0xfffe), (0.5, 0)])
    func aLightIsTheNearestOne(lux: Double, rawValue: UInt16) {
        #expect(Illuminance.lux(lux).rawValue == rawValue)
    }

    @Test func aLightComesBack() {
        #expect(Illuminance(rawValue: 0).lux == 0)
        #expect(Illuminance.lux(.nan).rawValue == 0)
        #expect(abs(Illuminance(rawValue: 30_001).lux - 1_000) < 1e-9)
        for rawValue in stride(from: UInt16(1), to: 0xfffe, by: 97) {
            #expect(Illuminance.lux(Illuminance(rawValue: rawValue).lux).rawValue == rawValue)
        }
    }

    @Test func aMeasureTellsItsUnit() {
        #expect(Pressure.kilopascals(101.3).rawValue == 1013 && Pressure(rawValue: -5).kilopascals == -0.5)
        #expect(Flow.cubicMetersPerHour(1.25).rawValue == 13 && Flow(rawValue: 13).cubicMetersPerHour == 1.3)
        #expect(ElapsedSeconds(.seconds(100_000)).duration == .seconds(100_000))
        #expect(ElapsedSeconds(.seconds(-1)) == .zero)
    }
}
