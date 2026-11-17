import Foundation

/// The open pull request linked to a session's branch (PRD FR-12).
public struct PRStatus: Sendable, Equatable, Hashable {
    public enum CI: String, Sendable, Hashable { case pending, passing, failing, none }
    public enum Review: String, Sendable, Hashable { case required, approved, changesRequested, none }

    public var number: Int
    public var url: URL?
    public var title: String
    public var ci: CI
    public var review: Review
    public var isDraft: Bool
    public var checkedAt: Date

    public init(
        number: Int, url: URL?, title: String, ci: CI, review: Review, isDraft: Bool = false, checkedAt: Date
    ) {
        self.number = number
        self.url = url
        self.title = title
        self.ci = ci
        self.review = review
        self.isDraft = isDraft
        self.checkedAt = checkedAt
    }

    /// Needs the user's attention: CI failing or changes requested (FR-26).
    public var needsAttention: Bool { ci == .failing || review == .changesRequested }

    /// " · CI failing", " · changes requested", … for labels; empty when there's nothing to add.
    public var badgeSuffix: String {
        if ci == .failing { return " · CI failing" }
        if review == .changesRequested { return " · changes requested" }
        if isDraft { return " · draft" }
        if ci == .pending { return " · CI running" }
        if review == .approved { return ci == .passing ? " · approved, CI passing" : " · approved" }
        if ci == .passing { return " · CI passing" }
        return ""
    }
}
