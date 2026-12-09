import Foundation

let fm = FileManager.default
let roots = ["App", "LiveActivity", "Shared", "Sources/GAlarmCore"]
let catalogURL = URL(fileURLWithPath: "Sources/GAlarmCore/GIconCatalog.swift")
let catalog = try String(contentsOf: catalogURL, encoding: .utf8)
let literal = try NSRegularExpression(pattern: #""([^"]+)""#)
func matches(_ rx: NSRegularExpression, _ source: String) -> [String] {
    rx.matches(in: source, range: NSRange(source.startIndex..., in: source)).compactMap { match in
        Range(match.range(at: 1), in: source).map { String(source[$0]) }
    }
}
let declared = matches(literal, catalog)
let usage = try NSRegularExpression(pattern: #"(?:systemName|systemImage|systemImageName|symbol):\s*"([^"]+)""#)
var count = 0, lines = 0
var used = Set<String>()
for root in roots {
    let enumerator = fm.enumerator(atPath: root)!
    while let file = enumerator.nextObject() as? String {
        guard file.hasSuffix(".swift") else { continue }
        let source = try String(contentsOfFile: root + "/" + file, encoding: .utf8)
        count += 1; lines += source.split(separator: "\n", omittingEmptySubsequences: false).count
        used.formUnion(matches(usage, source))
    }
}
let missing = used.subtracting(declared)
guard missing.isEmpty, Set(declared).count == declared.count, count > 0 else {
    fatalError("Missing or duplicate SF Symbols catalog entries: \(missing)")
}
print("SOURCE AUDIT: \(count) Swift source files, \(lines) lines; \(used.count) literal symbol names covered by \(declared.count) catalog entries. iOS rendering NOT verified.")
