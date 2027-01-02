import Foundation

struct CodingItem: Identifiable {
    let id: Int
    let block, name, value: String
    var options: [String] = []
}

// nume și valori din KOMBI.csv; doar afișare
func codingItems(_ lines: [String], _ file: String) -> [CodingItem] {
    var blocks: [String: [UInt8]] = [:]
    for line in lines {
        let p = line.split(separator: "=").map(String.init)
        guard p.count == 2 else { continue }
        let h = Array(p[1])
        blocks[p[0]] = stride(from: 0, to: h.count - 1, by: 2).compactMap { UInt8(String(h[$0...$0+1]), radix: 16) }
    }
    guard let url = Bundle.main.url(forResource: file, withExtension: "csv"),
          let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
    var items: [CodingItem] = []
    for (i, row) in text.split(whereSeparator: \.isNewline).enumerated() {
        let c = row.split(separator: ";", omittingEmptySubsequences: false).map(String.init)
        guard c.count == 6, let s = Int(c[1]), let e = Int(c[2]), let mask = Int(c[3]),
              let d = blocks[c[0]], s <= e, e < d.count else { continue }
        var hex = d[s...e].map { String(format: "%02X", $0) }.joined()
        if mask != 0 && s == e { hex = String(format: "%02X", (Int(d[s]) & mask) >> mask.trailingZeroBitCount) }
        let meaning = c[5].split(separator: "|").first { $0.hasPrefix(hex + "=") }?.dropFirst(hex.count + 1)
        items.append(CodingItem(id: i, block: c[0], name: c[4], value: meaning.map(String.init) ?? hex,
            options: c[5].split(separator: "|").compactMap { $0.split(separator: "=", maxSplits: 1).dropFirst().first.map(String.init) }
                .reduce(into: []) { if !$0.contains($1) { $0.append($1) } }))
    }
    return items
}

