# Timekeeper Alarm Module Documentation

## 1. Overview
The **Timekeeper Alarm Module** is a robust, hardware-backed, self-contained alarm clock and scheduling system built directly into Time Chart. It functions independently of the social and task notification subsystems, providing a 100% reliable wake-up experience that breaks through system Doze mode, silent modes, and screen locks.

It is located under [`lib/features/Timekeeper/`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper) and integrated alongside Pomodoro in the unified [PomodoroTimekeeperHomeScreen](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/screens/pomodoro_timekeeper_home_screen.dart).

---

## 2. Core Features & Capabilities

### ⏰ Full-Screen Waking Alarm Experience
* **Wake-From-Sleep & Over-Lockscreen Display**:
  - Automatically wakes the physical device display when an alarm triggers, even if the phone screen is off or the phone is locked.
  - Utilizes Android native window flags (`setShowWhenLocked(true)`, `setTurnScreenOn(true)`, and `FLAG_KEEP_SCREEN_ON`) declared in [`MainActivity.kt`](file:///d:/flutter_projects/time_chart/android/app/src/main/kotlin/com/timechart/app/MainActivity.kt) and [`AndroidManifest.xml`](file:///d:/flutter_projects/time_chart/android/app/src/main/AndroidManifest.xml).
  - Launches [`TimekeeperRingScreen`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/screens/timekeeper_ring_screen.dart) as a prioritized full-screen modal over the root navigator.
* **Cold-Start Launch (App Closed/Killed)**:
  - If the app is closed or killed in the background, Android's `fullScreenIntent` launches `MainActivity`.
  - [`main.dart`](file:///d:/flutter_projects/time_chart/lib/main.dart) immediately initializes `TimekeeperAlarmService`, catches the active alarm, and displays the full-screen ring view without delay.

---

### 🎨 Cyber-Nocturnal Visual Design
* **Animated Dual Radar Sonar Rings**:
  - Ambient radial glow canvas featuring continuous expanding concentric wave ripples behind the central emblem.
* **Animated Ringing Bell Emblem**:
  - Central notification badge with rhythmic rotational wiggle physics and neon radiant drop shadows.
* **Hero Digital Clock**:
  - Giant 76sp bold time digits with neon primary glow and pulsing live seconds counter (`:ss`).
  - High-contrast AM/PM capsule and formatted localized date display.
* **Frosted Alarm Label Card**:
  - Glassmorphic container highlighting the custom alarm label (or an inspiring morning wake-up message), active tone name, and snooze status.

---

### 🛑 Slide-to-Dismiss & Wake-Up Challenges
* **Fluid Slide-To-Dismiss Track**:
  - 64px tall frosted track with animated double-arrow chevrons.
  - Draggable circular thumb that requires an intentional 75%+ slide gesture to prevent accidental dismissals while half-asleep.
  - Triggers heavy haptic feedback upon completion.
* **Math Puzzle Challenge (`AlarmChallengeType.math`)**:
  - Embeds [`TimekeeperMathChallengeWidget`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/widgets/timekeeper_challenge_widget.dart) directly on the screen.
  - Generates arithmetic problems tailored to user-selected difficulty (`Easy`, `Medium`, `Hard`).
  - Alarm cannot be dismissed until the correct mathematical solution is solved and submitted.
* **Shake Challenge (`AlarmChallengeType.shake`)**:
  - Embeds [`TimekeeperShakeChallengeWidget`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/widgets/timekeeper_challenge_widget.dart).
  - Requires the user to physically shake the device a set number of times (monitored via accelerometer sensors) to stop the alarm.

---

### 🔊 Resilient Audio & Continuous Vibration Engine
* **Hardware Alarm Audio Stream**:
  - Plays audio through the device `STREAM_ALARM` channel via `package:alarm`, ensuring high-volume output even when the phone is on mute or vibrate.
  - Supports looping audio, volume ramping/fade-in (0s to 120s), and custom audio file selection.
* **Resilient Audio Fallback**:
  - Managed by [`TimekeeperAudioService`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/services/timekeeper_audio_service.dart).
  - If the native alarm player is muted or delayed by OS power management, a secondary looping fallback player engages automatically to ensure no alarm goes silent.
* **Continuous Physical Vibration Engine**:
  - Dedicated vibration loop runs directly on the device while the screen is active:
    - **`standard`**: Balanced 800ms periodic pulse.
    - **`rapid`**: High-frequency 400ms rapid vibration burst.
    - **`heartbeat`**: Double-pulse rhythm (heavy + medium impact every 1200ms).

---

### 💤 Snooze & Recurrence Rules
* **Smart Snooze Handling**:
  - Configurable duration: `5 min`, `10 min`, `15 min`, `20 min`.
  - Max snooze limiter (`1`, `3`, `5`, or `Unlimited`) with remaining snooze badge.
* **Day-of-Week Recurrence**:
  - Custom multi-day repeat bitmask (Monday through Sunday).
  - Summary badges: *"Once"*, *"Every day"*, *"Weekdays"*, *"Weekends"*, or custom day chips.
  - Automatically resets snooze counters and schedules the next occurrence upon dismissal.

---

### 🛡️ Zero Notification Footprint
* **Complete Notification Isolation**:
  - Timekeeper alarms **never** post to `flutter_local_notifications`.
  - Timekeeper alarms are guarded at the source in [`alarm_manager_service.dart`](file:///d:/flutter_projects/time_chart/lib/notifiations_alarm/alarm_manager_service.dart) to ensure they are **never saved to the user's notification inbox**.
  - All foreground alarms cleanly stop and dismiss when completed.

---

## 3. Hardware Architecture & ID Allocation

* **Hardware ID Offset**: `500000` to `899999`
  - Formula: `500000 + (alarmId.abs() % 399999)`
  - Completely isolates Timekeeper hardware alarms from notification alarms (0 - 499999) and Pomodoro alarms (900000+).
* **Payload Verification**:
  - Alarms carry JSON payload: `{"module": "timekeeper", "alarm_id": <id>, "challenge": <type>, ...}`.
  - Prevents external alarm handlers from suppressing or modifying Timekeeper alarms.

---

## 4. Key Files Directory

| Component | File Path | Description |
| :--- | :--- | :--- |
| **Ring Screen** | [`timekeeper_ring_screen.dart`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/screens/timekeeper_ring_screen.dart) | Full-screen waking alarm UI with radar rings, clock, and slide-to-dismiss. |
| **Alarm Service** | [`timekeeper_alarm_service.dart`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/services/timekeeper_alarm_service.dart) | Hardware scheduling, ring-stream listening, and full-screen route pusher. |
| **Alarm Provider** | [`timekeeper_alarm_provider.dart`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/providers/timekeeper_alarm_provider.dart) | UI state management for alarms list, toggling, and upcoming countdowns. |
| **Audio Service** | [`timekeeper_audio_service.dart`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/services/timekeeper_audio_service.dart) | Sound library manager, file picker, and fallback audio loop. |
| **Storage Service** | [`timekeeper_storage_service.dart`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/services/timekeeper_storage_service.dart) | SharedPreferences persistence layer for alarm configurations. |
| **Alarm Model** | [`timekeeper_alarm_model.dart`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/models/timekeeper_alarm_model.dart) | Data model for times, repeat days, vibration patterns, and challenges. |
| **Editor Sheet** | [`timekeeper_alarm_editor_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/bottom_sheets/timekeeper_alarm_editor_sheet.dart) | Time picker, label input, repeat selector, and pinned bottom save bar. |
| **Tone Picker** | [`timekeeper_tone_picker_sheet.dart`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/bottom_sheets/timekeeper_tone_picker_sheet.dart) | Ringtone preview selector, volume slider, and custom audio loader. |
| **Challenges** | [`timekeeper_challenge_widget.dart`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/widgets/timekeeper_challenge_widget.dart) | Interactive Math Puzzle and Shake-to-Wake dismissal widgets. |
| **Home Screen** | [`timekeeper_home_screen.dart`](file:///d:/flutter_projects/time_chart/lib/features/Timekeeper/screens/timekeeper_home_screen.dart) | Standalone and embedded alarms list with digital clock header. |
