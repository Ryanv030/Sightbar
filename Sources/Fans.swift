import Foundation
import IOKit

// Read only. The AppleSMC user client accepts an 80-byte message. Query
// metadata (9) before reading bytes (5), and reject unfamiliar formats.
enum Fans {
    private static func read(_ name:String, connection:io_connect_t) -> (UInt32,[UInt8])? {
        let key = name.utf8.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        var message = [UInt8](repeating:0,count:80)
        message.withUnsafeMutableBytes { $0.storeBytes(of:key,as:UInt32.self) }
        func request(_ command: UInt8) -> [UInt8]? {
            var count = 80
            var reply = [UInt8](repeating:0,count:count)
            message[42] = command
            let result = IOConnectCallStructMethod(connection,2,&message,message.count,&reply,&count)
            guard result == KERN_SUCCESS, count == 80, reply[40] == 0 else { return nil }
            return reply
        }
        guard let metadata = request(9) else { return nil }
        let size = metadata.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset:28,as:UInt32.self)) }
        let type = metadata.withUnsafeBytes { $0.loadUnaligned(fromByteOffset:32,as:UInt32.self) }
        guard (1...32).contains(size) else { return nil }
        message[28..<32] = metadata[28..<32]
        guard let result = request(5) else { return nil }
        return (type,Array(result[48..<(48+size)]))
    }

    static func decode(type:UInt32, bytes:[UInt8]) -> Int? {
        switch (type,bytes.count) {
        case (0x666c7420,4), (0x666c7400,4): // flt
            let rpm = bytes.withUnsafeBytes { $0.loadUnaligned(as:Float.self) }
            guard rpm.isFinite, (0...30000).contains(rpm) else { return nil }
            return Int(rpm.rounded())
        case (0x66706532,2): // fpe2
            return (Int(bytes[0])*256+Int(bytes[1]))/4
        default: return nil
        }
    }

    static func sample() -> [Int?] {
        let service = IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("AppleSMC"))
        guard service != 0 else { return [] }
        defer { IOObjectRelease(service) }
        var channel: io_connect_t = 0
        guard IOServiceOpen(service,mach_task_self_,0,&channel) == KERN_SUCCESS else { return [] }
        defer { IOServiceClose(channel) }
        guard let (_,data) = read("FNum",connection:channel), data.count == 1,
              (1...8).contains(data[0]) else { return [] }
        return (0..<Int(data[0])).map { index in
            guard let (type,bytes) = read("F\(index)Ac",connection:channel) else { return nil }
            return decode(type:type,bytes:bytes)
        }
    }
}
