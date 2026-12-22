import Foundation

public enum CSV {
    public static func make(_ rows: [[String]]) -> String {
        // The BOM lets Excel open Japanese text correctly.
        "\u{FEFF}" + rows.map { $0.map(field).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    static func field(_ value: String) -> String {
        // A leading formula character would run as a formula in a spreadsheet.
        let safe = value.first.map { "=+-@".contains($0) } == true ? "'" + value : value
        return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
