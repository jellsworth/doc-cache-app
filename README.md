# DocCache

A personal app for iPhone and Android for keeping reference PDFs (product manuals, area maps, and any other category you define) on your phone, available offline, and quick to find.

> Status: pre-v1. Built primarily for the author's own use.

---

## Goals

- **Offline-first.** Every document is stored on the device. Nothing requires a network connection to open.
- **Fast find, fast display.** Get from app launch to the right page of the right PDF in a few taps.
- **Opinionated organization out of the box.** Built-in categories come with sensible metadata fields so filing is quick.
- **User-defined categories.** Add new categories beyond the built-ins.
- **Silos.** Each category is fully independent: no cross-category search, links, or references.
- **Cross-platform from day one.** One codebase for iOS and Android, with platform-native behaviour where it matters (share sheet, scanner, file protection).

## Non-goals (v1)

- GeoPDF / georeferencing / GPS location on maps
- Cross-category search or references
- Cloud sync or multi-device (but the data model stays sync-ready, see below)
- Automatic manual lookup by model number
- Annotation or editing of PDFs
- Tablet-specific layouts, desktop, web

---

## Core concepts

| Concept | Description |
|---|---|
| **Category** | A silo, e.g. *Product Manuals*, *Area Maps*, or user-defined. Has a name, an icon, and a template of metadata fields. |
| **Item** | The thing being documented, e.g. a dishwasher or a state park. Belongs to exactly one category. Holds field values, tags, notes. |
| **Document** | A single PDF attached to an item. An item can have several (e.g. trail map + regulations; manual + parts diagram). |
| **Field definition** | One metadata field in a category's template (e.g. *Brand*, *State*). Text only in v1. |

Built-in categories are **presets of the same mechanism** as user-defined categories, with no special-case code paths.

### Built-in category templates

| Category | Fields | Suggested document roles |
|---|---|---|
| Product Manuals | Brand, Model, Location (room / garage / van…), Type | Manual, Quick Start, Parts, Warranty, Receipt |
| Area Maps | State, Area Name, Type (state park, national forest, trail system…) | Map, Trail Map, Regulations, Brochure |
| *Custom (default)* | Title + Tags + Notes; user may add up to 4 text fields | Document |

Presets live in `assets/presets/categories.json` and are seeded on first launch.

---

## Tech stack

| Concern | Choice | Why |
|---|---|---|
| Framework | **Flutter** (Dart), latest stable | One UI codebase; mature plugin ecosystem for the native pieces we need. |
| Local database | **Drift** (SQLite) | Typed queries, reactive streams for the UI, explicit schema versions and migrations. SQLite is also the natural base for a later sync layer. |
| PDF view / text / thumbnails | **pdfrx** | Same PDFium engine on both platforms: continuous scroll, pinch zoom, page/zoom control, text extraction, and page rendering to images. |
| File locations | `path_provider` | App Support directory on both OSes. |
| Files import | `file_picker` | iOS Files and Android Storage Access Framework. |
| Share in | `receive_sharing_intent` | Android share intent + iOS Share Extension target (Milestone 3). |
| Scanner | VisionKit (iOS) / ML Kit Document Scanner (Android) via a plugin | Milestone 3; plugin choice confirmed then. |
| Link → PDF | Direct download for `application/pdf`; otherwise native WebView print-to-PDF via a small platform channel | Milestone 3. |
| State management | `flutter_riverpod` | Simple dependency injection + reactive state without much ceremony. |
| Share out | `share_plus` | Export the original PDF. |

Targets: iOS 15+ (pdfrx's minimum) and Android at Flutter's default minimum SDK. Phone first. App/bundle ID is currently `com.jellsworth.doccache` on both platforms (see open questions).

---

## Data model (Drift / SQLite)

Kept **sync-ready** so a sync layer (CloudKit, Firebase, a custom backend, or a CRDT-style replicator) can be added later without a breaking migration:

- Primary keys are client-generated **UUID strings**, never autoincrement integers, so two devices can create rows without collision.
- Every row has `updatedAt`; rows are **soft-deleted** with `deletedAt` so deletions can propagate.
- No uniqueness constraints beyond the primary key (same rule as CloudKit).
- Relationships are plain foreign-key columns; cascading deletes are done in the repository layer, not in SQL, so they can be mirrored as soft deletes.
- Structured values (field definitions, field values, tags) are stored as JSON text columns.

```dart
class Categories extends Table {
  TextColumn get id => text()();                       // UUID
  TextColumn get name => text().withDefault(const Constant(''))();
  TextColumn get iconName => text().withDefault(const Constant('folder'))(); // Material icon key
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isBuiltIn => boolean().withDefault(const Constant(false))();
  TextColumn get presetKey => text().nullable()();     // e.g. "manuals"; stable id for built-ins
  TextColumn get fieldDefinitions => text().map(fieldDefsConverter)
      .withDefault(const Constant('[]'))();            // List<FieldDefinition> as JSON
  TextColumn get documentRoles => text().map(stringListConverter)
      .withDefault(const Constant('[]'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  @override Set<Column> get primaryKey => {id};
}

// FieldDefinition { String key; String label; int sortOrder; }  (stored as JSON)

class Items extends Table {
  TextColumn get id => text()();
  TextColumn get categoryId => text().references(Categories, #id)();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get fieldValues => text().map(stringMapConverter)
      .withDefault(const Constant('{}'))();            // keyed by FieldDefinition.key
  TextColumn get tags => text().map(stringListConverter)
      .withDefault(const Constant('[]'))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get lastOpenedAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  @override Set<Column> get primaryKey => {id};
}

class Documents extends Table {
  TextColumn get id => text()();
  TextColumn get itemId => text().references(Items, #id)();
  TextColumn get displayName => text().withDefault(const Constant(''))();
  TextColumn get role => text().withDefault(const Constant(''))();  // e.g. "Manual", "Map"
  TextColumn get relativePath => text().withDefault(const Constant(''))(); // under library root
  IntColumn get fileSize => integer().withDefault(const Constant(0))();
  IntColumn get pageCount => integer().withDefault(const Constant(0))();
  TextColumn get sourceUrl => text().nullable()();     // set when captured from a link
  DateTimeColumn get capturedAt => dateTime()();
  IntColumn get lastPageIndex => integer().withDefault(const Constant(0))(); // viewer state
  RealColumn get lastZoomScale => real().withDefault(const Constant(0))();   // 0 = fit
  TextColumn get extractedText => text().withDefault(const Constant(''))(); // for in-category search
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  @override Set<Column> get primaryKey => {id};
}
```

Search (Milestone 2) adds an SQLite **FTS5** virtual table over item text and `extractedText`, always filtered by `categoryId`.

## File storage

PDFs are stored as plain files, **not** as blobs in the database.

```
<App Support>/
  library/
    <category-id>/
      <document-id>.pdf
      <document-id>.thumb.jpg
  doccache.sqlite
```

- One folder per category reinforces the silo and makes export/delete of a category trivial.
- `relativePath` is relative to `library/`, so the root can move (e.g. into an iOS App Group container) without rewriting rows.
- Thumbnails (first page) are generated at import.
- iOS: files use `NSFileProtectionCompleteUntilFirstUserAuthentication` so they're available offline after first unlock. Android: app-internal storage, excluded from nothing (included in Auto Backup by default; revisit with the backup question below).

---

## Adding a PDF

The app is **PDF first**: you hand it a document, and it asks for as little as possible.

1. **Get the PDF**: choose a file, or paste a link that points straight at a PDF.
2. **Read it** (`PdfReader`): embedded properties (title, author, ...) plus the text and text size of the first 6 pages.
3. **Infer** (`MetadataInferrer`): category, title, the category's fields and the document type.
4. **Review**: everything found is already filled in and marked "Filled in from the PDF". The user corrects it, adds what's missing (a manual can't know the dishwasher is in the kitchen), and saves.

Inference is a set of rules that run **on the device**; no document content is sent anywhere. The rules are word lists (`inference_vocabulary.dart`), patterns such as "Model No. X", and how prominent text is on the cover. They are chosen by field key, not by category. When the evidence is thin the field is left blank rather than guessed. Adding a brand or product type is a one-line change to the word list.

Known limits: scans have no text to read (OCR would fix this), so only the file name is used; brands must be in the word list; and a manual that names another maker's part, such as a Honda engine, can suggest the wrong brand.

## Ingestion paths

In priority order. **Files** and **direct PDF links** are done; the rest are planned:

1. **Share in**: iOS Share Extension and Android `ACTION_SEND` intent, from browsers, mail, file managers. Accepts PDFs and URLs.
2. **Files importer**: system file picker filtered to PDFs.
3. **Document scanner**: VisionKit on iOS, ML Kit Document Scanner on Android, producing a PDF.
4. **Link → PDF**
   - If the URL responds with `application/pdf`, download it directly.
   - Otherwise load it in an off-screen native WebView and print to PDF (`WKWebView.createPDF` on iOS, `WebView.createPrintDocumentAdapter` on Android).
   - Store `sourceUrl` and `capturedAt`; offer **Re-fetch** on the document.
   - Known limitations: login-walled pages, cookie banners, lazy-loaded images.

After ingestion, every path goes through the same read, infer and review steps above. To add a PDF to an existing item, use **Add PDF** on that item's screen.

---

## Finding things (within a category)

- **Pinned** and **Recent** sections at the top of each category.
- **Browse by facet**: group/filter by any of the category's fields (e.g. Manuals by Location; Maps by State).
- **Search**: title, field values, tags, notes, and extracted PDF text, **scoped to the current category only**.

## Viewer

- pdfrx `PdfViewer`, continuous scroll, pinch zoom.
- Restores last page and zoom per document (important for maps).
- Item screen lists its documents with thumbnails and roles.
- Share/export the original PDF.

---

## UI structure

```
Home (category list)
 └─ Category
     ├─ Pinned / Recent
     ├─ Browse by <field>
     ├─ Search (scoped)
     └─ Item
         ├─ Fields, tags, notes
         └─ Documents → Viewer
Settings
 └─ Manage categories (add, edit fields, reorder, delete)
```

Material 3 on both platforms, adaptive where Flutter provides it (e.g. back gestures, dialogs).

## Project layout

```
lib/
  main.dart              // entry point, ProviderScope
  app/                   // App widget, routing, theme
  data/
    db/                  // Drift database, tables, converters
    models/              // FieldDefinition and other value types
    repositories/        // Category / Item / Document repositories
    seed/                // Built-in preset seeding
  storage/               // FileStore, ThumbnailService, TextExtractor
  ingestion/             // File picker, link download, PDF reading, metadata inference
  features/
    categories/
    import/              // Add PDF: source, link dialog, review screen
    items/
    search/
    viewer/
    settings/
assets/
  presets/categories.json
ios/                     // Runner (+ ShareExtension target in M3)
android/
test/
```

On iOS, the app and share extension will share the database and library via an **App Group** container (Milestone 3).

---

## Getting started

Prerequisites: Flutter stable, Xcode (for iOS, macOS only), Android Studio or the Android SDK.

```bash
flutter pub get
flutter run        # pick a simulator/emulator/device
flutter test
flutter analyze
```

Drift generates `lib/data/db/database.g.dart` from the table definitions. The generated file is committed, so the app builds straight after cloning. After changing anything in `lib/data/db/`, regenerate it:

```bash
dart run build_runner build --delete-conflicting-outputs
```

Note: Flutter 3.50 moved Material widgets into the `material_ui` package, so app code imports `package:material_ui/material_ui.dart` rather than `package:flutter/material.dart`.

---

## Milestones

The order changed on 2026-12-29: PDF-first import came forward, ahead of Find.

- **PDF-first import** (done): file or link, read the PDF, infer metadata, review.

1. **Skeleton** (done): models, seeded built-in categories, category → item → document navigation, Files import, viewer.
2. **Find**: pinned/recent, browse by field, scoped search with text extraction, thumbnails, remembered viewer state.
3. **Capture**: share-in (iOS extension + Android intent), document scanner, web page → PDF, re-fetch.
4. **Custom categories**: create/edit/reorder/delete categories and their fields.
5. **Polish**: empty states, bulk import, export a category as a zip.

## Open questions

- Bundle / application ID (proposed: `com.<yourname>.doccache` on both platforms)
- Should an item ever move between categories? (Silo rule suggests: allowed as an explicit move, never shared.)
- Field types beyond text (date for warranty expiry?): deferred past v1
- Backup story before sync exists: expose the library in the Files app / Android file manager, or export-only?
- iOS builds: local Mac + Xcode, or a cloud CI (e.g. Codemagic)?
