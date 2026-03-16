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

        for field in snapshot.sections.flatMap(\.fields) where selectedFieldIDs.contains(field.id) {
            apply(field.payload, to: contact)
        }

        let data = try CNContactVCardSerialization.data(with: [contact])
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
