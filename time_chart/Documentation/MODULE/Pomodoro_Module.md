# Pomodoro Focus Module Documentation

## 1. Overview
The **Pomodoro Focus Module** is a high-performance, distraction-free productivity engine built directly into Time Chart. It empowers users to achieve deep focus, enter flow states, and combat mental fatigue using scientifically backed time-boxing cycles, ambient soundscapes, voice synthesis (TTS), and task linkage.

It is housed under [`lib/features/pomodoro/`](file:///d:/flutter_projects/time_chart/lib/features/pomodoro) and integrated alongside Timekeeper in the unified [PomodoroTimekeeperHomeScreen](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/screens/pomodoro_timekeeper_home_screen.dart).

---

## 2. Core Features & Capabilities

### ⏱️ Adaptive Focus Modes
* **Deep Focus (`deepFocus`)**:
  - Default: **25 minutes** (customizable from 1 to 180 minutes).
  - Primary Theme Accent: Radiant Cyber Indigo / Blue (`#3B82F6`).
  - Purpose: Uninterrupted concentration on critical cognitive tasks.
* **Short Break (`shortBreak`)**:
  - Default: **5 minutes** (customizable from 1 to 30 minutes).
  - Primary Theme Accent: Emerald Green (`#10B981`).
  - Purpose: Rapid recovery, hydration, and eye relaxation.
* **Long Break (`longBreak`)**:
  - Default: **15 minutes** (customizable from 1 to 60 minutes).
  - Primary Theme Accent: Violet / Purple (`#8B5CF6`).
  - Purpose: Extended rest after completing 4 consecutive Pomodoro cycles.

---

### 🎛️ Mode Switcher Capsule & Duration Customization
* **Capsule Mode Switcher**:
  - Prominent horizontal selector located at the top of the duration sheet.
  - Allows instant switching between Deep Focus, Short Break, and Long Break.
  - Automatically swaps available preset pills and default target times.
* **Dynamic Quick Presets**:
  - **Focus Mode Presets**: `15 min`, `25 min`, `45 min`, `60 min`, `90 min`.
  - **Break Mode Presets**: `3 min`, `5 min`, `10 min`, `15 min`, `20 min`.
* **Precision Number Input**:
  - Clean, borderless numeric input field with direct minute typing.
  - Validates and clamps minutes between `1` and `180`.
  - Instant `Apply Custom Duration` action button with tactile haptic feedback.

---

### 🎵 Ambient Soundscape Engine
* **Binaural & Natural Soundscapes**:
  - **Binaural Beats**: Alpha / Theta brainwave entrainment frequencies for heightened focus.
  - **White Noise / Pink Noise**: Ambient sound maskers to eliminate office and household distractions.
  - **Natural Rain & Forest**: Soothing precipitation and natural rustling acoustic layers.
  - **Cosmic Drone**: Deep space frequency synthesis for nocturnal deep-work sprints.
* **Custom Device Audio**:
  - Users can load local `.mp3`, `.wav`, or `.aac` audio files from device storage to use as their personal study soundscapes.

---

### 🗣️ Completion Voice Synthesis & Audio Alarms
* **AI & Text-To-Speech (TTS) Completion Voices**:
  - Announces session completion with inspiring vocal affirmations.
  - Presets: `Mentor`, `Calm Guide`, `Energizer`.
  - Fully customizable completion message (e.g., *"Focus session complete! Take a deep breath and relax."*).
* **Hardware Chime Alerts**:
  - Gentle chime and harmonic bell audio assets triggered upon timer zero.

---

### 🧘 Zen Mode (Full-Screen Distraction Shield)
* **OLED Blackout Canvas**:
  - Tapping Zen Mode strips away app bars, system status indicators, sidebars, and tab navigation.
  - Displays only a pulsing circular progress ring and countdown timer in high-contrast neon.
  - Prevents multitasking and visual distraction during study or work sessions.

---

### 🔗 Task & Goal Integration
* **Task Linking**:
  - Sessions can be bound to active **Daily Tasks**, **Weekly Goals**, or **Long-term Objectives**.
  - Tracks accumulated focus minutes against the associated task.

---

## 3. Architecture & State Management

### 🔄 Singleton Provider Pattern
* **Class**: [`PomodoroProvider`](file:///d:/flutter_projects/time_chart/lib/features/pomodoro/providers/pomodoro_provider.dart)
* **Lifecycle**: Registered globally at root in [`app_setup.dart`](file:///d:/flutter_projects/time_chart/lib/core/providers/app_setup.dart).
* **Persistent Ticking**:
  - Utilizes a continuous 1-second `Timer.periodic`.
  - Timer continues ticking in the background when navigating between tabs or leaving the screen.
  - `dispose()` is guarded to avoid invalidating the singleton across screen transitions.

---

## 4. Key Files Directory

| Component | File Path | Description |
| :--- | :--- | :--- |
| **Main Screen** | [`pomodoro_screen.dart`](file:///d:/flutter_projects/time_chart/lib/features/pomodoro/screens/pomodoro_screen.dart) | Core focus timer UI with circular ring and controls. |
| **Unified Hub** | [`pomodoro_timekeeper_home_screen.dart`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/screens/pomodoro_timekeeper_home_screen.dart) | Integrated tabbed home for Pomodoro and Timekeeper. |
| **State Provider** | [`pomodoro_provider.dart`](file:///d:/flutter_projects/time_chart/lib/features/pomodoro/providers/pomodoro_provider.dart) | Singleton ChangeNotifier controlling timer state and audio. |
| **Data Models** | [`pomodoro_session_model.dart`](file:///d:/flutter_projects/time_chart/lib/features/pomodoro/models/pomodoro_session_model.dart) | Enum models for modes, soundscapes, and session metrics. |
| **Duration Sheet** | [`pomodoro_duration_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/pomodoro/bottom_sheets/pomodoro_duration_sheet.dart) | Mode switcher capsule, duration presets, and custom input. |
| **Soundscape Sheet** | [`pomodoro_soundscape_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/pomodoro/bottom_sheets/pomodoro_soundscape_sheet.dart) | Ambient audio picker and volume controller. |
| **Task Selector** | [`pomodoro_task_selector_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/pomodoro/bottom_sheets/pomodoro_task_selector_sheet.dart) | Connects active timer to user tasks and goals. |
