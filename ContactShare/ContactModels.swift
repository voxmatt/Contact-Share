import Contacts
import Foundation

enum ContactAuthorizationState: Equatable {
    case notDetermined
    case restricted
    case denied
    case limited
    case authorized

    init(_ status: CNAuthorizationStatus) {
        switch status {
        case .notDetermined:
            self = .notDetermined
        case .restricted:
            self = .restricted
        case .denied:
            self = .denied
        case .authorized:
            self = .authorized
        case .limited:
            self = .limited
        @unknown default:
            self = .denied
        }
    }

    var canReadContacts: Bool {
        self == .authorized || self == .limited
    }
}

struct ContactListItem: Identifiable, Hashable {
    let id: String
    let displayName: String
    let secondaryText: String?
    let sectionKey: String
    let normalizedIndex: String
    let digitIndex: String
    let thumbnailImageData: Data?

    func matches(query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return true
        }

        let normalizedQuery = SearchNormalizer.normalized(trimmed)
        let digitQuery = SearchNormalizer.digitsOnly(trimmed)

        if !digitQuery.isEmpty, digitIndex.contains(digitQuery) {
            return true
        }

        return normalizedIndex.contains(normalizedQuery)
    }
}

struct ContactListSection: Identifiable, Hashable {
    let id: String
    let title: String
    let items: [ContactListItem]
}

struct ContactDetailSnapshot: Equatable {
    let identifier: String
    let displayName: String
    let subtitle: String?
    let thumbnailImageData: Data?
    let sections: [ExportSection]

    var defaultFileName: String {
        FileNameSanitizer.sanitize(displayName)
    }

    var allFieldIDs: [String] {
        sections.flatMap(\.fields).map(\.id)
    }
}

struct ExportSection: Identifiable, Equatable {
    let id: String
    let title: String
    let fields: [ExportField]
}

struct ExportField: Identifiable, Hashable {
    let id: String
    let title: String
    let valueSummary: String
    let payload: ExportFieldPayload
}

enum NameComponent: String, Hashable {
    case prefix
    case given
    case middle
    case family
    case suffix
    case nickname
    case previousFamily
    case phoneticGiven
    case phoneticMiddle
    case phoneticFamily
    case phoneticOrganization
}

enum OrganizationComponent: String, Hashable {
    case organization
    case department
    case jobTitle
}

enum ContactTypeValue: String, Hashable {
    case person
    case organization
}

struct PostalAddressValue: Hashable {
    let street: String
    let subLocality: String
    let city: String
    let subAdministrativeArea: String
    let state: String
    let postalCode: String
    let country: String
    let isoCountryCode: String

    func makeCNPostalAddress() -> CNPostalAddress {
        let postalAddress = CNMutablePostalAddress()
        postalAddress.street = street
        postalAddress.subLocality = subLocality
        postalAddress.city = city
        postalAddress.subAdministrativeArea = subAdministrativeArea
        postalAddress.state = state
        postalAddress.postalCode = postalCode
        postalAddress.country = country
        postalAddress.isoCountryCode = isoCountryCode
        return postalAddress.copy() as! CNPostalAddress
    }
}

struct SocialProfileValue: Hashable {
    let urlString: String?
    let username: String?
    let userIdentifier: String?
    let service: String?

    func makeCNSocialProfile() -> CNSocialProfile {
        CNSocialProfile(urlString: urlString, username: username, userIdentifier: userIdentifier, service: service)
    }
}

struct InstantMessageValue: Hashable {
    let username: String
    let service: String?

    func makeCNInstantMessageAddress() -> CNInstantMessageAddress {
        CNInstantMessageAddress(username: username, service: service ?? "")
    }
}

enum ExportFieldPayload: Hashable {
    case name(component: NameComponent, value: String)
    case organization(component: OrganizationComponent, value: String)
    case contactType(ContactTypeValue)
    case phone(label: String?, value: String)
    case email(label: String?, value: String)
    case postalAddress(label: String?, value: PostalAddressValue)
    case url(label: String?, value: String)
    case date(label: String?, value: DateComponents)
    case relation(label: String?, name: String)
    case socialProfile(label: String?, value: SocialProfileValue)
    case instantMessage(label: String?, value: InstantMessageValue)
    case birthday(DateComponents)
    case nonGregorianBirthday(DateComponents)
    case photo(Data)
}

struct AlertMessage: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let message: String
}

enum SearchNormalizer {
    static func normalized(_ string: String) -> String {
        string
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
    }

    static func digitsOnly(_ string: String) -> String {
        String(string.unicodeScalars.filter(CharacterSet.decimalDigits.contains))
    }

    static func sectionKey(for displayName: String) -> String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: .current).first else {
            return "#"
        }

        let key = String(first).uppercased(with: .current)
        if key.rangeOfCharacter(from: .letters) != nil || key.rangeOfCharacter(from: .decimalDigits) != nil {
            return key
        }

        return "#"
    }
}

enum FileNameSanitizer {
    private static let invalidScalars = CharacterSet(charactersIn: "/:\\?%*|\"<>")

    static func sanitize(_ baseName: String) -> String {
        let trimmed = baseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = trimmed.isEmpty ? "Contact" : trimmed
        let filtered = String(fallback.unicodeScalars.map { invalidScalars.contains($0) ? "-" : Character($0) })
        let compact = filtered.replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
        return compact.isEmpty ? "Contact" : compact
    }
}
