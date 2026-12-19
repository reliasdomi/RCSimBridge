import Testing
@testable import RCKit

/// Builds a 38-byte channel-values reply carrying the given raw values at the known offsets.
func makeReply(_ values: [UInt16]) -> DUML.Frame {
    // Payload starts at frame offset 11, so frame offsets 13/16/19/22/25 are payload 2/5/8/11/14.
    var payload = [UInt8](repeating: 0, count: 38 - DUML.minimumFrameLength)
    for (index, value) in values.enumerated() {
        let offset = 2 + index * 3
        payload[offset] = UInt8(value & 0xFF)
        payload[offset + 1] = UInt8(value >> 8)
    }
    return DUML.Frame(sender: 0x06, receiver: 0x0A, sequence: 0x34EB, commandType: 0x80,
                      commandSet: 0x06, commandID: 0x01, payload: payload)
}

@Suite struct RemoteProtocolTests {
    @Test func replyIs38BytesLikeTheRealRemote() {
        #expect(makeReply([1024, 1024, 1024, 1024, 1024]).encoded().count == 38)
    }

    @Test func parsesEachChannelFromItsOffset() throws {
        let raw = try #require(RemoteProtocol.rawSticks(from: makeReply([1100, 1200, 1300, 1400, 1500])))
        #expect(raw == RawSticks(rightHorizontal: 1100, rightVertical: 1200, leftVertical: 1300,
                                 leftHorizontal: 1400, cameraDial: 1500))
    }

    @Test func ignoresOtherCommands() {
        // Our own request echoes back with the same command but no channel data: not a reading.
        #expect(RemoteProtocol.rawSticks(from: RemoteProtocol.channelRequest) == nil)
        let other = DUML.Frame(sender: 6, receiver: 10, sequence: 0, commandType: 0, commandSet: 0x00, commandID: 0x0E,
                               payload: [UInt8](repeating: 0, count: 30))
        #expect(RemoteProtocol.rawSticks(from: other) == nil)
    }

    @Test func normalisesTheFullRange() {
        #expect(RemoteProtocol.normalize(364) == -1)
        #expect(RemoteProtocol.normalize(1024) == 0)
        #expect(RemoteProtocol.normalize(1684) == 1)
        #expect(RemoteProtocol.normalize(1354) == 0.5)
        #expect(RemoteProtocol.normalize(0) == -1)
        #expect(RemoteProtocol.normalize(4000) == 1)
    }
}
