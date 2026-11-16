import Foundation
import Testing

@testable import KaishaCore

@Test("JSONValue parses a registry-shaped object")
func jsonValueParses() throws {
    let value = try JSONValue(data: Data(#"{"pid": 42, "name": "x", "ok": true}"#.utf8))
    #expect(value["pid"]?.int == 42)
    #expect(value["name"]?.string == "x")
    #expect(value["ok"]?.bool == true)
}
