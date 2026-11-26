# Doc Vault — High-Performance Multi-Format Flutter Document Viewer

A production-structured Flutter application built with **Feature-First Clean Architecture** and **Riverpod**, designed to open and view documents across PDF, Word, Excel/CSV, PowerPoint, Images, and Plain Text with smooth 60/120fps performance.

## Supported Formats

| Type | Extensions | Rendering Strategy |
| :--- | :--- | :--- |
| **PDF** | `.pdf` | Native PDFium tile rendering via `pdfrx` with zoom, page jump, and text search |
| **Word** | `.docx`, `.doc` | Native Flutter widget rendering for `.docx` via `docx_file_viewer` (continuous/paged, search, dark mode); native OS QuickLook/Intent fallback via `open_filex` for legacy `.doc` |
| **Excel & Data** | `.xlsx`, `.xls`, `.csv` | `Isolate.run` background parsing via `table_parser` + virtualized 2D table with sheet tabs & search for `.xlsx`/`.csv`; native OS fallback for legacy `.xls` |
| **PowerPoint** | `.pptx`, `.ppt` | Pure-Dart `Isolate.run` OOXML parser (`archive` + `xml`) extracting slides, bullets, speaker notes, and embedded media for `.pptx`; native OS fallback for legacy `.ppt` |
| **Images** | `.jpg`, `.jpeg`, `.png` | Hardware-accelerated `InteractiveViewer` with double-tap zoom, rotation, and memory-capped decoding |
| **Plain Text** | `.txt` | Virtualized line-by-line `ListView.builder` with `Isolate.run` indexing for large logs, line numbers, monospace toggle, and search |

## Architecture

```
lib/
├── main.dart
├── app.dart
├── core/
│   ├── constants/supported_formats.dart
│   ├── errors/document_failure.dart
│   ├── theme/app_theme.dart
│   └── utils/
│       ├── file_size_formatter.dart
│       └── isolate_runner.dart
└── features/
    ├── home/
    │   ├── data/recent_files_repository.dart
    │   ├── domain/document_item.dart
    │   └── presentation/
    │       ├── providers/home_providers.dart
    │       ├── screens/home_screen.dart
    │       └── widgets/
    └── viewer/
        ├── data/
        │   ├── external_opener_service.dart
        │   └── parsers/
        │       ├── pptx_parser.dart
        │       ├── spreadsheet_parser.dart
        │       └── text_chunk_reader.dart
        ├── domain/
        │   ├── parsed_presentation.dart
        │   ├── parsed_spreadsheet.dart
        │   └── viewer_settings.dart
        └── presentation/
            ├── screens/document_viewer_screen.dart
            └── widgets/
                ├── docx_document_view.dart
                ├── image_document_view.dart
                ├── legacy_format_view.dart
                ├── pdf_document_view.dart
                ├── pptx_document_view.dart
                ├── spreadsheet_document_view.dart
                └── text_document_view.dart
```

## Performance Optimizations

1. **Background Isolate Parsing**: `.xlsx`, `.csv`, `.pptx` ZIP/XML extraction, and large `.txt` indexing run inside `Isolate.run` so the UI thread never drops frames.
2. **Virtualized Rendering**: Large spreadsheets and multi-megabyte `.txt` logs render only visible rows/lines via `ListView.builder` rather than building full widget trees upfront.
3. **Tile-Based PDF Rendering**: `pdfrx` uses PDFium native rendering with on-demand page/tile caching.
4. **Bounded Image Decoding**: Images use `InteractiveViewer` with clean memory lifecycle management.

## Getting Started

1. Ensure you have **Flutter 3.50+ (Dart 3.14+)** installed.
2. Generate platform runners if needed (or run in an existing Flutter workspace):
   ```bash
   flutter create . --project-name doc_viewer_app
   flutter pub get
   ```
3. Run tests and static analysis:
   ```bash
   flutter analyze
   flutter test
   ```
4. Run the app:
   ```bash
   flutter run
   ```
