import Foundation

/// Minimal stored (uncompressed) ZIP writer for Export All.
/// No dependencies; valid ZIP readable by Files/AirDrop recipients.
enum ZipWriter {
    static func zip(files: [(name: String, data: Data)]) -> Data {
        var out = Data()
        var central = Data()
        func u16(_ v: UInt16, into data: inout Data) {
            var x = v.littleEndian; data.append(Data(bytes: &x, count: 2))
        }
        func u32(_ v: UInt32, into data: inout Data) {
            var x = v.littleEndian; data.append(Data(bytes: &x, count: 4))
        }
        for file in files {
            let nameData = Data(file.name.utf8)
            let crc = crc32(file.data)
            let offset = UInt32(out.count)
            u32(0x04034b50, into: &out)          // local file header
            u16(20, into: &out)                  // version needed
            u16(0x0800, into: &out)              // UTF-8 filename flag
            u16(0, into: &out)                   // stored
            u16(0, into: &out); u16(0x21, into: &out)  // time/date (1980-01-01)
            u32(crc, into: &out)
            u32(UInt32(file.data.count), into: &out)
            u32(UInt32(file.data.count), into: &out)
            u16(UInt16(nameData.count), into: &out)
            u16(0, into: &out)
            out.append(nameData)
            out.append(file.data)

            u32(0x02014b50, into: &central)      // central directory
            u16(20, into: &central); u16(20, into: &central)
            u16(0x0800, into: &central)
            u16(0, into: &central)
            u16(0, into: &central); u16(0x21, into: &central)
            u32(crc, into: &central)
            u32(UInt32(file.data.count), into: &central)
            u32(UInt32(file.data.count), into: &central)
            u16(UInt16(nameData.count), into: &central)
            u16(0, into: &central); u16(0, into: &central)
            u16(0, into: &central); u16(0, into: &central)
            u32(0, into: &central)
            u32(offset, into: &central)
            central.append(nameData)
        }
        let centralOffset = UInt32(out.count)
        out.append(central)
        u32(0x06054b50, into: &out)              // end of central directory
        u16(0, into: &out); u16(0, into: &out)
        u16(UInt16(files.count), into: &out)
        u16(UInt16(files.count), into: &out)
        u32(UInt32(central.count), into: &out)
        u32(centralOffset, into: &out)
        u16(0, into: &out)
        return out
    }

    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = (crc >> 1) ^ (0xEDB8_8320 & (0 &- (crc & 1)))
            }
        }
        return crc ^ 0xFFFF_FFFF
    }
}
