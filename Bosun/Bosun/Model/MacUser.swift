import Foundation

/// The person using this Mac, for `source:` in new tickets and the rules of a new backlog.
nonisolated enum MacUser {
    /// First name from the user account, otherwise the account name.
    static var firstName: String {
        let fullName = NSFullUserName()
        let name = PersonNameComponentsFormatter().personNameComponents(from: fullName)?.givenName ?? fullName
        return name.isEmpty ? NSUserName() : name
    }
}
