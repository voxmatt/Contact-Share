import Contacts
import Foundation
import Observation
import AppKit
import os

@MainActor
@Observable
final class ContactBrowserModel {
    var authorizationState: ContactAuthorizationState
    var searchText = ""
    var contacts: [ContactListItem] = []
    var selectedContactID: String?
    var selectedContact: ContactDetailSnapshot?
    var selectedFieldIDs: Set<String> = []
    var isLoadingContacts = false
    var isLoadingDetail = false
    var isRequestingAccess = false
    var exportDocument = VCardDocument()
    var exportFileName = "Contact"
    var isExportPresented = false
    var alertMessage: AlertMessage?

    private let contactsService: ContactsService
    private let logger = Logger(subsystem: "com.example.ContactShare", category: "ContactBrowser")
    private var hasStarted = false
    private var storeChangeTask: Task<Void, Never>?

    init(contactsService: ContactsService = LiveContactsService()) {
        self.contactsService = contactsService
        authorizationState = contactsService.authorizationState()
    }

    func start() async {
        guard !hasStarted else {
            return
        }

        hasStarted = true
        observeStoreChanges()
        refreshAuthorization()

        if authorizationState.canReadContacts {
            await reloadContacts(preserveSelection: false)
        }
    }

    func requestContactsAccess() async {
        guard !isRequestingAccess else {
            return
        }

        isRequestingAccess = true
        defer { isRequestingAccess = false }

        do {
            authorizationState = try await contactsService.requestAccess()
            logger.info("Contacts access status updated: \(String(describing: self.authorizationState))")
            if authorizationState.canReadContacts {
                await reloadContacts(preserveSelection: false)
            }
        } catch {
            logger.error("Contacts access request failed: \(error.localizedDescription)")
            alertMessage = AlertMessage(title: "Couldn’t Request Access", message: error.localizedDescription)
        }
    }

    func refreshAuthorization() {
        authorizationState = contactsService.authorizationState()
    }

    func reloadContacts(preserveSelection: Bool = true) async {
        guard authorizationState.canReadContacts else {
            contacts = []
            selectedContactID = nil
            selectedContact = nil
            selectedFieldIDs = []
            return
        }

        isLoadingContacts = true
        defer { isLoadingContacts = false }

        do {
            let fetchedContacts = try await contactsService.fetchContactList()
            contacts = fetchedContacts
            logger.info("Loaded \(fetchedContacts.count, privacy: .public) contacts")

            let previousSelection = preserveSelection ? selectedContactID : nil
            if let previousSelection, contacts.contains(where: { $0.id == previousSelection }) {
                await selectContact(previousSelection)
            } else if preserveSelection, let selectedContactID, !contacts.contains(where: { $0.id == selectedContactID }) {
                self.selectedContactID = nil
                selectedContact = nil
                selectedFieldIDs = []
            }
        } catch {
            logger.error("Loading contacts failed: \(error.localizedDescription)")
            alertMessage = AlertMessage(title: "Couldn’t Load Contacts", message: error.localizedDescription)
        }
    }

    func selectContact(_ identifier: String?) async {
        selectedContactID = identifier
        selectedContact = nil
        selectedFieldIDs = []

        guard let identifier else {
            return
        }

        isLoadingDetail = true
        defer { isLoadingDetail = false }

        do {
            let detail = try await contactsService.fetchContactDetail(identifier: identifier)
            guard selectedContactID == identifier else {
                return
            }

            selectedContact = detail
            selectedFieldIDs = Set(detail.allFieldIDs)
            logger.info("Loaded contact detail for \(identifier, privacy: .public)")
        } catch {
            logger.error("Loading contact detail failed: \(error.localizedDescription)")
            alertMessage = AlertMessage(title: "Couldn’t Load Contact", message: error.localizedDescription)
        }
    }

    func toggleSelection(for fieldID: String, isSelected: Bool) {
        if isSelected {
            selectedFieldIDs.insert(fieldID)
        } else {
            selectedFieldIDs.remove(fieldID)
        }
    }

    func setSelection(for section: ExportSection, isSelected: Bool) {
        if isSelected {
            selectedFieldIDs.formUnion(section.fields.map(\.id))
        } else {
            selectedFieldIDs.subtract(section.fields.map(\.id))
        }
    }

    func selectAllFields() {
        guard let selectedContact else {
            return
        }

        selectedFieldIDs = Set(selectedContact.allFieldIDs)
    }

    func clearAllFields() {
        selectedFieldIDs.removeAll()
    }

    func prepareExport() {
        guard let selectedContact, !selectedFieldIDs.isEmpty else {
            return
        }

        do {
            exportDocument = try VCardExporter.makeDocument(from: selectedContact, selectedFieldIDs: selectedFieldIDs)
            exportFileName = selectedContact.defaultFileName
            isExportPresented = true
        } catch {
            logger.error("Export preparation failed: \(error.localizedDescription)")
            alertMessage = AlertMessage(title: "Couldn’t Build vCard", message: error.localizedDescription)
        }
    }

    func handleExportCompletion(_ result: Result<URL, Error>) {
        switch result {
        case .success:
            logger.info("vCard export completed")
        case let .failure(error as NSError):
            if error.domain == NSCocoaErrorDomain, error.code == NSUserCancelledError {
                return
            }

            logger.error("vCard export failed: \(error.localizedDescription)")
            alertMessage = AlertMessage(title: "Export Failed", message: error.localizedDescription)
        }
    }

    func openContactsPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Contacts") else {
            return
        }

        NSWorkspace.shared.open(url)
    }

    var filteredContacts: [ContactListItem] {
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return contacts
        }

        return contacts.filter { $0.matches(query: searchText) }
    }

    var contactSections: [ContactListSection] {
        let filtered = filteredContacts
        guard searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return [ContactListSection(id: "results", title: "Results", items: filtered)]
        }

        let grouped = Dictionary(grouping: filtered, by: \.sectionKey)
        return grouped.keys.sorted().map { key in
            let items = grouped[key, default: []].sorted {
                $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
            }
            return ContactListSection(id: key, title: key, items: items)
        }
    }

    var selectedCount: Int {
        selectedFieldIDs.count
    }

    var canExport: Bool {
        selectedContact != nil && !selectedFieldIDs.isEmpty
    }

    func isFieldSelected(_ fieldID: String) -> Bool {
        selectedFieldIDs.contains(fieldID)
    }

    func isSectionFullySelected(_ section: ExportSection) -> Bool {
        section.fields.allSatisfy { selectedFieldIDs.contains($0.id) }
    }

    func selectedCount(in section: ExportSection) -> Int {
        section.fields.count { selectedFieldIDs.contains($0.id) }
    }

    private func observeStoreChanges() {
        guard storeChangeTask == nil else {
            return
        }

        storeChangeTask = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .CNContactStoreDidChange) {
                guard let self, !Task.isCancelled else {
                    return
                }

                logger.info("Contacts database changed; refreshing")
                refreshAuthorization()
                if authorizationState.canReadContacts {
                    await reloadContacts()
                }
            }
        }
    }
}
