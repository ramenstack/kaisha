import Testing

@testable import KaishaCore

@Suite("Notification health")
struct NotificationHealthTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let authorization: NotificationHealth.Authorization
        let signed: Bool
        let lastError: String?
        let expected: NotificationHealth
        var testDescription: String { "\(authorization), signed \(signed), error \(lastError ?? "none")" }
    }

    @Test(
        "status, signature and the last error decide it",
        arguments: [
            Case(authorization: .allowed, signed: true, lastError: nil, expected: .allowed),
            Case(authorization: .notDetermined, signed: true, lastError: nil, expected: .notAsked),
            Case(authorization: .denied, signed: true, lastError: nil, expected: .denied),
            Case(authorization: .allowed, signed: true, lastError: "Busy", expected: .failed("Busy")),
            // A denied or unasked status explains a failure better than the error text does.
            Case(authorization: .denied, signed: true, lastError: "Not allowed", expected: .denied),
            // An unsigned build is refused whatever the status says (2026-12-02, usernotificationsd).
            Case(authorization: .allowed, signed: false, lastError: nil, expected: .unsignedBuild),
            Case(authorization: .notDetermined, signed: false, lastError: "Not allowed", expected: .unsignedBuild),
        ])
    func make(_ c: Case) {
        let health = NotificationHealth.make(
            authorization: c.authorization, signatureMatchesBundleID: c.signed, lastError: c.lastError)
        #expect(health == c.expected)
    }

    @Test("only working notifications have no problem line")
    func problems() {
        #expect(NotificationHealth.allowed.problem == nil)
        for health: NotificationHealth in [.notAsked, .denied, .unsignedBuild, .failed("x")] {
            #expect(health.problem?.isEmpty == false, "\(health)")
        }
        #expect(NotificationHealth.failed("Too many requests").problem?.hasSuffix("Too many requests") == true)
    }

    @Test("the fix Settings offers")
    func fixes() {
        #expect(NotificationHealth.notAsked.fix == .askPermission)
        #expect(NotificationHealth.denied.fix == .openSystemSettings)
        #expect(NotificationHealth.failed("x").fix == .openSystemSettings)
        // Nothing in System Settings helps an unsigned build: it needs a signed install.
        #expect(NotificationHealth.unsignedBuild.fix == nil)
        #expect(NotificationHealth.allowed.fix == nil)
    }
}
