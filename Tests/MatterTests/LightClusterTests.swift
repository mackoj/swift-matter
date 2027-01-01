import Matter
import Testing

/// The fields of the light commands, byte for byte as 0.6 sent them when they were written by hand.
@Suite("Light clusters")
struct LightClusterTests {
    static let commands: [(any ClusterCommand, TLVValue)] = [
        (OnOff.OffWithEffect(effect: 1, variant: 2), .fields([0: .uint(1), 1: .uint(2)])),
        (
            OnOff.OnWithTimedOff(onTime: .seconds(3), offWaitTime: .seconds(1), onlyWhenOn: true),
            .fields([0: .uint(1), 1: .uint(30), 2: .uint(10)])
        ),
        (LevelControl.MoveToLevel(level: 9), .fields([0: .uint(9), 1: .null, 2: .uint(0), 3: .uint(0)])),
        (LevelControl.Move(.down, rate: 4), .fields([0: .uint(1), 1: .uint(4), 2: .uint(0), 3: .uint(0)])),
        (
            LevelControl.StepWithOnOff(.up, size: 5, transitionTime: .seconds(1)),
            .fields([0: .uint(0), 1: .uint(5), 2: .uint(10), 3: .uint(0), 4: .uint(0)])
        ),
        (LevelControl.Stop(), .fields([0: .uint(0), 1: .uint(0)])),
        (
            ColorControl.MoveToHue(hue: 7, direction: .down),
            .fields([0: .uint(7), 1: .uint(3), 2: .uint(0), 3: .uint(0), 4: .uint(0)])
        ),
        (
            // One byte is all this command has for the time.
            ColorControl.StepHue(.down, size: 6, transitionTime: .seconds(60)),
            .fields([0: .uint(3), 1: .uint(6), 2: .uint(255), 3: .uint(0), 4: .uint(0)])
        ),
        (
            ColorControl.MoveColor(rateX: -2, rateY: 3),
            .fields([0: .int(-2), 1: .int(3), 2: .uint(0), 3: .uint(0)])
        ),
        (
            ColorControl.StepColorTemperature(.up, size: 8, minimum: 100, maximum: 400),
            .fields([0: .uint(1), 1: .uint(8), 2: .uint(0), 3: .uint(100), 4: .uint(400), 5: .uint(0), 6: .uint(0)])
        ),
        (
            ColorControl.ColorLoopSet([.action, .time], action: .startFromCurrentHue, time: .seconds(25)),
            .fields([
                0: .uint(5), 1: .uint(2), 2: .uint(1), 3: .uint(25), 4: .uint(0), 5: .uint(0), 6: .uint(0),
            ])
        ),
        (ColorControl.StopMoveStep(), .fields([0: .uint(0), 1: .uint(0)])),
    ]

    @Test func commandsKeepTheirFields() throws {
        for (command, fields) in Self.commands {
            #expect(command.tlv == fields)
            #expect(try type(of: command).init(tlv: fields).tlv == fields)
        }
    }

    @Test func aLevelCommandMayLeaveItsPaceOut() throws {
        #expect(try LevelControl.MoveToLevel(tlv: .fields([0: .uint(9)])) == LevelControl.MoveToLevel(level: 9))
    }

    @Test func aValueFromANewerDeviceIsKept() throws {
        #expect(try ColorControl.DriftCompensation(tlv: .uint(9)).tlv == .uint(9))
        #expect(try ColorControl.LoopFields(tlv: .uint(0x81)).tlv == .uint(0x81))
        #expect(throws: TLVError.unexpectedValue) { try ColorControl.DriftCompensation(tlv: .uint(256)) }
    }

    @Test func aMissingFieldIsRefused() {
        #expect(throws: TLVError.unexpectedValue) { try LevelControl.MoveToLevel(tlv: .fields([1: .uint(9)])) }
    }
}
