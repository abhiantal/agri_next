# StudyBook Academic Learning System & Notebook Engine Documentation

## 1. Overview
The **StudyBook Academic Learning System** is an enterprise-grade, offline-first academic knowledge canvas and curriculum management engine built natively into TimeChart. Designed specifically for university students, medical scholars (MBBS), engineering undergrads (B.Tech), law students, and competitive exam aspirants (UPSC, GRE, USMLE), it bridges hierarchical syllabus tracking, multimedia digital paper notes, freehand stylus sketching, AI tutor intelligence, active exam practice, and automated Pomodoro study time tracking.

* **Frontend Architecture**: [`lib/features/study_notes/studybook/`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/)
* **Backend Database & Storage**: [`package/sql_schma_repo/StudyBook/`](file:///d:/flutter_projects/time_chart/package/sql_schma_repo/StudyBook/)
* **Local Offline Engine**: SQLite via PowerSync localOnly tables & client caching
* **Cloud Infrastructure**: Supabase PostgreSQL with Row Level Security (RLS) & Storage Buckets

---

## 2. Complete Feature Catalog (Bullet Points)

### 📚 A. Curriculum & Syllabus Tree Architecture
* **Hierarchical Course Organization**:
  - **Course / Program Layer**: Degree program tagging (e.g. `MBBS 2nd Prof`, `B.Tech CSE`, `UPSC Prelims`).
  - **Semester / Year Layer**: Academic terms (e.g. `Semester 4`, `Year 2`, `Foundation Phase`).
  - **Subject Layer**: Academic discipline with custom color theming (`color_hex`) and material icons (`icon`).
  - **Unit Layer**: Large academic divisions grouping related chapters (`unit_id`, `unit_title`).
  - **Chapter Layer**: Sub-units containing topic breakdowns and exam weightage marks (`chapter_id`, `title`, `weightage_marks`).
  - **Topic Layer**: Granular, single-concept learning units (`topic_id`, `name`, `status`, `confidence_level`, `last_revised_at`, `linked_task_id`).
* **Interactive Topic Mastery Tracking**:
  - **4-Stage Status Pipeline**: `Not Started` ➔ `In Progress` ➔ `Revised` ➔ `Mastered`.
  - **Confidence Rating**: 1 to 5 star/numerical confidence scoring per topic.
  - **Last Revised Timestamp**: Automatically logs revision dates for spaced repetition scheduling.
* **Pointed Topic Builder**:
  - Pointed list formatting for effortless topic entry.
  - Instant bulleted view for syllabus topics.
* **Inline Unit & Topic Management**:
  - Fast inline dialogs to rename, edit weightage, or update existing units and topics without rebuilding the syllabus.
  - Reorder, append, or delete units and chapters with real-time UI synchronization.

---

### 📝 B. Executive Academic Note Editor & Canvas Studio
* **Digital Paper Surface Emulation**:
  - **5 Paper Templates**:
    - `Ruled`: Classic university lined paper aligned with text entry.
    - `Grid / Graph`: Precision millimeter grid for mathematics, physics, and diagrams.
    - `Dot Grid`: Minimalist bullet-journal dot matrix for sketching and structural layouts.
    - `Cornell Notes`: Professional divided academic layout (cues margin, body notes, summary box).
    - `Blank`: Freeform infinite thinking canvas.
  - **3 Curated Paper Tones**:
    - `Ivory`: Warm, eye-friendly classic parchment tone.
    - `Clean White`: High-contrast printable sheet.
    - `Dark Lab`: High-tech OLED slate canvas for late-night study sessions.
* **Cornell Notes Method Integration**:
  - **Cue Column (Left Margin)**: Dedicated field for keywords, study prompts, and active recall questions.
  - **Notes Canvas (Center)**: Primary lined note-taking surface with formatted text and drawings.
  - **High-Yield Summary (Bottom Box)**: Pinned summary container for quick review.
* **Stylus & Freehand Handwriting Canvas**:
  - **Pen Tool**: Crisp vector strokes with adjustable stroke thickness (`1.0` to `24.0`).
  - **Highlighter Mode**: Semi-transparent luminous highlighter for annotating notes without obscuring text.
  - **Eraser Tool**: Precision stroke eraser.
  - **Full Undo / Redo**: Multi-level state history stack.
  - **Neon & Academic Palettes**: Quick-access academic colors + custom HSV color picker.
* **Placed Scalable Diagrams & Images**:
  - Import external screenshots, anatomical diagrams, circuit schematics, or textbook figures.
  - Freely position, scale, and pin images directly onto the digital paper surface.
* **Integrated Audio Lecture Memo Recorder**:
  - Record live classroom lectures or personal voice summaries directly inside the note.
  - In-note playback dock with progress scrub bar, duration tracker, and audio attachment pill.
* **PDF Textbook & Slides Attachment**:
  - Attach lecture slide PDFs or textbook chapters directly to any note.
  - Deep-link to external slides for synchronized reading.
* **View-Only Protection Mode**:
  - Explicit read-only mode to prevent accidental edits while revising or reviewing.
  - Interactive checklists and media viewing remain operational in read-only mode.

---

### 🖨️ C. Executive PDF Publishing Engine
* **A4 Publication-Grade Layout**:
  - Generates crisp A4 PDF documents formatted with executive typography (Google Fonts Inter with Helvetica fallback).
  - Clean academic header with TimeChart StudyBook branding and generation timestamp.
  - Color-coded curriculum pills (`SUBJECT`, `CHAPTER`, `TOPIC`, `NOTE TYPE`).
* **Full-Bleed Canvas Rendering**:
  - Canvas sketches and handwriting expand to the full printable width (`531.44 points`).
  - Eliminates narrow, distorted, or pillar-boxed canvas views.
* **Smart Content Boundary & Auto-Crop**:
  - Analyzes vector strokes (`canvas_strokes`), placed diagrams, and pixel densities from the bottom up.
  - Automatically crops blank trailing space so pages contain only meaningful notes.
* **Multi-Page Proportional Slicing**:
  - **Page 1 Budgeting**: Allots proportional height beneath headers, tags, and Cornell summaries without overflowing.
  - **Continuation Slices**: Breaks long continuous canvases into cleanly paginated sheets (`NOTE SHEET X OF Y • Continuous Academic Surface`).
  - Completely resolves `PdfException: Widget won't fit into the page` errors.
* **Theme-Aware PDF Presentation**:
  - Dark Lab notes render with dark slate framing (`#0F172A`) and sky blue accents for tablet-style viewing.
  - Light paper notes render with crisp ivory/white backgrounds for physical printing.
* **Preview, Print & Local Download**:
  - Interactive fullscreen PDF preview.
  - Native wireless print dialog integration.
  - Direct download to device storage (`/storage/emulated/0/Download`).

---

### 🤖 D. AI Academic Tutor
* **Curriculum Context Anchoring**:
  - Attach any Syllabus Topic, Subject, or existing Study Note for grounded context.
* **3 Dedicated Learning Capabilities**:
  - **1. Deep Concept Explainer**:
    - Explains complex concepts at 3 depth tiers (`Beginner`, `Intermediate`, `Advanced`).
    - Uses intuitive analogies, clinical scenarios, and technical examples.
  - **2. Structured Note Summarizer**:
    - Condenses long lectures, PDFs, or textbook notes.
    - Generates high-yield key takeaways, Cornell summaries, and actionable checklists.
  - **3. Active Recall Generator**:
    - Generates 5 core conceptual questions with concise answers.
    - Generates 3 clinical or technical application scenarios.
    - Generates 2 memorable mnemonics / memory anchors.
    - Highlights 2 common exam pitfalls and examiner favorite traps.
* **1-Tap Action Dock**:
  - **Save as Study Note**: Instantly commits generated output to the database.
  - **Open in Editor**: Pre-fills the note editor for further writing or drawing.
  - **Copy to Clipboard**: Quick copy with haptic feedback.

---

### 🎯 E. Exam & Test Practice Engine
* **Interactive AI Quiz Engine (Mode 1)**:
  - **Question Formats**:
    - `🔘 Multiple Choice (MCQ)`: 4 randomized options with instant check feedback (green/red borders), correct answer highlighting, and rationale explanations.
    - `📝 Short Answer Q&A`: Conceptual exam questions with toggleable "Reveal Model Answer & Key Points" and self-scoring buttons (`Got it Right (+1)` / `Missed`).
    - `⚡ One-Word / Rapid Recall`: Fill-in-the-blank statements with tap-to-reveal answers.
    - `🎯 Mixed Mock Exam`: Blended test session simulating real university exams.
  - **Customizable Test Controls**:
    - Question counts: `3`, `5`, or `10` questions.
    - Difficulty levels: `Foundational`, `University Exam`, `Advanced / Clinical`.
  - **Live Score & Accuracy Tracking**:
    - Dynamic score banner displaying `Score: X / Y` and percentage accuracy.
    - "Retake Test" reset button for immediate re-testing.
* **Claude & ChatGPT-Grade Topic Notes Generator (Mode 2)**:
  - Generates comprehensive, publication-grade academic lecture notes.
  - **Standardized Master Note Structure**:
    - **Executive Summary & High-Yield Significance**: 2-3 sentence core definition and exam importance.
    - **1. Core Principles, Mechanisms & Definitions**: In-depth theoretical and physiological mechanisms.
    - **2. Comparative Analysis Table**: Markdown comparison table contrasting counterpart concepts.
    - **3. Clinical & Real-World Practical Scenarios**: Applied vignettes and engineering applications.
    - **4. High-Yield Mnemonics & Memory Anchors**: Memorable mnemonics, criteria, and key formulas.
    - **5. Common Exam Pitfalls & Examiner Favorites**: Confusing nuances and examiner traps.
    - **6. Summary Checklist**: Actionable must-know bullet checklist.
  - **1-Tap Workflow**:
    - `💾 Save to StudyBook`: Saves directly into notes with linked subject/chapter metadata.
    - `✏️ Open in Editor`: Launches editor for handwriting, annotations, or additions.
    - `🖨️ Export PDF`: Generates printable A4 study sheets.

---

### 💾 F. Local SQLite AI History System
* **Automatic Local Persistence**:
  - Every AI interaction (Tutor Explanations, Summaries, Active Recall, Exam Practice Sets, Master Notes) is automatically saved to the device's local SQLite database (`ai_chat_sessions` and `ai_chat_messages` tables).
  - 100% offline access—history is retained without network connectivity.
* **Executive AI History Bottom Sheet**:
  - Accessible via the **AI History** button on both the AI Tutor and Exam Prep screens.
  - **Real-Time Search**: Search through all past queries, topics, and question contents.
  - **Category Filter Tabs**:
    - `All AI History`: Unified log of all AI sessions.
    - `💡 AI Tutor`: Filtered to concept explanations and summaries.
    - `🎯 Exam Prep`: Filtered to quizzes, practice tests, and master notes.
  - **Session Cards**: Color-coded badges (`EXPLAIN`, `SUMMARY`, `RECALL`, `EXAM TEST`, `MASTER NOTES`), relative timestamps, topic titles, and preview text.
* **1-Tap Restore & Actions**:
  - **Restore to Screen**: Tapping any historical session restores the prompt, switches to the appropriate sub-tab, and reloads the full content onto the screen.
  - **Copy Response**: Direct copy of AI response text.
  - **Delete Session**: Removes specific entries from local SQLite.
  - **Clear All History**: Wipes stored sessions with confirmation dialog.

---

### ⏱️ G. Timekeeper & Task Ecosystem Bridge
* **Convert Syllabus Topics into Actionable Tasks**:
  - 1-tap conversion of any syllabus topic or note into a **Daily Task** (`DayTask`) or **Weekly Task** (`WeeklyTask`).
  - Sets priority, due dates, reminder notifications, and linked curriculum metadata.
* **Automated Pomodoro Study Tracking**:
  - Links focused Pomodoro sessions to specific subjects and syllabus topics.
  - Automatically increments `total_study_minutes` on the subject record.
* **Curriculum Note Linking**:
  - Link existing general notes to subjects, chapters, or syllabus topics via the curriculum picker sheet.

---

## 3. Backend Database Schema (`package/sql_schma_repo/StudyBook/`)

### 🗄️ Table 1: `public.study_subjects`
Manages subjects, academic programs, and the full hierarchical syllabus tree.

```sql
CREATE TABLE IF NOT EXISTS public.study_subjects (
    id                     UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id                UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    course_name            TEXT        NOT NULL DEFAULT '', -- e.g. 'MBBS 2nd Prof', 'B.Tech CSE'
    semester               TEXT        NOT NULL DEFAULT '', -- e.g. 'Semester 4', 'Year 2'
    name                   TEXT        NOT NULL,            -- e.g. 'Pathology', 'Discrete Math'
    code                   TEXT        NOT NULL DEFAULT '', -- e.g. 'PATH201'
    color_hex              TEXT        NOT NULL DEFAULT '#3B82F6',
    icon                   TEXT        NOT NULL DEFAULT 'school',
    syllabus_tree          JSONB       NOT NULL DEFAULT '[]'::jsonb,
    total_study_minutes    INT         NOT NULL DEFAULT 0,
    completed_topics_count INT         NOT NULL DEFAULT 0,
    total_topics_count     INT         NOT NULL DEFAULT 0,
    target_completion_date TIMESTAMPTZ,
    metadata               JSONB       NOT NULL DEFAULT '{}'::jsonb,
    created_at             TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at             TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

#### Key Indexes & Security
* `idx_study_subjects_user_updated`: `(user_id, updated_at DESC)` for high-speed chronological queries.
* `idx_study_subjects_course`: `(user_id, course_name, semester)` for multi-degree filtering.
* **Row Level Security (RLS)**: Enforces strict user isolation (`auth.uid() = user_id`) for SELECT, INSERT, UPDATE, and DELETE.

---

### 🗄️ Table 2: `public.study_notes`
Stores unified notes, digital canvas vector strokes, media attachments, and academic curriculum links.

```sql
CREATE TABLE IF NOT EXISTS public.study_notes (
    id             UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id        UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title          TEXT        NOT NULL DEFAULT '',
    content        TEXT        NOT NULL DEFAULT '',
    color_hex      TEXT        NOT NULL DEFAULT '#0F172A',
    is_pinned      BOOLEAN     NOT NULL DEFAULT false,
    tags           TEXT[]      NOT NULL DEFAULT '{}',
    checklist      JSONB       NOT NULL DEFAULT '[]'::jsonb,
    media_urls     TEXT[]      NOT NULL DEFAULT '{}', -- Unified array (images, audio memos, canvas exports)
    subject_id     UUID        REFERENCES public.study_subjects(id) ON DELETE SET NULL,
    chapter_title  TEXT        NOT NULL DEFAULT '',
    topic_title    TEXT        NOT NULL DEFAULT '',
    note_type      TEXT        NOT NULL DEFAULT 'general', -- 'general', 'academic', 'canvas', etc.
    document_url   TEXT,                                   -- Attached textbook / lecture slide PDF
    annotations    JSONB       NOT NULL DEFAULT '[]'::jsonb,
    linked_task_id UUID,                                   -- Connected DayTask or WeeklyTask
    academic_meta  JSONB       NOT NULL DEFAULT '{}'::jsonb, -- Canvas strokes, Cornell cues, paper templates
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

#### Key Indexes & Security
* `idx_study_notes_user_updated`: `(user_id, updated_at DESC)`
* `idx_study_notes_pinned`: `(user_id, is_pinned)`
* `idx_study_notes_tags`: GIN index on `tags` array
* `idx_study_notes_subject`: `(user_id, subject_id)`
* `idx_study_notes_type`: `(user_id, note_type)`
* `idx_study_notes_task`: `(user_id, linked_task_id)`
* **Row Level Security (RLS)**: Strict tenant isolation (`auth.uid() = user_id`).

---

### 🗄️ Table 3 & 4: Local SQLite Tables (`database_schema.dart`)
Offline-first on-device tables managed via PowerSync:
* **`ai_chat_sessions`**:
  - `id`: TEXT PRIMARY KEY
  - `title`: TEXT
  - `preview`: TEXT
  - `persona`: TEXT (`StudyBook AI Tutor`, `StudyBook Exam Prep`)
  - `is_mempalace_active`: INTEGER
  - `created_at`, `updated_at`: TEXT
* **`ai_chat_messages`**:
  - `id`: TEXT PRIMARY KEY
  - `session_id`: TEXT (Foreign Key to `ai_chat_sessions`)
  - `text`: TEXT
  - `is_user`: INTEGER (1 = user prompt, 0 = AI response)
  - `timestamp`: TEXT
  - `provider`: TEXT

---

### ☁️ Storage Buckets (`storage_buckets_policies.sql`)
* **Bucket: `study-materials`**:
  - Public & authenticated access for PDF textbooks, lecture handouts, and uploaded slides.
  - Isolated folder storage paths: `user_id/subject_id/filename`.
* **Bucket: `note-attachments` & `notes-media`**:
  - Stores high-resolution canvas PNG exports, diagram clippings, and recorded lecture audio memos.

---

## 4. Key Files Directory

| Component | File Path | Purpose |
| :--- | :--- | :--- |
| **Unified Study Notes Hub** | [`notebook_studybook_home_screen.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/screens/notebook_studybook_home_screen.dart) | Root container housing top navigation between Notebook and StudyBook. |
| **Main StudyBook Shell** | [`studybook_main_screen.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/screens/studybook_main_screen.dart) | Top sub-navigation capsule bar hosting Overview, Library, AI Tutor & Exam Prep. |
| **Overview Tab** | [`study_home_tab.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/screens/tabs/study_home_tab.dart) | Curriculum analytics banner, active subjects carousel, and recent study notes. |
| **Library Tab** | [`study_library_tab.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/screens/tabs/study_library_tab.dart) | Subject grid, course filtering, and syllabus management. |
| **AI Tutor Tab** | [`study_ai_tab.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/screens/tabs/study_ai_tab.dart) | Concept Explainer, Note Summarizer, Active Recall generator & AI History. |
| **Exam Prep Tab** | [`study_exam_practice_tab.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/screens/tabs/study_exam_practice_tab.dart) | Interactive MCQ/Short quiz engine, Claude-style Master Notes generator & AI History. |
| **Subject Details Screen** | [`subject_detail_screen.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/screens/subject_detail_screen.dart) | Full syllabus unit tree with progress bars and topic confidence scores. |
| **Academic Note Editor** | [`academic_note_editor_screen.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/screens/academic_note_editor_screen.dart) | Cornell layout, vector stylus canvas, audio recorder, and media attachments. |
| **Canvas Tool Dock** | [`academic_canvas_tool_dock.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/widgets/academic_canvas_tool_dock.dart) | Floating stylus dock with pen, highlighter, eraser, thickness slider, and color palette. |
| **Subject Card** | [`subject_card.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/widgets/subject_card.dart) | Overview card with topic counters, progress bars, and overflow-resilient text layout. |
| **Syllabus Tree Tile** | [`syllabus_tree_tile.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/widgets/syllabus_tree_tile.dart) | Expandable Unit/Chapter/Topic tiles with inline edit actions and status chips. |
| **Academic Callout Box** | [`academic_callout_box.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/widgets/academic_callout_box.dart) | Clinical, Formula, Legal, and Mnemonic callout containers. |
| **Study Stat Banner** | [`study_stat_banner.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/widgets/study_stat_banner.dart) | Academic progress summary banner with hours and completion rates. |
| **Topic Notes Sheet** | [`topic_notes_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/bottom_sheets/topic_notes_sheet.dart) | Bottom sheet listing topic-linked notes with view protection and PDF export. |
| **AI History Sheet** | [`study_ai_history_bottom_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/bottom_sheets/study_ai_history_bottom_sheet.dart) | Searchable local SQLite session viewer with 1-tap restore, copy, and deletion. |
| **Add Unit Sheet** | [`add_syllabus_unit_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/bottom_sheets/add_syllabus_unit_sheet.dart) | Unit creation dialog with pointed topic list builder. |
| **Add Subject Sheet** | [`add_edit_subject_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/bottom_sheets/add_edit_subject_sheet.dart) | Subject metadata configuration (name, code, course, color, icon). |
| **Study Task Sheet** | [`create_study_task_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/bottom_sheets/create_study_task_sheet.dart) | Bridges syllabus topics directly into the Daily and Weekly Task engines. |
| **Study Note Picker** | [`study_note_picker_bottom_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/bottom_sheets/study_note_picker_bottom_sheet.dart) | Modal dialog enabling 1-tap note attachment across Daily Tasks, Goals, and Diary. |
| **Curriculum Linker** | [`link_curriculum_note_bottom_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/bottom_sheets/link_curriculum_note_bottom_sheet.dart) | Links general notes to specific academic subjects, chapters, and topics. |
| **PDF Engine** | [`study_note_pdf_service.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/services/study_note_pdf_service.dart) | Multi-page full-bleed A4 PDF generation with auto-crop and continuous slicing. |
| **AI Assistant Service** | [`study_ai_assistant_service.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/services/study_ai_assistant_service.dart) | Generates structured MCQs, short answers, active recall, and Claude master notes. |
| **AI History Service** | [`study_ai_history_service.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/services/study_ai_history_service.dart) | Local SQLite persistence layer connecting StudyBook to device chat tables. |
| **Ecosystem Bridge** | [`study_ecosystem_bridge_service.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/services/study_ecosystem_bridge_service.dart) | Links Pomodoro timer logs and task completion states with StudyBook subjects. |
| **Subject Model** | [`study_subject_model.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/models/study_subject_model.dart) | Data model for subjects, syllabus hierarchy, and chapter/topic computation. |
| **Academic Note Adapter**| [`academic_note_adapter.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/models/academic_note_adapter.dart) | Extensions providing Cornell cues, paper templates, and canvas strokes access. |
| **Library Provider** | [`study_library_provider.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/providers/study_library_provider.dart) | State management for subjects, syllabus hierarchy, and topic mastery. |
| **Subject Repository** | [`study_subject_repository.dart`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/repositories/study_subject_repository.dart) | Database CRUD operations for `public.study_subjects` via Supabase & PowerSync. |
| **Backend Subjects SQL** | [`study_subjects.sql`](file:///d:/flutter_projects/time_chart/package/sql_schma_repo/StudyBook/study_subjects.sql) | PostgreSQL schema, indexes, RLS, and permissions for study subjects. |
| **Backend Notes SQL** | [`study_notes.sql`](file:///d:/flutter_projects/time_chart/package/sql_schma_repo/StudyBook/study_notes.sql) | PostgreSQL schema, indexes, RLS, and permissions for unified study notes. |

---

## 5. Quality Audit, Hardening & Verification

As part of the comprehensive deep audit and hardening, the StudyBook subsystem underwent rigorous verification and remediation:
* **PostgreSQL Foreign Key Integrity**: Fixed a foreign key collision in [`StudyEcosystemBridgeService`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/services/study_ecosystem_bridge_service.dart) where `category_id` was previously assigned a `study_subjects` UUID, triggering constraint violations with `public.categories(id)`. Now safely sets `'category_id': null` while preserving subject association in `metadata.subject_id`.
* **Defensive Hierarchy Parsing**: `StudySubjectModel.fromJson` incorporates safe list checks (`rawTree is List ? rawTree : []`) on `syllabus_tree`, ensuring corrupted JSON rows or missing arrays do not result in fatal cast crashes.
* **Auth Guarding**: Wrapped `PowerSyncService().currentUserId` inside `try/catch` in `StudySubjectRepository`, preventing uninitialized assertion crashes when testing offline or prior to auth configuration.
* **Responsive UI Layouts & Ellipsis Protection**:
  - Hardened [`SubjectCard`](file:///d:/flutter_projects/time_chart/lib/features/study_notes/studybook/widgets/subject_card.dart) with `Expanded` wrappers and `TextOverflow.ellipsis` to prevent `RenderFlex` overflows on ultra-compact screens (`320px` width).
  - Verified across 15 distinct viewport and font scale configurations (`320px`, `360px`, `390px`, `430px`, `768px` at text scales `1.0x`, `1.3x`, `1.6x`) with **zero overflows**.
* **Rapid Action & Double-Tap Guards**: Added `_isSaving` guards across all modal sheets (`add_edit_subject_sheet.dart`, `add_syllabus_unit_sheet.dart`, `create_study_task_sheet.dart`).
* **Standardized Custom Snackbars**: Replaced standard scaffold snackbars with [`CustomSnackbar.show`](file:///d:/flutter_projects/time_chart/lib/widgets/custom_snackbar.dart), stripping raw exception text (`: $e`) and ensuring clean, informative user messages.
* **Automated Test Validation**: 100% pass rate across 43 automated tests ([`study_notes_unit_test.dart`](file:///d:/flutter_projects/time_chart/test/features/study_notes/study_notes_unit_test.dart), [`study_notes_widget_and_flow_test.dart`](file:///d:/flutter_projects/time_chart/test/features/study_notes/study_notes_widget_and_flow_test.dart), [`study_note_feedback_deduplication_test.dart`](file:///d:/flutter_projects/time_chart/test/features/study_notes/study_note_feedback_deduplication_test.dart), [`study_notes_security_and_load_test.dart`](file:///d:/flutter_projects/time_chart/test/features/study_notes/study_notes_security_and_load_test.dart)).
