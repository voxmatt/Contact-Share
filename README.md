# Contact Share

Native macOS Tahoe 26 app for exporting a single Apple Contact as a filtered `.vcf`.

## Run locally

### Xcode

1. Open [ContactShare.xcodeproj](/Users/mtm/Projects/Contact%20Share/ContactShare.xcodeproj) in Xcode 26.3 or newer.
2. Select the `ContactShare` scheme.
3. Run on `My Mac`.
4. On first launch, allow Contacts access when macOS prompts.

Xcode is already configured to use local signing and to request:
- Contacts access
- user-selected file write access for export

### Terminal

Run:

```bash
./scripts/run-local.sh
```

That builds the app and opens the generated `.app`.

### Photo export smoke test

Run:

```bash
./scripts/smoke-photo-vcard.sh
```

That writes a sample vCard to `tmp/smoke-photo.vcf` using the same export code as the app and prints the first part of the file so you can confirm a `PHOTO;ENCODING=b;TYPE=JPEG:` line is present.

## Manual test flow

1. Launch the app.
2. Grant Contacts access.
3. Search or browse the sidebar.
4. Select a contact.
5. Uncheck one or more fields.
6. Click `Export vCard`.
7. Pick a save location in the standard macOS save dialog.
8. Open the exported `.vcf` in Contacts and confirm omitted fields are absent.

## Current limitations

- Contact notes are not included yet.
- Limited-contacts mode is handled, but the in-app access-expansion picker is not wired yet.
- App icon is still a placeholder.
