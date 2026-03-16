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

    func testVCardExporterEmbedsPhotoWhenSelected() throws {
        let snapshot = ContactDetailSnapshot(
            identifier: "1",
            displayName: "Ada Lovelace",
            subtitle: nil,
            thumbnailImageData: nil,
            sections: [
                ExportSection(
                    id: "name",
                    title: "Name",
                    fields: [
                        ExportField(
                            id: "name-given",
                            title: "First",
                            valueSummary: "Ada",
                            payload: .name(component: .given, value: "Ada")
                        ),
                        ExportField(
                            id: "name-family",
                            title: "Last",
                            valueSummary: "Lovelace",
                            payload: .name(component: .family, value: "Lovelace")
                        ),
                    ]
                ),
                ExportSection(
                    id: "photo",
                    title: "Photo",
                    fields: [
                        ExportField(
                            id: "photo-image",
                            title: "Photo",
                            valueSummary: "Contact image",
                            payload: .photo(Self.makeTestImageData())
                        ),
                    ]
                ),
            ]
        )

        let document = try VCardExporter.makeDocument(
            from: snapshot,
            selectedFieldIDs: ["name-given", "name-family", "photo-image"]
        )
        let vCard = try XCTUnwrap(String(data: document.data, encoding: .utf8))

        XCTAssertTrue(vCard.contains("FN:Ada Lovelace"))
        XCTAssertTrue(vCard.contains("PHOTO;ENCODING=b;TYPE=JPEG:"))
    }

    private static func makeTestImageData() -> Data {
        let image = NSImage(size: NSSize(width: 8, height: 8), flipped: false) { rect in
            NSColor.systemRed.setFill()
            rect.fill()
            return true
        }

        return image.tiffRepresentation!
    }
}
