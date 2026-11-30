# Khmer Book: digital library + AI exam builder

Flutter app that loads Khmer textbooks (PDF) from a shared Google Drive folder, lets students read them on their phone, and uses Gemini to turn a book's lessons into practice exams that can be saved as Word or PDF.

<!-- Add phone screenshots here: library, reader, exam builder, generated exam -->
<!-- ![Screens](docs/screens.png) -->

## Features

- **Library:** lists the books in a Google Drive folder and downloads them on demand
- **Reader:** smooth PDF reading (Syncfusion PDF viewer), with offline caching of downloaded books
- **AI exam builder:** pick a book, and Gemini (`gemini-2.5-flash`) reads it, lists its lessons and writes an exam:
  - Multiple choice (ជ្រើសរើស)
  - Fill in the blank (បំពេញចន្លោះ)
  - Written answer (ឆ្លើយសំណួរ)
- **Export:** save exams as `.docx` or `.pdf` with Khmer fonts, and reopen saved exams
- **Khmer and English interface**

## Tech

Flutter · Dart · Google Drive API · Gemini API (`google_generative_ai`) · Syncfusion PDF · `pdf` · `archive`

## Run

API keys are passed at build time, not stored in the code:

```bash
flutter pub get
flutter run \
  --dart-define=GEMINI_API_KEY=your-gemini-key \
  --dart-define=DRIVE_API_KEY=your-google-api-key
```

The Drive folder the library reads from is `libraryFolderId` in `lib/services/google_drive_service.dart`. Share that folder as "anyone with the link can view".

For a release build use the same `--dart-define` flags with `flutter build apk`.

## Project layout

```
lib/
├── main.dart
├── models/      # book_model, exam_model
├── screens/     # home, book reader, AI exam, exam builder
└── services/    # google_drive, gemini, exam_export (.docx/.pdf), drive_save, auth
```
