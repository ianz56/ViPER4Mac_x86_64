// ViPER4Mac/Persistence/WavDecoder.swift
import Foundation

/// Stateless WAV file decoder — reads PCM samples from .wav files
/// into Float arrays suitable for the convolver kernel buffer.
enum WavDecoder {
    
    /// Returns the number of audio channels in a WAV file (from the fmt chunk).
    static func channelCount(_ data: Data) -> Int {
        guard data.count >= 44 else { return 1 }
        let channels: UInt16 = data.withUnsafeBytes { $0.load(fromByteOffset: 22, as: UInt16.self) }
        return Int(UInt16(littleEndian: channels))
    }
    
    /// Decodes a WAV file's PCM data to an array of normalised Floats.
    /// Supports 16-bit int, 24-bit int, and 32-bit float PCM.
    static func decodeToFloat(_ data: Data) -> [Float]? {
        guard data.count >= 44 else { return nil }
        
        let riff = String(data: data[0 ..< 4], encoding: .ascii)
        let wave = String(data: data[8 ..< 12], encoding: .ascii)
        guard riff == "RIFF", wave == "WAVE" else { return nil }
        
        var audioFormat: UInt16 = 0
        var bitsPerSample: UInt16 = 0
        var dataBytes: Data?
        
        var pos = 12
        while pos + 8 <= data.count {
            let chunkId = String(data: data[pos ..< pos + 4], encoding: .ascii) ?? ""
            let chunkSize: UInt32 = data.withUnsafeBytes {
                $0.load(fromByteOffset: pos + 4, as: UInt32.self)
            }
            let size = Int(UInt32(littleEndian: chunkSize))
            let contentStart = pos + 8
            
            switch chunkId {
            case "fmt ":
                guard contentStart + 16 <= data.count else { return nil }
                audioFormat = data.withUnsafeBytes {
                    $0.load(fromByteOffset: contentStart, as: UInt16.self)
                }
                audioFormat = UInt16(littleEndian: audioFormat)
                bitsPerSample = data.withUnsafeBytes {
                    $0.load(fromByteOffset: contentStart + 14, as: UInt16.self)
                }
                bitsPerSample = UInt16(littleEndian: bitsPerSample)
            case "data":
                let end = min(contentStart + size, data.count)
                dataBytes = data[contentStart ..< end]
            default:
                break
            }
            pos = contentStart + size
            if pos % 2 != 0 { pos += 1 }
        }
        
        guard let pcmData = dataBytes else { return nil }
        
        if audioFormat == 3 && bitsPerSample == 32 {
            // 32-bit float
            let count = pcmData.count / 4
            return pcmData.withUnsafeBytes { buf in
                (0 ..< count).map { buf.load(fromByteOffset: $0 * 4, as: Float.self) }
            }
        } else if audioFormat == 1 && bitsPerSample == 16 {
            // 16-bit signed integer
            let count = pcmData.count / 2
            return pcmData.withUnsafeBytes { buf in
                (0 ..< count).map {
                    Float(Int16(littleEndian: buf.load(fromByteOffset: $0 * 2, as: Int16.self))) / 32768.0
                }
            }
        } else if audioFormat == 1 && bitsPerSample == 24 {
            // 24-bit signed integer (packed, 3 bytes per sample)
            let count = pcmData.count / 3
            var result = [Float](repeating: 0, count: count)
            pcmData.withUnsafeBytes { buf in
                for i in 0 ..< count {
                    let b0 = Int32(buf.load(fromByteOffset: i * 3, as: UInt8.self))
                    let b1 = Int32(buf.load(fromByteOffset: i * 3 + 1, as: UInt8.self))
                    let b2 = Int32(buf.load(fromByteOffset: i * 3 + 2, as: UInt8.self))
                    // Sign-extend: b2 is the MSB in little-endian 24-bit
                    let val = (b2 << 24) | (b1 << 16) | (b0 << 8)
                    result[i] = Float(val) / Float(Int32.max)
                }
            }
            return result
        }
        return nil
    }
}
