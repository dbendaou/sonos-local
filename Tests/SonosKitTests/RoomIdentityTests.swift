import Foundation
import Testing
@testable import SonosKit

@Suite struct RoomIdentityTests {
    @Test func sliderZeroSitsInTheMiddleOfBassRange() {
        let range = -10.0...10.0
        #expect(SliderScale.fraction(value: 0, range: range) == 0.5)
        #expect(SliderScale.fraction(value: -10, range: range) == 0)
        #expect(SliderScale.fraction(value: 10, range: range) == 1)
        #expect(SliderScale.fraction(value: -2, range: range) == 0.4)
        #expect(SliderScale.value(fraction: 0.5, range: range) == 0)
        #expect(SliderScale.snapped(0.4, range: -10...10) == 0)
        #expect(SliderScale.snapped(-2.4, range: -10...10) == -2)
        #expect(SliderScale.snapped(12, range: -10...10) == 10)
    }

    @Test func balanceMapsChannelVolumesToTheOfficialLabel() {
        #expect(SpeakerBalance.position(left: 100, right: 100) == 0)
        #expect(SpeakerBalance.position(left: 80, right: 100) == 2)
        #expect(SpeakerBalance.position(left: 100, right: 80) == -2)
        #expect(SpeakerBalance.label(2) == "+2R")
        #expect(SpeakerBalance.label(-2) == "+2L")
        #expect(SpeakerBalance.label(0) == "0")
        let right = SpeakerBalance.channels(position: 2)
        #expect(right.left == 80)
        #expect(right.right == 100)
        let left = SpeakerBalance.channels(position: -2)
        #expect(left.left == 100)
        #expect(left.right == 80)
    }

    @Test func deviceDescriptionReadsDisplayName() throws {
        let xml = """
        <root>
          <device>
            <deviceType>urn:schemas-upnp-org:device:ZonePlayer:1</deviceType>
            <roomName>Play</roomName>
            <modelName>Sonos Play</modelName>
            <displayName>Play</displayName>
            <modelNumber>S44</modelNumber>
            <UDN>uuid:RINCON_PLAY01400</UDN>
          </device>
        </root>
        """
        let speaker = try DeviceDescriptionParser.parse(xml, fallbackHost: "192.168.1.40", fallbackPort: 1400)
        #expect(speaker.modelName == "Sonos Play")
        #expect(speaker.displayName == "Play")
        #expect(speaker.shortModelName == "Play")
        #expect(SpeakerModel.shortName(displayName: "", modelName: "Sonos Ray") == "Ray")
        #expect(SpeakerModel.productLine(isStereoPair: true, model: "One") == "Stereo pair · One")
        #expect(SpeakerModel.productLine(isStereoPair: false, model: "Ray") == "Ray")
    }

    @Test func stereoPairHidesTheRightSpeakerAndKeepsOneRoom() throws {
        let xml = """
        <ZoneGroupState>
          <ZoneGroups>
            <ZoneGroup Coordinator="RINCON_PLAY" ID="RINCON_PLAY:1">
              <ZoneGroupMember UUID="RINCON_PLAY" Location="http://192.168.1.40:1400/xml/device_description.xml" ZoneName="Play" Invisible="0"/>
            </ZoneGroup>
            <ZoneGroup Coordinator="RINCON_LEFT" ID="RINCON_LEFT:2">
              <ZoneGroupMember UUID="RINCON_LEFT" Location="http://192.168.1.50:1400/xml/device_description.xml" ZoneName="Salon" ChannelMapSet="RINCON_LEFT:LF,LF;RINCON_RIGHT:RF,RF"/>
              <ZoneGroupMember UUID="RINCON_RIGHT" Location="http://192.168.1.51:1400/xml/device_description.xml" ZoneName="Salon" Invisible="1" ChannelMapSet="RINCON_LEFT:LF,LF;RINCON_RIGHT:RF,RF"/>
            </ZoneGroup>
            <ZoneGroup Coordinator="RINCON_RAY" ID="RINCON_RAY:3">
              <ZoneGroupMember UUID="RINCON_RAY" Location="http://192.168.1.60:1400/xml/device_description.xml" ZoneName="Salon" HTSatChanMapSet="RINCON_RAY:LF,RF;RINCON_SUB:SW">
                <Satellite UUID="RINCON_SUB" Location="http://192.168.1.61:1400/xml/device_description.xml" ZoneName="Salon" Invisible="1" HTSatChanMapSet="RINCON_RAY:LF,RF;RINCON_SUB:SW"/>
              </ZoneGroupMember>
            </ZoneGroup>
          </ZoneGroups>
        </ZoneGroupState>
        """
        let groups = try ZoneGroupParser.parse(xml)
        #expect(groups.count == 3)
        #expect(groups[1].isStereoPair)
        #expect(groups[1].visibleMembers.map(\.uuid) == ["RINCON_LEFT"])
        #expect(groups[1].members.contains { $0.uuid == "RINCON_RIGHT" && $0.isHidden })
        #expect(groups[2].visibleMembers.map(\.uuid) == ["RINCON_RAY"])
        #expect(groups[2].members.contains { $0.uuid == "RINCON_SUB" && $0.isSatellite && $0.isHidden })
        #expect(groups[2].isStereoPair == false)

        let play = DiscoveredSpeaker(uuid: "RINCON_PLAY", name: "Play", modelName: "Sonos Play", modelNumber: "S1", softwareVersion: "", serialNumber: "", host: "192.168.1.40", port: 1400, displayName: "Play")
        let left = DiscoveredSpeaker(uuid: "RINCON_LEFT", name: "Salon", modelName: "Sonos One", modelNumber: "S13", softwareVersion: "", serialNumber: "", host: "192.168.1.50", port: 1400, displayName: "One")
        let right = DiscoveredSpeaker(uuid: "RINCON_RIGHT", name: "Salon", modelName: "Sonos One", modelNumber: "S13", softwareVersion: "", serialNumber: "", host: "192.168.1.51", port: 1400, displayName: "One")
        let ray = DiscoveredSpeaker(uuid: "RINCON_RAY", name: "Salon", modelName: "Sonos Ray", modelNumber: "S36", softwareVersion: "", serialNumber: "", host: "192.168.1.60", port: 1400, displayName: "Ray")
        let sub = DiscoveredSpeaker(uuid: "RINCON_SUB", name: "Salon", modelName: "Sonos Sub", modelNumber: "S26", softwareVersion: "", serialNumber: "", host: "192.168.1.61", port: 1400, displayName: "Sub")
        let snapshot = SnapshotBuilder.make(
            devices: [
                "RINCON_PLAY": play,
                "RINCON_LEFT": left,
                "RINCON_RIGHT": right,
                "RINCON_RAY": ray,
                "RINCON_SUB": sub,
            ],
            groups: groups,
            playback: [:],
            volumes: [:],
            groupVolumes: [:],
            discovering: false,
            hasCompletedDiscovery: true
        )
        #expect(snapshot.groups.count == 3)
        let names = snapshot.groups.map(\.name)
        #expect(names.filter { $0 == "Salon" }.count == 2)
        let pair = try #require(snapshot.groups.first { $0.coordinatorUUID == "RINCON_LEFT" })
        #expect(pair.isStereoPair)
        #expect(pair.productLine == "Stereo pair · One")
        #expect(pair.members.map(\.uuid) == ["RINCON_LEFT"])
        let bar = try #require(snapshot.groups.first { $0.coordinatorUUID == "RINCON_RAY" })
        #expect(bar.productLine == "Ray")
        #expect(snapshot.groups.contains { $0.coordinatorUUID == "RINCON_RIGHT" } == false)
        #expect(snapshot.groups.contains { $0.coordinatorUUID == "RINCON_SUB" } == false)
    }

    @Test func nestedStereoSatelliteIsNotASecondRoom() throws {
        let xml = """
        <ZoneGroupState>
          <ZoneGroups>
            <ZoneGroup Coordinator="RINCON_LEFT" ID="RINCON_LEFT:2">
              <ZoneGroupMember UUID="RINCON_LEFT" Location="http://192.168.1.50:1400/xml/device_description.xml" ZoneName="Salon" ChannelMapSet="RINCON_LEFT:LF,LF;RINCON_RIGHT:RF,RF">
                <Satellite UUID="RINCON_RIGHT" Location="http://192.168.1.51:1400/xml/device_description.xml" ZoneName="Salon" ChannelMapSet="RINCON_LEFT:LF,LF;RINCON_RIGHT:RF,RF"/>
              </ZoneGroupMember>
            </ZoneGroup>
          </ZoneGroups>
        </ZoneGroupState>
        """
        let groups = try ZoneGroupParser.parse(xml)
        #expect(groups[0].isStereoPair)
        #expect(groups[0].visibleMembers.count == 1)
        #expect(groups[0].members.count == 2)

        let left = DiscoveredSpeaker(uuid: "RINCON_LEFT", name: "Salon", modelName: "Sonos One", modelNumber: "S13", softwareVersion: "", serialNumber: "", host: "192.168.1.50", port: 1400, displayName: "One")
        let right = DiscoveredSpeaker(uuid: "RINCON_RIGHT", name: "Salon", modelName: "Sonos One", modelNumber: "S13", softwareVersion: "", serialNumber: "", host: "192.168.1.51", port: 1400, displayName: "One")
        let snapshot = SnapshotBuilder.make(
            devices: ["RINCON_LEFT": left, "RINCON_RIGHT": right],
            groups: groups,
            playback: [:],
            volumes: [:],
            groupVolumes: [:],
            discovering: false,
            hasCompletedDiscovery: true
        )
        #expect(snapshot.groups.count == 1)
        #expect(snapshot.groups[0].name == "Salon")
        #expect(snapshot.groups[0].productLine == "Stereo pair · One")
    }

    @Test func channelMapWithoutInvisibleStillHidesTheRightSpeaker() throws {
        let xml = """
        <ZoneGroupState>
          <ZoneGroups>
            <ZoneGroup Coordinator="RINCON_LEFT" ID="RINCON_LEFT:2">
              <ZoneGroupMember UUID="RINCON_LEFT" Location="http://192.168.1.50:1400/xml/device_description.xml" ZoneName="Salon" ChannelMapSet="RINCON_LEFT:LF,LF;RINCON_RIGHT:RF,RF"/>
              <ZoneGroupMember UUID="RINCON_RIGHT" Location="http://192.168.1.51:1400/xml/device_description.xml" ZoneName="Salon" ChannelMapSet="RINCON_LEFT:LF,LF;RINCON_RIGHT:RF,RF"/>
            </ZoneGroup>
          </ZoneGroups>
        </ZoneGroupState>
        """
        let groups = try ZoneGroupParser.parse(xml)
        #expect(groups[0].visibleMembers.map(\.uuid) == ["RINCON_LEFT"])
        #expect(groups[0].members.first { $0.uuid == "RINCON_RIGHT" }?.isHidden == true)
        #expect(ChannelMap.isStereoPair("RINCON_LEFT:LF,LF;RINCON_RIGHT:RF,RF"))
        #expect(ChannelMap.isSecondary(uuid: "RINCON_RIGHT", map: "RINCON_LEFT:LF,LF;RINCON_RIGHT:RF,RF"))
        #expect(ChannelMap.isSecondary(uuid: "RINCON_RAY", map: "RINCON_RAY:LF,RF;RINCON_SUB:SW") == false)
    }
}
