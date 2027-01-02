import Matter
import MatterClusters
import MatterTesting
import Testing

@Suite("Names")
struct NameTests {
    @Test func whatTheProtocolNumbersHasAName() {
        #expect(OnOff.id.name == "On/Off")
        #expect(OnOff.id.revision == 6)
        #expect(TemperatureMeasurement.measuredValue.id.name(in: TemperatureMeasurement.id) == "Measured Value")
        #expect(AttributeID.featureMap.name(in: OnOff.id) == "Feature Map")
        #expect(LevelControl.MoveToLevel.id.name(in: LevelControl.id) == "Move To Level")
        #expect(BasicInformation.StartUp.id.name(in: BasicInformation.id) == "Start Up")
        #expect(DeviceTypeID(rawValue: 0x0101).name == "Dimmable Light")
        #expect(DeviceTypeID(rawValue: 0x0101).revision == 3)
    }

    @Test func aTagHasAName() {
        #expect(Descriptor.Tag(namespace: 8, tag: 0).name == "Left")
        #expect(Descriptor.Tag(namespace: 0x10, tag: 47).name == "Kitchen")
        // The numbers of a manufacturer are its own.
        #expect(Descriptor.Tag(namespace: 8, tag: 0, manufacturer: 0xfff1).name == nil)
    }

    @Test func whatIsUnknownHasNoName() {
        #expect(ClusterID(rawValue: 0xfff1_fc05).name == nil)
        #expect(ClusterID(rawValue: 0xfff1_fc05).revision == nil)
        #expect(AttributeID(rawValue: 0x0000).name(in: 0xfff1_fc05) == nil)
        #expect(AttributeID(rawValue: 0x0eee).name(in: OnOff.id) == nil)
        #expect(DeviceTypeID(rawValue: 0xfff1_0001).name == nil)
        #expect(Descriptor.Tag(namespace: 8, tag: 200).name == nil)
        #expect(Descriptor.Tag(namespace: 200, tag: 0).name == nil)
    }
}
