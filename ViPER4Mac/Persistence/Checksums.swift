// ViPER4Mac/Persistence/Checksums.swift
import Foundation

/// Stateless hash and CRC helpers used by the convolver kernel loader
/// and DDC file management.
enum Checksums {
    
    /// FNV-1a 32-bit hash — used to generate a stable kernel ID from a filename.
    static func stableHash(_ string: String) -> Int {
        var hash: UInt32 = 0x811C_9DC5
        for byte in string.utf8 {
            hash ^= UInt32(byte)
            hash &*= 0x0100_0193
        }
        return Int(hash)
    }
    
    /// Standard CRC-32 (Ethernet polynomial) — used to verify convolver kernel data integrity.
    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0 ..< 8 {
                crc = (crc >> 1) ^ (crc & 1 != 0 ? 0xEDB8_8320 : 0)
            }
        }
        return crc ^ 0xFFFF_FFFF
    }
}
