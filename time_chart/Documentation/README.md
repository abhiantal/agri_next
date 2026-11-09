# Time Chart — Master System Documentation & Architectural Blueprint

Welcome to the comprehensive system documentation for **Time Chart**, an enterprise-grade, offline-first productivity, social action network, real-time communication, and AI-powered self-actualization platform built on Flutter, Supabase, and PowerSync.

---

## 🗂️ Documentation Directory Structure

```
Documentation/
│
├── README.md                                  # [THIS FILE] Master System Index & Architecture Overview
├── all_files.md                               # Complete Flat & Grouped Manifest of All 601 Dart Files, 21 Tests & 42 SQL Schemas
│
├── FEATCHER/                                  # Core Feature Blueprints & Technical Catalog
│   ├── README.md                              # Functional user engines & animated canvas headers
│   ├── Comprehensive_Features_Catalog.md      # Detailed file-by-file feature implementation breakdown
│   └── Futuristic_App_Replacements_Blueprint.md# Strategic vision: unifying WhatsApp, Instagram, Twitter, Todoist & YouTube
│
├── PERSONAL/                                  # Personal Productivity Engine
│   ├── Day_Task_business_logic.md             # 24-hour micro-planning, subtasks, recurrence & priorities
│   ├── Day_Task_notifications_features.md      # Timely reminder triggers & wake-up alarms
│   ├── Week_Task_business_logic.md            # Weekly sprint planning & category allocation
│   ├── Week_Task_notifications_features.md    # Mid-week check-ins & weekly summary digests
│   ├── Long_Goal_business_logic.md            # Multi-month milestones, roadmap tracking & KPI tracking
│   ├── Long_Goal_notifications_features.md    # Milestone deadline alerts & motivation pings
│   ├── Bucket_List_business_logic.md          # Lifetime aspirations, travel, experiences & achievement proofs
│   ├── Bucket_List_notifications_features.md  # Anniversary & serendipity reminders
│   ├── Diary_Entry_business_logic.md          # End-to-end encrypted personal reflections, mood tracking & media attachments
│   └── Diary_Entry_notifications_features.md  # Evening reflection prompts & mindfulness nudges
│
├── SOCIAL_CHATS/                              # Social Action Network, Real-Time Messaging & Calling
│   ├── Social_Post_business_logic.md          # Polymorphic post sharing (tasks, goals, diary), reels, reactions & comments
│   ├── Social_Post_notifications_features.md  # Likes, reposts, mentions & trending notifications
│   ├── Chats_Calling_business_logic.md        # 1:1 chats, group vaults, WebRTC encrypted voice & video calling, PiP mode
│   └── Chats_Calling_notifications_features.md# WebRTC signaling, incoming call push notifications & message alerts
│
├── ANALYTICS/                                 # Performance, Competitions & AI Insights
│   ├── Dashboard_business_logic.md            # Productivity clock, category breakdown, streaks & 8-page PDF executive report
│   ├── Dashboard_notifications_features.md    # Daily productivity score announcements & weekly reviews
│   ├── Competition_business_logic.md          # Head-to-head productivity battles, participant stakes & leaderboards
│   ├── Competition_notifications_features.md  # Battle round countdowns, lead changes & final victory toasts
│   ├── Leaderboard_business_logic.md          # Global, regional & squad productivity ranking algorithms
│   ├── Leaderboard_notifications_features.md  # Rank promotion/demotion alerts
│   ├── Mentorship_business_logic.md           # Mentor-mentee matching, goal review approvals & progress auditing
│   └── Mentorship_notifications_features.md   # Mentorship request notifications & feedback reminders
│
├── MODULE/                                    # Academic & Deep Work Focus Modules
│   ├── StudyBook_Module.md                    # Structured academic courses, chapters, PDF annotations & flashcards
│   ├── Notebook_Module.md                     # Rich markdown notes, tags, hierarchical folder vaults
│   ├── Study_Note_Feedback_Module.md          # Automated AI note polishing, structure extraction & actionable checklists
│   ├── Pomodoro_Module.md                     # Configurable focus/break cycles, white noise generator & session analytics
│   └── Timekeeper_Module.md                   # Chronometer tracking, activity tagging & time billing calculations
│
└── HELPER_FEATCHER/                           # Shared Infrastructure, AI & Core Utilities
    ├── NOVA_AI_Architecture.md                # Multi-LLM universal router, prompt templates, offline fallbacks & token pools
    ├── Notification_and_Alarm.md              # Android Exact Alarm Manager, DND bypass, soundscapes & FCM cloud sync
    ├── Media_Utility_and_Studio.md            # Supabase Storage bucket client, image compression, cropping & canvas drawing
    ├── Reward_Tags.md                         # Gamified scratch cards, unlockable badges, XP curves & streak shields
    ├── Subscription_And_Monetization.md       # Free vs Pro vs Squad tiers, sachet passes, Razorpay & in-app purchases
    ├── Subscription_Module_Integration_Plan.md# Paywall sheet triggers, entitlement guards & squad billing logic
    ├── User_Settings_and_Preferences.md       # Security (PIN/Biometric), quiet hours, notification matrix & themes
    └── Location_Geofencing_System.md          # Location-based task triggering, place tagging & privacy-safe fencing
```

---

## 🏗️ High-Level System Architecture

Time Chart is built on a modern **Offline-First Reactive Architecture**:

```mermaid
graph TD
    UI[Flutter UI Layer - Material 3 + Custom Canvas Animations] --> Provider[ChangeNotifier & BaseProvider Layer]
    Provider --> Repositories[Feature Data Repositories]
    
    subgraph Data Synchronization Engine
        Repositories --> PowerSync[PowerSync Client - SQLite Database]
        PowerSync <-->|Streaming Sync| SupabaseDB[(Supabase PostgreSQL + RLS)]
    end
    
    subgraph AI & Media Subsystems
        Repositories --> NovaAI[NOVA AI Engine - Universal LLM Router]
        NovaAI --> GeminiAPI[Google Gemini API]
        Repositories --> MediaUtil[Media Studio & Compression]
        MediaUtil --> Storage[(Supabase Storage Buckets)]
    end
    
    subgraph Alarms & Real-Time
        Repositories --> AlarmMgr[Exact Alarm Manager & TTS]
        Repositories --> WebRTC[WebRTC Signaling & P2P Media]
        SupabaseDB --> EdgeFunctions[Supabase Edge Functions & FCM Trigger]
        EdgeFunctions --> FCM[Firebase Cloud Messaging]
    end
```

---

## 📊 Codebase Statistics

| Metric | Value |
|---|---|
| **Total `lib/` Dart Source Files** | **601** |
| **Total Test Files (`test/`)** | **21** (100% Passing) |
| **Backend SQL Schemas (`package/sql_schma_repo/`)** | **42** |
| **Total Monitored Source Assets** | **664** |
| **Flutter Analyzer Status** | **0 errors, 0 warnings, 0 lints** |
| **Deployment Verdict** | **PRODUCTION READY** |

---

## 🔗 Quick Links
- 📄 **[Complete Files Manifest (`all_files.md`)](file:///D:/flutter_projects/time_chart/Documentation/all_files.md)**
- 🚀 **[Futuristic App Replacements Blueprint](file:///D:/flutter_projects/time_chart/Documentation/FEATCHER/Futuristic_App_Replacements_Blueprint.md)**
- 📖 **[Comprehensive Features Catalog](file:///D:/flutter_projects/time_chart/Documentation/FEATCHER/Comprehensive_Features_Catalog.md)**

