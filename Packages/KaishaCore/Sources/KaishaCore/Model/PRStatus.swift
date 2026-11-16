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
    public var checkedAt: Date

    public init(number: Int, url: URL?, title: String, ci: CI, review: Review, checkedAt: Date) {
        self.number = number
        self.url = url
        self.title = title
        self.ci = ci
        self.review = review
        self.checkedAt = checkedAt
    }
}
