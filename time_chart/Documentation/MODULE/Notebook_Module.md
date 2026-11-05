# Notebook & Cyber Notes Module Documentation

## 1. Overview
The **Notebook & Cyber Notes Module** is a state-of-the-art multimedia knowledge canvas built directly into TimeChart. Designed as a comprehensive replacement for **Notion, Apple Notes, and Google Keep**, it combines rich text editing, interactive checklists, multimedia attachments, voice notes, freehand blueprint sketching, and NOVA AI intelligence.

It is housed under [`lib/features/study_notes/notebook/`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/) and accessible via the unified Study Notes hub ([`notebook_studybook_home_screen.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/screens/notebook_studybook_home_screen.dart)), central navigation, and the [Analytics Sidebar](file:///d:/flutter_projects/time_chart/lib/features/analytics/analytics_sidebar.dart).

---

## 2. Core Features & Capabilities

### 📝 Unified Note Editor & Viewer
* **Dual View & Edit Modes**:
  - **View Mode**: Clean reading presentation with interactive checklist toggling and tappable media.
  - **Edit Mode**: Real-time writing canvas supporting title, body content, checklists, voice recordings, and media uploads.
* **Harmonized Color Theme Engine**:
  - Notes can be themed in rich curated dark aesthetic colors (e.g., `#0F172A` Obsidian, `#1E1B4B` Midnight Indigo, `#064E3B` Forest, `#7F1D1D` Crimson).
  - Automatically adapts the entire AppBar, canvas background, and floating dock to match the note's custom accent color.
* **Priority Pinning & Organization**:
  - Pin important notes to the top of the workspace.
  - Search notes in real time by title, content, or tag.

---

### ☑️ Interactive Checklists
* **Task Lists within Notes**:
  - Add, reorder, and complete checklist items directly inside any note.
  - Interactive checkboxes with instant strike-through styling.
  - Visual completion percentage bar tracking note progress.

---

### 🎨 Hand-Drawn Blueprint & Sketching Canvas
* **Dedicated Sketching Studio ([NoteSketchScreen](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/screens/note_sketch_screen.dart))**:
  - Full-screen drawing canvas for diagrams, mind maps, signatures, and handwritten thoughts.
* **Professional Drawing Tools**:
  - **Pen Tool**: Crisp vector strokes with variable line thickness (`1.0` to `24.0`).
  - **Highlighter Mode**: Semi-transparent luminous highlighter for annotating drawings.
  - **Eraser Tool**: Smooth stroke erasing.
  - **Blueprint Grid**: Optional mathematical background grid overlay.
  - **Full Undo / Redo**: Multi-level state history.
* **Palette & Color Picker**:
  - Curated neon cyber palette + advanced RGB/HSV color picker sheet ([sketch_custom_color_picker_bottom_sheet.dart](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/bottom_sheet/sketch_custom_color_picker_bottom_sheet.dart)).
* **Direct PNG Export**:
  - Sketches are rendered to high-resolution PNG images and automatically attached to the active note.

---

### 🎙️ Audio Voice Notes & Media Attachments
* **Integrated Voice Recording**:
  - Attach audio notes and voice memos directly to any note.
  - In-note audio player with scrub bar and duration display.
* **Multimedia Gallery**:
  - Attach high-resolution photos and videos.
  - Uses [`MediaPicker`](file:///d:/flutter_projects/time_chart/lib/media_utility/media_picker.dart) and [`MediaDisplay`](file:///d:/flutter_projects/time_chart/lib/media_utility/media_display.dart) for compression and fullscreen viewing.

---

### 🤖 NOVA AI Assistant Integration
* **Intelligent Note Copilot ([note_nova_ai_bottom_sheet.dart](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/bottom_sheet/note_nova_ai_bottom_sheet.dart))**:
  - **Summarize**: Condenses long notes into brief executive summaries.
  - **Extract Action Items**: Automatically analyzes note text and creates a checklist of tasks.
  - **Fix Grammar & Polish**: Elevates writing tone and eliminates typos.
  - **Brainstorm Ideas**: Generates complementary thoughts, outlines, or counter-perspectives.
  - Powered by [`NoteAiService`](file:///d:/flutter_projects/time_chart/lib/ai_services/features/notes/note_ai_service.dart).

---

### 🏷️ Multi-Tag Taxonomy & Category Filtering
* **Dynamic Tag System ([note_tags_bottom_sheet.dart](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/bottom_sheet/note_tags_bottom_sheet.dart))**:
  - Assign custom tags (e.g., `#Work`, `#Ideas`, `#Fitness`, `#Meeting`).
  - Interactive horizontal tag filter bar on the main notes dashboard.
  - Color-coded tag chips on note cards.

---

### 🔄 Convert Note to Day Task
* **Direct Task Generation**:
  - Users can convert any note or note checklist item directly into an actionable **Daily Task** with a single tap.
  - Uses [`NoteDayTaskConverter`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/utils/note_day_task_converter.dart) to compile title, checklist items, and curriculum metadata.
  - Automatically bridges with [`DayTaskProvider`](file:///d:/flutter_projects/time_chart/lib/features/personal/task_model/day_tasks/providers/day_task_provider.dart).

---

## 3. Architecture & Data Persistence

### 💾 Offline-First Architecture
* **State Management**: [`NoteProvider`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/providers/note_provider.dart)
  - Registered globally in [`app_setup.dart`](file:///d:/flutter_projects/time_chart/lib/core/providers/app_setup.dart).
  - Handles optimistic updates, live searching, tag filtering, and pin toggling.
* **Storage Layer**: [`NoteRepository`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/repositories/note_repository.dart)
  - Persists notes locally using SQLite via PowerSync and syncs bi-directionally with the Supabase backend (`public.study_notes` table, schema documented in [`package/sql_schma_repo/StudyBook/study_notes.sql`](file:///d:/flutter_projects/time_chart/package/sql_schma_repo/StudyBook/study_notes.sql)).
  - Offline-first: Full reading, editing, and creating capabilities when disconnected from the internet.

---

## 4. Key Files Directory

| Component | File Path | Description |
| :--- | :--- | :--- |
| **Main Notes Hub** | [`notes_screen.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/screens/notes_screen.dart) | Grid & list view of notes, search bar, and tag filters. |
| **Note Editor** | [`note_editor_screen.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/screens/note_editor_screen.dart) | Multimedia editor/viewer with checklists, audio memos, and color harmonizer. |
| **Drawing Canvas** | [`note_sketch_screen.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/screens/note_sketch_screen.dart) | Freehand vector sketching studio with grid and PNG export. |
| **Note Model** | [`note_model.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/models/note_model.dart) | Data model for notes, checklists, media, tags, and academic links. |
| **State Provider** | [`note_provider.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/providers/note_provider.dart) | State management for searching, sorting, and CRUD. |
| **Repository** | [`note_repository.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/repositories/note_repository.dart) | Offline PowerSync/SQLite persistence and Supabase sync service. |
| **Note Card Widget** | [`note_card.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/widgets/note_card.dart) | Staggered grid note card with previews and checklists. |
| **Task Converter** | [`note_day_task_converter.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/utils/note_day_task_converter.dart) | Utility compiling rich formatted notes into actionable DayTasks. |
| **NOVA AI Sheet** | [`note_nova_ai_bottom_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/bottom_sheet/note_nova_ai_bottom_sheet.dart) | AI summarization, checklist generation, and writing assistant. |
| **Actions Sheet** | [`note_actions_bottom_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/bottom_sheet/note_actions_bottom_sheet.dart) | Quick action modal for pin, convert to task, color, and delete. |
| **Color Picker Sheet**| [`note_color_picker_bottom_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/bottom_sheet/note_color_picker_bottom_sheet.dart) | Palette selector for note canvas backgrounds. |
| **Tags Sheet** | [`note_tags_bottom_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/bottom_sheet/note_tags_bottom_sheet.dart) | Multi-tag selector and tag manager. |
| **Sketch Colors** | [`sketch_custom_color_picker_bottom_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/notebook/bottom_sheet/sketch_custom_color_picker_bottom_sheet.dart) | Granular color picker for drawing tools and highlighters. |

---

## 5. Hardening, Error Handling & Quality Verification

During the comprehensive system audit and hardening cycle, the following robustness and security measures were established:
* **Defensive JSON Ingestion**: `NoteModel.fromJson` incorporates defensive typing (`raw is List ? raw : []`) for `checklist`, `tags`, `media_urls`, and `annotations`, preventing unhandled type cast exceptions when reading corrupted or null SQLite rows.
* **Uninitialized Auth Guard**: `NoteRepository` safely wraps `PowerSyncService().currentUserId` lookups in a `try/catch` fallback block to prevent unhandled runtime assertion crashes in offline or unit testing environments.
* **Double-Submission Prevention**: Save and update handlers in `NoteEditorScreen` are protected with active boolean guards (`if (_isSaving) return;`).
* **Sanitized Custom Feedback**: All user notifications use [`CustomSnackbar.show`](file:///d:/flutter_projects/time_chart/lib/widgets/custom_snackbar.dart) (`SnackbarType.success`, `error`, `warning`). Raw exception strings (`: $e`) and SQL traces are strictly withheld from the user interface.
* **Automated Test Coverage**:
  - **Unit Tests**: [`test/features/study_notes/study_notes_unit_test.dart`](file:///d:/flutter_projects/time_chart/test/features/study_notes/study_notes_unit_test.dart) verifies JSON round-tripping, list serialization, checklist state transitions, and task conversion.
  - **Widget Tests**: [`test/features/study_notes/study_notes_widget_and_flow_test.dart`](file:///d:/flutter_projects/time_chart/test/features/study_notes/study_notes_widget_and_flow_test.dart) verifies responsive rendering across mobile and tablet dimensions (`320px` to `768px`) with font scales from `1.0x` to `1.6x`.
  - **Multi-Tenant Security & Load**: [`test/features/study_notes/study_notes_security_and_load_test.dart`](file:///d:/flutter_projects/time_chart/test/features/study_notes/study_notes_security_and_load_test.dart) certifies IDOR isolation and SQL injection immunity across 40 concurrent user accounts.
