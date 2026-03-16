import AppKit
import Observation
import SwiftUI

struct ContentView: View {
    @Bindable var model: ContactBrowserModel

    var body: some View {
        NavigationSplitView {
            SidebarView(model: model)
        } detail: {
            DetailContainerView(model: model)
        }
        .navigationSplitViewStyle(.balanced)
        .fileExporter(
            isPresented: $model.isExportPresented,
            document: model.exportDocument,
            contentType: .vCard,
            defaultFilename: model.exportFileName
        ) { result in
            model.handleExportCompletion(result)
        }
        .alert(item: $model.alertMessage) { message in
            Alert(title: Text(message.title), message: Text(message.message))
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    Task {
                        await model.reloadContacts()
                    }
                } label: {
                    Label("Reload", systemImage: "arrow.clockwise")
                }
                .disabled(!model.authorizationState.canReadContacts || model.isLoadingContacts)

                if model.selectedContact != nil {
                    Button("Select All") {
                        model.selectAllFields()
                    }

                    Button("Clear All") {
                        model.clearAllFields()
                    }

                    Button {
                        model.prepareExport()
                    } label: {
                        Label("Export vCard", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.canExport)
                }
            }
        }
    }
}

private struct SidebarView: View {
    @Bindable var model: ContactBrowserModel

    var body: some View {
        Group {
            if model.authorizationState.canReadContacts {
                List(selection: selectionBinding) {
                    if model.isLoadingContacts && model.contacts.isEmpty {
                        ProgressView("Loading Contacts…")
                    } else {
                        ForEach(model.contactSections) { section in
                            Section(section.title) {
                                ForEach(section.items) { item in
                                    ContactRow(item: item)
                                        .tag(item.id)
                                }
                            }
                        }
                    }
                }
                .overlay {
                    if model.filteredContacts.isEmpty && !model.isLoadingContacts {
                        ContentUnavailableView.search(text: model.searchText)
                    }
                }
            } else {
                AuthorizationStateView(model: model)
            }
        }
        .navigationTitle("Contacts")
        .searchable(text: $model.searchText, prompt: "Search Contacts")
    }

    private var selectionBinding: Binding<String?> {
        Binding(
            get: { model.selectedContactID },
            set: { newValue in
                Task {
                    await model.selectContact(newValue)
                }
            }
        )
    }
}

private struct DetailContainerView: View {
    @Bindable var model: ContactBrowserModel

    var body: some View {
        if !model.authorizationState.canReadContacts {
            AuthorizationStateView(model: model)
        } else if model.isLoadingDetail {
            VStack {
                ProgressView("Loading Contact…")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let contact = model.selectedContact {
            ContactDetailView(model: model, contact: contact)
        } else {
            ContentUnavailableView(
                "Select a Contact",
                systemImage: "person.crop.square",
                description: Text("Choose a contact from the sidebar to review its exportable fields.")
            )
        }
    }
}

private struct ContactDetailView: View {
    @Bindable var model: ContactBrowserModel
    let contact: ContactDetailSnapshot

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                HStack(spacing: 12) {
                    Label("\(model.selectedCount) fields selected", systemImage: "checkmark.circle")
                        .font(.headline)
                    Spacer()
                    Button("Select All") {
                        model.selectAllFields()
                    }
                    Button("Clear All") {
                        model.clearAllFields()
                    }
                    Button {
                        model.prepareExport()
                    } label: {
                        Label("Export vCard", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.canExport)
                }

                ForEach(contact.sections) { section in
                    SectionCard(
                        section: section,
                        selectedCount: model.selectedCount(in: section),
                        isFullySelected: model.isSectionFullySelected(section)
                    ) { isSelected in
                        model.setSelection(for: section, isSelected: isSelected)
                    } rowContent: { field in
                        Toggle(
                            isOn: Binding(
                                get: { model.isFieldSelected(field.id) },
                                set: { isSelected in
                                    model.toggleSelection(for: field.id, isSelected: isSelected)
                                }
                            )
                        ) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(field.title)
                                    .font(.headline)
                                Text(field.valueSummary)
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                            }
                            .padding(.vertical, 2)
                        }
                        .toggleStyle(.checkbox)
                    }
                }
            }
            .padding(24)
        }
        .navigationTitle(contact.displayName)
    }

    private var header: some View {
        HStack(spacing: 16) {
            ContactAvatar(data: contact.thumbnailImageData, displayName: contact.displayName)
                .frame(width: 72, height: 72)

            VStack(alignment: .leading, spacing: 4) {
                Text(contact.displayName)
                    .font(.largeTitle)
                    .fontWeight(.semibold)

                if let subtitle = contact.subtitle {
                    Text(subtitle)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()
        }
    }
}

private struct SectionCard<RowContent: View>: View {
    let section: ExportSection
    let selectedCount: Int
    let isFullySelected: Bool
    let onSetSectionSelection: (Bool) -> Void
    @ViewBuilder let rowContent: (ExportField) -> RowContent

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(section.title)
                            .font(.title3)
                            .fontWeight(.semibold)
                        Text("\(selectedCount) of \(section.fields.count) selected")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button(isFullySelected ? "Clear Section" : "Select Section") {
                        onSetSectionSelection(!isFullySelected)
                    }
                }

                Divider()

                ForEach(section.fields) { field in
                    rowContent(field)
                    if field.id != section.fields.last?.id {
                        Divider()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct ContactRow: View {
    let item: ContactListItem

    var body: some View {
        HStack(spacing: 12) {
            ContactAvatar(data: item.thumbnailImageData, displayName: item.displayName)
                .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName)
                    .lineLimit(1)
                if let secondaryText = item.secondaryText {
                    Text(secondaryText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

private struct ContactAvatar: View {
    let data: Data?
    let displayName: String

    var body: some View {
        if let data, let image = NSImage(data: data) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.quaternary)
                .overlay {
                    Text(initials(for: displayName))
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
        }
    }

    private func initials(for name: String) -> String {
        let pieces = name.split(whereSeparator: \.isWhitespace)
        let letters = pieces.prefix(2).compactMap { $0.first }.map(String.init)
        return letters.isEmpty ? "?" : letters.joined()
    }
}

private struct AuthorizationStateView: View {
    @Bindable var model: ContactBrowserModel

    var body: some View {
        Group {
            switch model.authorizationState {
            case .notDetermined:
                ContentUnavailableView {
                    Label("Allow Contacts Access", systemImage: "person.crop.circle.badge.questionmark")
                } description: {
                    Text("Contact Share reads your existing Apple Contacts so you can export a vCard with only the fields you choose.")
                } actions: {
                    Button {
                        Task {
                            await model.requestContactsAccess()
                        }
                    } label: {
                        if model.isRequestingAccess {
                            ProgressView()
                        } else {
                            Text("Continue")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            case .denied, .restricted:
                ContentUnavailableView {
                    Label("Contacts Access Is Off", systemImage: "lock.circle")
                } description: {
                    Text("Enable Contacts access in System Settings to browse your contacts and export filtered vCards.")
                } actions: {
                    Button("Open System Settings") {
                        model.openContactsPrivacySettings()
                    }
                    .buttonStyle(.borderedProminent)
                }
            case .limited:
                ContentUnavailableView {
                    Label("Limited Contacts Access", systemImage: "person.2.crop.square.stack")
                } description: {
                    Text("Only the contacts you previously shared with this app are visible. You can still browse them and export filtered vCards.")
                } actions: {
                    Button("Reload Visible Contacts") {
                        Task {
                            await model.reloadContacts(preserveSelection: false)
                        }
                    }
                }
            case .authorized:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
