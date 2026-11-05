# 🎨 Media Utility, Creative Studio & Storage Architecture — Complete Specification

A comprehensive technical and functional specification of the **Media Utility & Creative Studio System** in Time Chart (NOVA). This document covers the **Unified Media Architecture**, the **9 Supabase Storage Buckets**, the **Media Studio Lab Engines**, and all **Features in Bullet Points**.

---

## 🧭 1. Architectural Overview & Design Blueprint

* **Single Universal Media Pipeline:**
  * Serves all 14 core modules: Day Tasks, Weekly Milestones, Long Goals, Bucket Lists, Diary Reflections, Social Posts, Reels, Stories, Chat Attachments, Profile Avatars, Community Wallpapers, and Notes.
  * Centralized controller: [`UniversalMediaService`](file:///d:/flutter_projects/time_chart/lib/media_utility/universal_media_service.dart) manages file picking, EXIF normalization, compression, local cache priming, background uploading, and signed URL resolution.
* **Security & Deterministic Storage Paths:**
  * **RLS Compliance**: Every file uploaded to private buckets is anchored to the user's ID: `{userId}/{entityId}/{bucketType}/{sha256_hash}.{ext}`.
  * **Chat Attachments**: Anchored to conversation container: `{userId}/{chatId}/chat-media/{sha256_hash}.{ext}`.
  * **Zero Permission Leakage**: Private buckets enforce strict Row Level Security (RLS); access requires signed tokenized URLs with configurable time-to-live (TTL).
* **Predictive URLs & Optimistic Local Caching:**
  * **Instant UI**: Files are cached locally in the app's document sandbox using their storage path as the primary key.
  * **Predictive Generation**: Pre-computes the final Supabase storage URL before background network upload finishes, enabling instant optimistic posting without waiting for network completion.
  * **Background Upload Queue**: Background isolate worker queues uploads with auto-retry and exponential backoff over flaky networks.

---

## 🪣 2. Cloud Storage Architecture (The 9 Supabase Buckets)

Configured via `package/sql_schma_repo/storage_buckets/storage_buckets_policies.sql`:

| Bucket Name | Access Tier | Size Limit | Supported MIME Types | Purpose & Module Usage |
| :--- | :---: | :---: | :--- | :--- |
| **`user-avatars`** | **Public** | `15 MB` | Images only (`jpeg`, `png`, `webp`, `heic`) | User profile pictures, group chat avatars, community icons, chat wallpapers, and community backgrounds. |
| **`daily-task-media`** | **Private** | `50 MB` | All common types (Images, Video, Audio, Docs) | Proof-of-work photos, focus session attachments, voice notes, and completion verification proof. |
| **`weekly-task-media`**| **Private** | `50 MB` | All common types | Weekly sprint deliverables, PDF attachments, and checkpoint media. |
| **`long-goals-media`** | **Private** | `50 MB` | All common types | Milestone progress evidence, certificates, and strategic goal media. |
| **`bucket-media`** | **Private** | `50 MB` | All common types | Travel photos, adventure videos, and bucket list experience proofs. |
| **`social-media`** | **Private** | `100 MB`| All common types | High-definition Instagram-style carousel photos, 9:16 vertical reels, 24-hour action stories, and sponsored ad videos. |
| **`chat-media`** | **Private** | `50 MB` | All common types | In-chat images, video clips, voice note audio files, and document attachments. |
| **`diary-media`** | **Private** | `50 MB` | All common types | Private daily reflection photos, mood voice notes, and journal attachments. |
| **`notes-media`** | **Private** | `50 MB` | All common types | Cyber notes attachments, code snippets, diagrams, and reference documents. |

---

## 📌 3. All Module Features (Bullet Points)

### 3.1 Full-Featured Media Studio (`MediaStudioScreen`)
- **Creative Suite Launcher (`MediaStudioScreen.open`)**:
  - Launches directly from any composer screen (Social Create Post, Task Feedback, Goal Milestone, Diary, Chat).
  - Accepts raw files, `EnhancedMediaFile`, or `MediaAssetModel` collections.
  - Multi-asset switcher: Carousel thumbnail tray allowing rapid switching between multiple images and video clips.
- **3 Specialized Production Labs**:
  - `Video Lab`: Video trimming, speed controls, aspect ratio cropping, and volume adjustments.
  - `Audio Lab`: Multi-track mixer, voiceover recording, and background music attachment.
  - `Visual FX Lab`: Cinematic color filters, manual image adjustments, and drawing annotations.
- **Export & Return Pipeline (`MediaStudioResult`)**:
  - Compiles edited assets, voiceover tracks, audio attachments, and trim metadata into a unified result object returned directly to the calling screen.

### 3.2 Video Lab & Post-Production Suite (`StudioVideoLab`)
- **Precise Video Trimming**:
  - Dual-thumb range scrubber with millisecond precision slider (`RangeValues`).
  - Real-time video position listener automatically loops playback within the selected trim window.
  - Live duration counter displaying trimmed duration vs original total duration.
- **Playback Speed Controller**:
  - Speed presets: `0.5x` (Slow Motion), `0.75x`, `1.0x` (Normal), `1.25x`, `1.5x`, `2.0x` (Fast Forward/Timelapse).
- **Aspect Ratio Cropping Stage**:
  - 5 Standard Presets:
    - `Free`: Original recorded aspect ratio.
    - `1:1 Square`: Optimized for feed grids.
    - `4:5 Portrait`: High-engagement feed format.
    - `16:9 Landscape`: Cinematic widescreen.
    - `9:16 Vertical`: Full-screen mobile reel and story format.
- **Audio Channel Controls**:
  - 1-Tap Video Mute switch.
  - Video Audio Volume slider (0% to 200% boost).
  - Video rotation (90°, 180°, 270°) and horizontal flip.

### 3.3 Audio Lab & Multi-Track Mixer (`StudioAudioLab`, `StudioWaveformVisualizer`)
- **3-Channel Audio Mixing Console**:
  - *Channel 1 (Video Original Audio)*: Independent volume slider (0.0 to 1.0).
  - *Channel 2 (Background Music)*: Independent volume slider (0.0 to 1.0) with loop toggle.
  - *Channel 3 (Voiceover Recording)*: Independent volume slider (0.0 to 1.0).
- **In-Studio Voiceover Recorder**:
  - Real-time microphone audio capture with live animated soundwave visualizer (`StudioWaveformVisualizer`).
  - Synchronous playback: Plays the video stage while recording voiceover to ensure perfect narration timing.
  - Discard, re-record, and preview actions.
- **Background Music Attachment**:
  - Attach audio tracks from device storage or the app's sound library.
  - Audio waveform scrubbing to align soundtrack drop with video action.

### 3.4 Visual FX, Color Filters & Adjustments (`StudioVisualFxLab`, `ColorFilters`)
- **11 Real-Time Cinematic Color Filters**:
  - `Normal`: Unfiltered raw color space.
  - `Vivid`: High-saturation color pop for outdoor achievements.
  - `Cinema`: Moody teal-and-orange cinematic color matrix.
  - `Warm`: Amber-shifted golden hour tone.
  - `Cool`: Crisp oceanic blue tone.
  - `Vintage`: Faded film aesthetic with soft contrast.
  - `Cyberpunk`: Neon purple and cyan futuristic tone.
  - `B&W (Black & White)`: High-contrast monochrome fine art.
  - `Sepia`: Classic antique warmth.
  - `Dramatic`: Deep shadows and punchy mid-tones.
  - `HDR`: Expanded dynamic range simulation.
- **Manual Granular Tuning Sliders**:
  - Brightness adjustment (-1.0 to +1.0).
  - Contrast adjustment (-1.0 to +1.0).
  - Saturation adjustment (-1.0 to +1.0).
  - Real-time GPU-accelerated `ColorFiltered` matrix transformation.

### 3.5 Freehand Drawing & Annotation Canvas (`DrawingPainter`)
- **Vector Drawing Layer**:
  - Overlay freehand markup, arrows, highlights, and handwriting directly on photos and video stills.
- **Brush Controls**:
  - Brush Size slider (Fine, Medium, Thick, Highlighter).
  - Opacity slider (Solid ink vs Semi-transparent highlighter).
  - Color Palette picker (Presets + custom color wheel).
- **Undo / Redo / Clear**:
  - Step-by-step stroke history stack with instant undo and clear-all capabilities.

### 3.6 Custom In-App Camera Engine (`CameraCaptureScreen`)
- **Zero-Latency Capture**:
  - Built with native camera package supporting hardware-accelerated photo and video capture.
- **Lens & Flash Controls**:
  - Front / Back camera toggle with smooth flip animation.
  - Flash modes: `Auto`, `On`, `Off`, and continuous `Torch` light for night capture.
- **Shutter Ergonomics**:
  - Single tap: Captures high-resolution photo.
  - Hold shutter button: Begins video recording with circular fill countdown progress.
  - Release shutter: Ends video recording and transitions immediately to editor suite.
- **Composition Aids**:
  - Rule-of-thirds grid overlay.
  - Zoom controls (Pinch-to-zoom + 1x, 2x, 3x zoom chips).

### 3.7 Advanced Multi-Album Gallery Picker (`GalleryPickerScreen`, `AlbumPickerBottomSheet`)
- **Album Folder Navigation**:
  - Custom album dropdown: Access Camera Roll, Screenshots, Downloads, WhatsApp Media, Instagram, and custom user folders.
- **Media Filtering**:
  - Filter tabs: `All Media`, `Photos Only`, `Videos Only`.
- **Multi-Selection Engine**:
  - Multi-select mode allowing up to 10 media assets in a single batch.
  - Numbered selection badges (1, 2, 3...) showing order of selection for carousels.
  - Instant preview banner showing count and selected thumbnails before confirmation.

### 3.8 Universal Media Picker & Sheet Modals (`EnhancedMediaPickerBottomSheet`, `MediaPicker`)
- **All-in-One Attachment Modal**:
  - Single standardized bottom sheet accessible across the entire app.
  - 1-Tap Options:
    - 📷 `Take Photo`: Launches in-app camera in photo mode.
    - 🎥 `Record Video`: Launches in-app camera in video mode.
    - 🎤 `Record Audio`: Opens enhanced voice recorder.
    - 🖼️ `Gallery`: Opens multi-album photo and video picker.
    - 📄 `Document`: Opens system file picker for PDFs, spreadsheets, and archives.
    - 🎨 `Media Studio`: Launches creative editing lab.
- **Validation Engine**:
  - Automatic file size checks against target bucket quota (15 MB for avatars, 50 MB for tasks, 100 MB for social).
  - File extension and MIME type validation.

### 3.9 Unified Media Display & Player Engine (`MediaDisplay`, `EnhancedMediaDisplay`)
- **Adaptive Smart Rendering**:
  - Automatically identifies asset type (image, video, audio, document) and renders the appropriate interactive player.
- **Multi-Layout Modes**:
  - `Single`: Responsive aspect-ratio stage.
  - `Grid`: 2x2 or 3x3 photo thumbnail mosaic with "+N more" overflow badge.
  - `Carousel`: Smooth horizontal swipeable carousel with animated page indicator dots.
- **Interactive Full-Screen Media Viewer**:
  - Tap any photo to open full-screen pinch-to-zoom viewer.
  - Double-tap to zoom (1x to 3x).
  - Swipe down to dismiss gesture with smooth physics.
  - Download / Save to Gallery action button.

### 3.10 Animated Audio Player & Waveform Visualizer (`AnimatedAudioPlayer`)
- **Interactive Soundwave Visualizer**:
  - Renders multi-bar audio waveform that dances during playback.
  - Scrubbable progress bar: Drag along waveform to seek to exact timestamp.
- **Player Controls**:
  - Play / Pause toggle with smooth state transitions.
  - Playback speed multiplier: `1.0x`, `1.5x`, `2.0x`.
  - Elapsed time and total duration readout.
  - Volume control and mute toggle.

### 3.11 Enhanced Audio Recorder (`EnhancedAudioRecorder`)
- **High-Fidelity Audio Capture**:
  - High-sample-rate voice recording (AAC / M4A format) optimized for voice clarity and low file size.
- **Recording Ergonomics**:
  - Real-time sound amplitude waveform visualizer.
  - Live elapsed recording timer.
  - Pause, Resume, and Cancel (trash) actions.
  - In-place playback review before sending or attaching to tasks.

### 3.12 Image EXIF Rotation & Orientation Fixer (`ImageRotationFixer`)
- **Hardware Orientation Normalization**:
  - Solves the common mobile issue where photos taken on Android/iOS cameras appear rotated 90° or inverted.
  - Automatically reads EXIF orientation tags from raw image bytes and bakes the correct rotation directly into the JPEG file before upload.

### 3.13 Predictive Uploads & Background Sync Engine
- **Local Cache Priming (`primeLocalCache`)**:
  - Stores captured photos and videos in the app's local document directory before upload starts.
  - Assigns the local file path to the UI immediately, guaranteeing zero UI freeze.
- **Predictive Storage Path Resolution**:
  - Computes `predictedUrl` using the deterministic path: `{userId}/{entityId}/{bucket}/{sha256}.{ext}`.
  - Database records store this canonical path immediately.
- **Background Isolate Uploader**:
  - Runs in a background Flutter isolate, preventing frame drops during large video uploads.
  - Auto-retries failed uploads when internet reconnects.

### 3.14 Storage Telemetry & Usage Monitoring
- **Storage Consumption Audit**:
  - Communicates with PostgreSQL stored procedure `get_user_storage_usage(userId)`.
  - Computes total bytes consumed and file counts across all 9 buckets.
  - Surfaces data in `StorageSettingsScreen` to help users manage their cloud quota.

---

## 🗄️ 4. Storage SQL DDL & Access Policies

Enforced in `package/sql_schma_repo/storage_buckets/storage_buckets_policies.sql`:

```sql
-- Storage Usage Calculation Stored Procedure
CREATE OR REPLACE FUNCTION public.get_user_storage_usage(p_user_id UUID)
RETURNS TABLE (
    bucket_name TEXT,
    total_size  BIGINT,
    file_count  BIGINT
)
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    RETURN QUERY
    SELECT
        o.bucket_id,
        COALESCE(SUM(COALESCE((o.metadata->>'size')::BIGINT, 0)), 0),
        COUNT(*)
    FROM storage.objects o
    WHERE o.bucket_id IN (
        'user-avatars', 'bucket-media', 'daily-task-media',
        'weekly-task-media', 'long-goals-media', 'social-media',
        'chat-media', 'diary-media', 'notes-media'
    )
    AND (
        (string_to_array(o.name, '/'))[1] = p_user_id::text
        OR o.owner = p_user_id
    )
    GROUP BY o.bucket_id
    ORDER BY o.bucket_id;
END;
$$;

-- RLS: Upload to own user folder
CREATE POLICY "storage_insert_own_folder"
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
    bucket_id IN (
        'user-avatars', 'bucket-media', 'daily-task-media',
        'weekly-task-media', 'long-goals-media', 'social-media',
        'chat-media', 'diary-media', 'notes-media'
    )
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR (bucket_id = 'chat-media' AND internal.is_chat_member((string_to_array(name, '/'))[1]::uuid))
    )
);

-- RLS: Delete own files
CREATE POLICY "storage_delete_own_files"
ON storage.objects
FOR DELETE
TO authenticated
USING (
    (string_to_array(name, '/'))[1] = auth.uid()::text
    OR owner = auth.uid()
);
```

