@preconcurrency import Contacts
import Foundation

protocol ContactsService: Sendable {
    func authorizationState() -> ContactAuthorizationState
    func requestAccess() async throws -> ContactAuthorizationState
    func fetchContactList() async throws -> [ContactListItem]
    func fetchContactDetail(identifier: String) async throws -> ContactDetailSnapshot
}

final class LiveContactsService: ContactsService, @unchecked Sendable {
    private let store = CNContactStore()

    func authorizationState() -> ContactAuthorizationState {
        ContactAuthorizationState(CNContactStore.authorizationStatus(for: .contacts))
    }

    func requestAccess() async throws -> ContactAuthorizationState {
        try await withCheckedThrowingContinuation { continuation in
            store.requestAccess(for: .contacts) { [self] _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: self.authorizationState())
                }
            }
        }
    }

    func fetchContactList() async throws -> [ContactListItem] {
        try await Task.detached(priority: .userInitiated) { [self] in
            let request = CNContactFetchRequest(keysToFetch: ContactKeySet.listKeys())
            request.sortOrder = .userDefault

            var items: [ContactListItem] = []
            try self.store.enumerateContacts(with: request) { contact, _ in
                items.append(ContactMapper.makeListItem(from: contact))
            }

            return items.sorted {
                $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
            }
        }.value
    }

    func fetchContactDetail(identifier: String) async throws -> ContactDetailSnapshot {
        try await Task.detached(priority: .userInitiated) { [self] in
            let contact = try self.store.unifiedContact(withIdentifier: identifier, keysToFetch: ContactKeySet.detailKeys())
            return ContactMapper.makeDetailSnapshot(from: contact)
        }.value
    }
}

private enum ContactKeySet {
    static func listKeys() -> [any CNKeyDescriptor] {
        [
            CNContactIdentifierKey as CNKeyDescriptor,
            CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
            CNContactOrganizationNameKey as CNKeyDescriptor,
            CNContactDepartmentNameKey as CNKeyDescriptor,
            CNContactJobTitleKey as CNKeyDescriptor,
            CNContactEmailAddressesKey as CNKeyDescriptor,
            CNContactPhoneNumbersKey as CNKeyDescriptor,
            CNContactThumbnailImageDataKey as CNKeyDescriptor,
            CNContactImageDataAvailableKey as CNKeyDescriptor,
            CNContactTypeKey as CNKeyDescriptor,
        ]
    }

    static func detailKeys() -> [any CNKeyDescriptor] {
        listKeys() + [
            CNContactNamePrefixKey as CNKeyDescriptor,
            CNContactGivenNameKey as CNKeyDescriptor,
            CNContactMiddleNameKey as CNKeyDescriptor,
            CNContactFamilyNameKey as CNKeyDescriptor,
            CNContactPreviousFamilyNameKey as CNKeyDescriptor,
            CNContactNameSuffixKey as CNKeyDescriptor,
            CNContactNicknameKey as CNKeyDescriptor,
            CNContactPhoneticGivenNameKey as CNKeyDescriptor,
            CNContactPhoneticMiddleNameKey as CNKeyDescriptor,
            CNContactPhoneticFamilyNameKey as CNKeyDescriptor,
            CNContactPhoneticOrganizationNameKey as CNKeyDescriptor,
            CNContactPostalAddressesKey as CNKeyDescriptor,
            CNContactUrlAddressesKey as CNKeyDescriptor,
            CNContactDatesKey as CNKeyDescriptor,
            CNContactRelationsKey as CNKeyDescriptor,
            CNContactSocialProfilesKey as CNKeyDescriptor,
            CNContactInstantMessageAddressesKey as CNKeyDescriptor,
            CNContactBirthdayKey as CNKeyDescriptor,
            CNContactNonGregorianBirthdayKey as CNKeyDescriptor,
            CNContactImageDataKey as CNKeyDescriptor,
        ]
    }
}

private enum ContactMapper {
    static func makeListItem(from contact: CNContact) -> ContactListItem {
        let displayName = displayName(for: contact)
            let normalizedPieces = [
            displayName,
            contact.organizationName,
            contact.departmentName,
            contact.jobTitle,
            contact.emailAddresses.map { $0.value as String }.joined(separator: " "),
            contact.phoneNumbers.map { $0.value.stringValue }.joined(separator: " "),
        ]
        .filter { !$0.isEmpty }
        .joined(separator: " ")

        let secondaryText = [contact.organizationName, contact.jobTitle]
            .filter { !$0.isEmpty }
            .joined(separator: " • ")
            .nilIfEmpty
            ?? contact.emailAddresses.first.map { $0.value as String }
            ?? contact.phoneNumbers.first?.value.stringValue

        return ContactListItem(
            id: contact.identifier,
            displayName: displayName,
            secondaryText: secondaryText,
            sectionKey: SearchNormalizer.sectionKey(for: displayName),
            normalizedIndex: SearchNormalizer.normalized(normalizedPieces),
            digitIndex: SearchNormalizer.digitsOnly(normalizedPieces),
            thumbnailImageData: contact.thumbnailImageData
        )
    }

    static func makeDetailSnapshot(from contact: CNContact) -> ContactDetailSnapshot {
        ContactDetailSnapshot(
            identifier: contact.identifier,
            displayName: displayName(for: contact),
            subtitle: [contact.organizationName, contact.jobTitle].filter { !$0.isEmpty }.joined(separator: " • ").nilIfEmpty,
            thumbnailImageData: contact.thumbnailImageData,
            sections: makeSections(from: contact)
        )
    }

    private static func displayName(for contact: CNContact) -> String {
        CNContactFormatter.string(from: contact, style: .fullName)?.nilIfEmpty
            ?? contact.organizationName.nilIfEmpty
            ?? "No Name"
    }

    private static func makeSections(from contact: CNContact) -> [ExportSection] {
        var sections: [ExportSection] = []

        let nameFields = [
            simpleField(section: "name", key: "prefix", title: "Prefix", value: contact.namePrefix, payload: .name(component: .prefix, value: contact.namePrefix)),
            simpleField(section: "name", key: "given", title: "First", value: contact.givenName, payload: .name(component: .given, value: contact.givenName)),
            simpleField(section: "name", key: "middle", title: "Middle", value: contact.middleName, payload: .name(component: .middle, value: contact.middleName)),
            simpleField(section: "name", key: "family", title: "Last", value: contact.familyName, payload: .name(component: .family, value: contact.familyName)),
            simpleField(section: "name", key: "suffix", title: "Suffix", value: contact.nameSuffix, payload: .name(component: .suffix, value: contact.nameSuffix)),
            simpleField(section: "name", key: "nickname", title: "Nickname", value: contact.nickname, payload: .name(component: .nickname, value: contact.nickname)),
            simpleField(section: "name", key: "previous-family", title: "Previous Last", value: contact.previousFamilyName, payload: .name(component: .previousFamily, value: contact.previousFamilyName)),
            simpleField(section: "name", key: "phonetic-given", title: "Phonetic First", value: contact.phoneticGivenName, payload: .name(component: .phoneticGiven, value: contact.phoneticGivenName)),
            simpleField(section: "name", key: "phonetic-middle", title: "Phonetic Middle", value: contact.phoneticMiddleName, payload: .name(component: .phoneticMiddle, value: contact.phoneticMiddleName)),
            simpleField(section: "name", key: "phonetic-family", title: "Phonetic Last", value: contact.phoneticFamilyName, payload: .name(component: .phoneticFamily, value: contact.phoneticFamilyName)),
            simpleField(section: "name", key: "phonetic-organization", title: "Phonetic Company", value: contact.phoneticOrganizationName, payload: .name(component: .phoneticOrganization, value: contact.phoneticOrganizationName)),
        ].compactMap { $0 }
        sections.appendIfFields(title: "Name", id: "name", fields: nameFields)

        var organizationFields = [
            simpleField(section: "organization", key: "organization", title: "Organization", value: contact.organizationName, payload: .organization(component: .organization, value: contact.organizationName)),
            simpleField(section: "organization", key: "department", title: "Department", value: contact.departmentName, payload: .organization(component: .department, value: contact.departmentName)),
            simpleField(section: "organization", key: "job-title", title: "Job Title", value: contact.jobTitle, payload: .organization(component: .jobTitle, value: contact.jobTitle)),
        ].compactMap { $0 }
        organizationFields.append(
            ExportField(
                id: "organization-contact-type",
                title: "Contact Type",
                valueSummary: contact.contactType == .organization ? "Organization" : "Person",
                payload: .contactType(contact.contactType == .organization ? .organization : .person)
            ),
        )
        sections.appendIfFields(title: "Organization", id: "organization", fields: organizationFields)

        let phoneFields = contact.phoneNumbers.enumerated().map { index, entry in
            ExportField(
                id: "phone-\(index)",
                title: localizedLabel(entry.label, fallback: "Phone"),
                valueSummary: entry.value.stringValue,
                payload: .phone(label: entry.label, value: entry.value.stringValue)
            )
        }
        sections.appendIfFields(title: "Phones", id: "phones", fields: phoneFields)

        let emailFields = contact.emailAddresses.enumerated().map { index, entry in
            ExportField(
                id: "email-\(index)",
                title: localizedLabel(entry.label, fallback: "Email"),
                valueSummary: entry.value as String,
                payload: .email(label: entry.label, value: entry.value as String)
            )
        }
        sections.appendIfFields(title: "Emails", id: "emails", fields: emailFields)

        let addressFields = contact.postalAddresses.enumerated().map { index, entry in
            let value = PostalAddressValue(
                street: entry.value.street,
                subLocality: entry.value.subLocality,
                city: entry.value.city,
                subAdministrativeArea: entry.value.subAdministrativeArea,
                state: entry.value.state,
                postalCode: entry.value.postalCode,
                country: entry.value.country,
                isoCountryCode: entry.value.isoCountryCode
            )
            return ExportField(
                id: "address-\(index)",
                title: localizedLabel(entry.label, fallback: "Address"),
                valueSummary: addressSummary(value),
                payload: .postalAddress(label: entry.label, value: value)
            )
        }
        sections.appendIfFields(title: "Addresses", id: "addresses", fields: addressFields)

        let urlFields = contact.urlAddresses.enumerated().map { index, entry in
            let value = entry.value as String
            return ExportField(
                id: "url-\(index)",
                title: localizedLabel(entry.label, fallback: "URL"),
                valueSummary: value,
                payload: .url(label: entry.label, value: value)
            )
        }
        sections.appendIfFields(title: "URLs", id: "urls", fields: urlFields)

        let dateFields = contact.dates.enumerated().map { index, entry in
            let value = entry.value as DateComponents
            return ExportField(
                id: "date-\(index)",
                title: localizedLabel(entry.label, fallback: "Date"),
                valueSummary: dateSummary(value),
                payload: .date(label: entry.label, value: value)
            )
        }
        sections.appendIfFields(title: "Dates", id: "dates", fields: dateFields)

        var personalFields: [ExportField] = []
        if let birthday = contact.birthday {
            personalFields.append(
                ExportField(
                    id: "birthday",
                    title: "Birthday",
                    valueSummary: dateSummary(birthday),
                    payload: .birthday(birthday)
                )
            )
        }
        if let nonGregorianBirthday = contact.nonGregorianBirthday {
            personalFields.append(
                ExportField(
                    id: "non-gregorian-birthday",
                    title: "Alternate Birthday",
                    valueSummary: dateSummary(nonGregorianBirthday),
                    payload: .nonGregorianBirthday(nonGregorianBirthday)
                )
            )
        }
        sections.appendIfFields(title: "Personal", id: "personal", fields: personalFields)

        let relationFields = contact.contactRelations.enumerated().map { index, entry in
            ExportField(
                id: "relation-\(index)",
                title: localizedLabel(entry.label, fallback: "Relation"),
                valueSummary: entry.value.name,
                payload: .relation(label: entry.label, name: entry.value.name)
            )
        }
        sections.appendIfFields(title: "Relations", id: "relations", fields: relationFields)

        let socialFields = contact.socialProfiles.enumerated().map { index, entry in
            let value = SocialProfileValue(
                urlString: entry.value.urlString,
                username: entry.value.username,
                userIdentifier: entry.value.userIdentifier,
                service: entry.value.service
            )
            return ExportField(
                id: "social-\(index)",
                title: localizedLabel(entry.label, fallback: value.service ?? "Social"),
                valueSummary: [value.service, value.username, value.urlString].compactMap { $0?.nilIfEmpty }.joined(separator: " • "),
                payload: .socialProfile(label: entry.label, value: value)
            )
        }
        sections.appendIfFields(title: "Social Profiles", id: "social", fields: socialFields)

        let messageFields = contact.instantMessageAddresses.enumerated().map { index, entry in
            let value = InstantMessageValue(username: entry.value.username, service: entry.value.service)
            return ExportField(
                id: "message-\(index)",
                title: localizedLabel(entry.label, fallback: value.service ?? "Message"),
                valueSummary: [value.service, value.username].compactMap { $0?.nilIfEmpty }.joined(separator: " • "),
                payload: .instantMessage(label: entry.label, value: value)
            )
        }
        sections.appendIfFields(title: "Messages", id: "messages", fields: messageFields)

        if let imageData = contact.imageData, !imageData.isEmpty {
            sections.append(
                ExportSection(
                    id: "photo",
                    title: "Photo",
                    fields: [
                        ExportField(id: "photo-image", title: "Photo", valueSummary: "Contact image", payload: .photo(imageData)),
                    ]
                )
            )
        }

        return sections
    }

    private static func simpleField(section: String, key: String, title: String, value: String, payload: ExportFieldPayload) -> ExportField? {
        guard let nonEmpty = value.nilIfEmpty else {
            return nil
        }

        return ExportField(id: "\(section)-\(key)", title: title, valueSummary: nonEmpty, payload: payload)
    }

    private static func localizedLabel(_ label: String?, fallback: String) -> String {
        guard let label, !label.isEmpty else {
            return fallback
        }

        return CNLabeledValue<NSString>.localizedString(forLabel: label)
    }

    private static func addressSummary(_ value: PostalAddressValue) -> String {
        let summary = CNPostalAddressFormatter.string(from: value.makeCNPostalAddress(), style: .mailingAddress)
        return summary.replacingOccurrences(of: "\n", with: ", ")
    }

    private static func dateSummary(_ value: DateComponents) -> String {
        let formatter = DateFormatter()
        formatter.locale = .current

        if let date = Calendar.current.date(from: value) {
            if value.year != nil {
                formatter.dateStyle = .medium
            } else {
                formatter.setLocalizedDateFormatFromTemplate("MMMMd")
            }
            return formatter.string(from: date)
        }

        var pieces: [String] = []
        if let month = value.month, month >= 1, month <= 12 {
            pieces.append(formatter.monthSymbols[month - 1])
        }
        if let day = value.day {
            pieces.append(String(day))
        }
        if let year = value.year {
            pieces.append(String(year))
        }

        return pieces.isEmpty ? "Date" : pieces.joined(separator: " ")
    }
}

private extension Array where Element == ExportSection {
    mutating func appendIfFields(title: String, id: String, fields: [ExportField]) {
        guard !fields.isEmpty else {
            return
        }

        append(ExportSection(id: id, title: title, fields: fields))
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
