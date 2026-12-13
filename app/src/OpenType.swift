import Foundation

struct OpenTypeInfo {
    var family: String?
    var typographicFamily: String?
    var subfamily: String?
    var typographicSubfamily: String?
    var fullName: String?
    var postScriptName: String?
    var weight: Int?
    var width: Int?
    var embedding: Int?
    var hasVariableAxes: Bool = false
    /// OS/2 sFamilyClass（高字节是类别：1-5 衬线、7 手写、8 无衬线、9-10 装饰）。
    var familyClass: Int?
    /// PANOSE bFamilyType：2 文字、3 手写、4 装饰、5 符号。
    var panoseFamilyType: Int?
    /// PANOSE bSerifStyle：2-10 衬线风格，11-15 无衬线。
    var panoseSerifStyle: Int?
}

/// 最小 OpenType 解析：只读 name / OS/2 / fvar，够做家族分组和字重识别。
enum OpenTypeParser {
    static func parse(data: Data) -> OpenTypeInfo? {
        guard data.count >= 12 else { return nil }

        let signature = data.beU32(0)
        // ttcf（字体集合）暂不走这条路径，交给 CoreText 回退。
        guard signature == 0x0001_0000 || signature == 0x4F54_544F || signature == 0x7472_7565 else {
            return nil
        }

        let tableCount = Int(data.beU16(4))
        var tables: [String: (offset: Int, length: Int)] = [:]

        for index in 0..<tableCount {
            let base = 12 + index * 16
            guard base + 16 <= data.count else { break }
            let tag = data.tag(base)
            let offset = Int(data.beU32(base + 8))
            let length = Int(data.beU32(base + 12))
            guard offset >= 0, length >= 0 else { continue }
            tables[tag] = (offset, length)
        }

        var info = OpenTypeInfo()
        info.hasVariableAxes = tables["fvar"] != nil

        if let name = tables["name"] {
            parseNames(data, tableOffset: name.offset, into: &info)
        }

        if let os2 = tables["OS/2"], os2.offset + 10 <= data.count {
            let weight = Int(data.beU16(os2.offset + 4))
            let width = Int(data.beU16(os2.offset + 6))
            let embedding = Int(data.beU16(os2.offset + 8))
            if weight >= 1 && weight <= 1000 { info.weight = weight }
            if width >= 1 && width <= 9 { info.width = width }
            info.embedding = embedding
            // sFamilyClass（+30，Int16）与 PANOSE（+32 起 10 字节）
            if os2.offset + 42 <= data.count {
                info.familyClass = Int(Int16(bitPattern: data.beU16(os2.offset + 30)))
                info.panoseFamilyType = Int(data[os2.offset + 32])
                info.panoseSerifStyle = Int(data[os2.offset + 33])
            }
        }

        return info
    }

    private static func parseNames(_ data: Data, tableOffset: Int, into info: inout OpenTypeInfo) {
        guard tableOffset + 6 <= data.count else { return }

        let count = Int(data.beU16(tableOffset + 2))
        let stringOffset = Int(data.beU16(tableOffset + 4))
        var names: [UInt16: String] = [:]

        for index in 0..<count {
            let record = tableOffset + 6 + index * 12
            guard record + 12 <= data.count else { break }

            let platformID = data.beU16(record)
            let languageID = data.beU16(record + 4)
            let nameID = data.beU16(record + 6)
            let length = Int(data.beU16(record + 8))
            let offset = Int(data.beU16(record + 10))

            let start = tableOffset + stringOffset + offset
            guard length > 0, start >= 0, start + length <= data.count else { continue }
            let bytes = data.subdata(in: start..<(start + length))

            let value: String?
            if platformID == 0 || platformID == 3 {
                value = String(data: bytes, encoding: .utf16BigEndian)
            } else if platformID == 1 {
                value = String(data: bytes, encoding: .macOSRoman)
            } else {
                value = nil
            }

            guard let value, !value.isEmpty else { continue }
            // 英文优先；没有英文时保留任一语言。
            if names[nameID] == nil || languageID == 0x0409 {
                names[nameID] = value
            }
        }

        info.family = names[1]
        info.typographicFamily = names[16]
        info.subfamily = names[2]
        info.typographicSubfamily = names[17]
        info.fullName = names[4]
        info.postScriptName = names[6]
    }
}

private extension Data {
    func byte(_ offset: Int) -> UInt8 {
        self[startIndex + offset]
    }

    func beU16(_ offset: Int) -> UInt16 {
        (UInt16(byte(offset)) << 8) | UInt16(byte(offset + 1))
    }

    func beU32(_ offset: Int) -> UInt32 {
        (UInt32(byte(offset)) << 24)
            | (UInt32(byte(offset + 1)) << 16)
            | (UInt32(byte(offset + 2)) << 8)
            | UInt32(byte(offset + 3))
    }

    func tag(_ offset: Int) -> String {
        String(bytes: [
            byte(offset),
            byte(offset + 1),
            byte(offset + 2),
            byte(offset + 3)
        ], encoding: .ascii) ?? ""
    }
}
