import AppKit
import Contacts
import SwiftUI
import UniformTypeIdentifiers

struct VCardDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.vCard]

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

enum VCardExporter {
    static func makeDocument(from snapshot: ContactDetailSnapshot, selectedFieldIDs: Set<String>) throws -> VCardDocument {
        let contact = CNMutableContact()
        var photoData: Data?

        for field in snapshot.sections.flatMap(\.fields) where selectedFieldIDs.contains(field.id) {
            if case let .photo(data) = field.payload {
                photoData = data
            }
            apply(field.payload, to: contact)
        }

        var data = try CNContactVCardSerialization.data(with: [contact])
        if let photoData {
            data = try VCardPhotoEmbedder.embedPhoto(photoData, into: data)
        }
        return VCardDocument(data: data)
    }

    private static func apply(_ payload: ExportFieldPayload, to contact: CNMutableContact) {
        switch payload {
        case let .name(component, value):
            switch component {
            case .prefix:
                contact.namePrefix = value
            case .given:
                contact.givenName = value
            case .middle:
                contact.middleName = value
            case .family:
                contact.familyName = value
            case .suffix:
                contact.nameSuffix = value
            case .nickname:
                contact.nickname = value
            case .previousFamily:
                contact.previousFamilyName = value
            case .phoneticGiven:
                contact.phoneticGivenName = value
            case .phoneticMiddle:
                contact.phoneticMiddleName = value
            case .phoneticFamily:
                contact.phoneticFamilyName = value
            case .phoneticOrganization:
                contact.phoneticOrganizationName = value
            }
        case let .organization(component, value):
            switch component {
            case .organization:
                contact.organizationName = value
            case .department:
                contact.departmentName = value
            case .jobTitle:
                contact.jobTitle = value
            }
        case let .contactType(type):
            contact.contactType = type == .organization ? .organization : .person
        case let .phone(label, value):
            let phoneNumber = CNLabeledValue(label: label, value: CNPhoneNumber(stringValue: value))
            contact.phoneNumbers.append(phoneNumber)
        case let .email(label, value):
            let email = CNLabeledValue(label: label, value: value as NSString)
            contact.emailAddresses.append(email)
        case let .postalAddress(label, value):
            let address = CNLabeledValue(label: label, value: value.makeCNPostalAddress())
            contact.postalAddresses.append(address)
        case let .url(label, value):
            let url = CNLabeledValue(label: label, value: value as NSString)
            contact.urlAddresses.append(url)
        case let .date(label, value):
            let date = CNLabeledValue(label: label, value: value as NSDateComponents)
            contact.dates.append(date)
        case let .relation(label, name):
            let relation = CNLabeledValue(label: label, value: CNContactRelation(name: name))
            contact.contactRelations.append(relation)
        case let .socialProfile(label, value):
            let profile = CNLabeledValue(label: label, value: value.makeCNSocialProfile())
            contact.socialProfiles.append(profile)
        case let .instantMessage(label, value):
            let address = CNLabeledValue(label: label, value: value.makeCNInstantMessageAddress())
            contact.instantMessageAddresses.append(address)
        case let .birthday(value):
            contact.birthday = value
        case let .nonGregorianBirthday(value):
            contact.nonGregorianBirthday = value
        case let .photo(data):
            contact.imageData = data
        }
    }
}

private enum VCardPhotoEmbedder {
    static func embedPhoto(_ originalImageData: Data, into vCardData: Data) throws -> Data {
        guard
            let vCard = String(data: vCardData, encoding: .utf8),
            let image = NSImage(data: originalImageData),
            let jpegData = jpegData(for: image)
        else {
            return vCardData
        }

        let photoLine = foldedPhotoLine(for: jpegData)
        let newline = vCard.contains("\r\n") ? "\r\n" : "\n"
        let endMarker = "\(newline)END:VCARD"

        guard let range = vCard.range(of: endMarker) else {
            return vCardData
        }

        let updated = vCard.replacingCharacters(in: range, with: "\(newline)\(photoLine)\(endMarker)")
        return Data(updated.utf8)
    }

    private static func jpegData(for image: NSImage) -> Data? {
        guard
            let tiffData = image.tiffRepresentation,
            let bitmap = NSBitmapImageRep(data: tiffData)
        else {
            return nil
        }

        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.9])
    }

    private static func foldedPhotoLine(for imageData: Data) -> String {
        let base64 = imageData.base64EncodedString()
        let prefix = "PHOTO;ENCODING=b;TYPE=JPEG:"
        let firstLineCapacity = max(1, 75 - prefix.count)
        let continuationCapacity = 74

        var lines: [String] = []
        var index = base64.startIndex
        var isFirstLine = true

        while index < base64.endIndex {
            let length = isFirstLine ? firstLineCapacity : continuationCapacity
            let endIndex = base64.index(index, offsetBy: length, limitedBy: base64.endIndex) ?? base64.endIndex
            let chunk = String(base64[index..<endIndex])
            lines.append(isFirstLine ? prefix + chunk : " " + chunk)
            index = endIndex
            isFirstLine = false
        }

        return lines.joined(separator: "\r\n")
    }
}
