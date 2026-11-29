import Foundation

/// Files a bill under the right family member using the name printed on it.
enum OwnerMatcher {
    static let honorifics: Set<String> = ["mr", "mrs", "ms", "miss", "smt", "shri", "shree", "sri", "kumari", "km", "dr"]

    static func words(_ name: String) -> [String] {
        name.lowercased()
            .split { !$0.isLetter }
            .map(String.init)
            .filter { $0.count >= 2 && !honorifics.contains($0) }
    }

    /// "Renuka Deshmukh" matches a member called "Renuka", "Renuka Deshmukh" or "Renuka D".
    static func match(_ billName: String, in members: [FamilyMember]) -> FamilyMember? {
        let bill = words(billName)
        guard let first = bill.first else { return nil }
        if let exact = members.first(where: { words($0.name) == bill }) { return exact }
        return members.first { member in
            let memberWords = words(member.name)
            return memberWords.first == first || memberWords.contains(first)
        }
    }
}
