import Testing
@testable import RCKit

/// The request the community scripts hard-code, byte for byte.
private let knownRequest: [UInt8] = [0x55, 0x0D, 0x04, 0x33, 0x0A, 0x06, 0xEB, 0x34, 0x40, 0x06, 0x01, 0x74, 0x24]

@Suite struct DUMLTests {
    @Test func headerCRCMatchesKnownRequest() {
        #expect(DUML.crc8(knownRequest[0..<3]) == 0x33)
    }

    @Test func frameCRCMatchesKnownRequest() {
        #expect(DUML.crc16(knownRequest[0..<11]) == 0x2474)
    }

    @Test func encodesTheChannelRequestExactly() {
        #expect(RemoteProtocol.channelRequestBytes == knownRequest)
    }

    /// Captured from a real RC-N1 (USB product "C5"), which acknowledged it.
    @Test func encodesTheSimulatorModeRequestExactly() {
        #expect(RemoteProtocol.simulatorModeRequestBytes
            == [0x55, 0x0E, 0x04, 0x66, 0x0A, 0x06, 0xEB, 0x34, 0x40, 0x06, 0x24, 0x01, 0xD9, 0xEC])
    }

    @Test func roundTripsAFrame() throws {
        let frame = DUML.Frame(sender: 0x06, receiver: 0x0A, sequence: 0x1234, commandType: 0x80,
                               commandSet: 0x06, commandID: 0x01, payload: [1, 2, 3, 4, 5])
        let decoded = try #require(DUML.Frame(bytes: frame.encoded()))
        #expect(decoded == frame)
    }

    @Test func rejectsACorruptedFrame() {
        var bytes = knownRequest
        bytes[9] ^= 0xFF
        #expect(DUML.Frame(bytes: bytes) == nil)
    }

    @Test func decoderResynchronisesAfterGarbageAndSplitReads() {
        let frame = RemoteProtocol.channelRequestBytes
        var decoder = DUML.StreamDecoder()
        // Garbage that even contains a stray 0x55, then a frame cut in two, then a second frame.
        #expect(decoder.append([0x00, 0x55, 0x99, 0x12] + frame.prefix(5)).isEmpty)
        let frames = decoder.append(Array(frame.dropFirst(5)) + frame)
        #expect(frames.count == 2)
        #expect(decoder.droppedBytes == 4)
    }
}
