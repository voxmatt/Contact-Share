import XCTest
@testable import ContactShare

final class ContactShareTests: XCTestCase {
    func testFileNameSanitizerReplacesDisallowedCharacters() {
        let sanitized = FileNameSanitizer.sanitize("Ada / Lovelace: CTO?")
        XCTAssertEqual(sanitized, "Ada - Lovelace- CTO-")
    }

    func testSearchMatchesPhoneDigits() {
        let item = ContactListItem(
            id: "1",
            displayName: "Ada Lovelace",
            secondaryText: nil,
            sectionKey: "A",
            normalizedIndex: SearchNormalizer.normalized("Ada Lovelace ada@example.com"),
            digitIndex: SearchNormalizer.digitsOnly("(312) 555-1212"),
            thumbnailImageData: nil
        )

        XCTAssertTrue(item.matches(query: "5551212"))
        XCTAssertTrue(item.matches(query: "ada"))
        XCTAssertFalse(item.matches(query: "grace"))
    }

    func testSectionKeyFallsBackToHashForSymbols() {
        XCTAssertEqual(SearchNormalizer.sectionKey(for: "  #tagged"), "#")
        XCTAssertEqual(SearchNormalizer.sectionKey(for: "Émile"), "E")
    }
}
