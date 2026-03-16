import AppKit
import Foundation

@main
struct SmokePhotoVCardMain {
    static func main() throws {
        let outputPath = CommandLine.arguments.dropFirst().first
            ?? FileManager.default.currentDirectoryPath + "/tmp/smoke-photo.vcf"
        let outputURL = URL(fileURLWithPath: outputPath)

        try FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let snapshot = ContactDetailSnapshot(
            identifier: "smoke-photo",
            displayName: "Ada Lovelace",
            subtitle: "Analytical Engine",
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
                    id: "emails",
                    title: "Emails",
                    fields: [
                        ExportField(
                            id: "email-main",
                            title: "Email",
                            valueSummary: "ada@example.com",
                            payload: .email(label: nil, value: "ada@example.com")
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
                            payload: .photo(makeTestImageData())
                        ),
                    ]
                ),
            ]
        )

        let document = try VCardExporter.makeDocument(
            from: snapshot,
            selectedFieldIDs: Set(snapshot.allFieldIDs)
        )

        try document.data.write(to: outputURL, options: .atomic)

        let vCard = String(decoding: document.data, as: UTF8.self)
        let hasPhoto = vCard.contains("PHOTO;ENCODING=b;TYPE=JPEG:")
        print("Wrote \(outputURL.path)")
        print("Contains PHOTO: \(hasPhoto ? "yes" : "no")")
    }

    private static func makeTestImageData() -> Data {
        let image = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
            NSColor.systemOrange.setFill()
            rect.fill()

            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center

            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 24, weight: .bold),
                .foregroundColor: NSColor.white,
                .paragraphStyle: paragraph,
            ]

            let text = NSString(string: "A")
            text.draw(
                in: NSRect(x: 0, y: 14, width: rect.width, height: 32),
                withAttributes: attributes
            )
            return true
        }

        return image.tiffRepresentation ?? Data()
    }
}
