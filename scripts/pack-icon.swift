import Foundation

// Assemble standard PNG-backed ICNS records. The PNGs are produced by sips;
// this step preserves their bytes and alpha channel, without re-encoding them.
let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    fatalError("Usage: pack-icon.swift INPUT.iconset OUTPUT.icns")
}
let directory = URL(fileURLWithPath: arguments[1], isDirectory: true)
let output = URL(fileURLWithPath: arguments[2])
let records: [(type: String, filename: String, pixels: UInt32)] = [
    ("icp4", "icon_16x16.png", 16),
    ("icp5", "icon_32x32.png", 32),
    ("icp6", "icon_32x32@2x.png", 64),
    ("ic07", "icon_128x128.png", 128),
    ("ic08", "icon_256x256.png", 256),
    ("ic09", "icon_512x512.png", 512),
    ("ic10", "icon_512x512@2x.png", 1024),
    ("ic11", "icon_16x16@2x.png", 32),
    ("ic12", "icon_32x32@2x.png", 64),
    ("ic13", "icon_128x128@2x.png", 256),
    ("ic14", "icon_256x256@2x.png", 512)
]

func appendUInt32(_ value: UInt32, to data: inout Data) {
    var bigEndian = value.bigEndian
    withUnsafeBytes(of: &bigEndian) { data.append(contentsOf: $0) }
}
func uint32(at index: Int, in data: Data) -> UInt32 {
    data[index..<(index + 4)].reduce(0) { ($0 << 8) | UInt32($1) }
}

let pngSignature: [UInt8] = [137, 80, 78, 71, 13, 10, 26, 10]
var contents = Data()
for record in records {
    let data = try Data(contentsOf: directory.appendingPathComponent(record.filename))
    guard data.count >= 29, data.prefix(8).elementsEqual(pngSignature),
          uint32(at: 16, in: data) == record.pixels,
          uint32(at: 20, in: data) == record.pixels else {
        fatalError("Invalid PNG dimensions for " + record.filename)
    }
    contents.append(contentsOf: record.type.utf8)
    appendUInt32(UInt32(data.count + 8), to: &contents)
    contents.append(data)
}
var result = Data("icns".utf8)
appendUInt32(UInt32(contents.count + 8), to: &result)
result.append(contents)
try result.write(to: output, options: .atomic)
