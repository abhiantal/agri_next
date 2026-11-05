# NOVA Local-First AI Architecture (Zero-API Specification)

## 🌌 Overview: 100% Local, Zero-API AI System
**NOVA** is the **100% local-first, zero-cloud-API** intelligence engine powering **time chart**.

Unlike standard AI applications that depend on paid external cloud APIs (OpenAI, Gemini, Groq, Claude), NOVA operates **entirely on the user's local device**:
- **0 External AI APIs** — No cloud dependencies, no rate limits, no network downtime.
- **0 API Keys** — No `.env` secrets, no billing accounts, no token subscriptions ($0.00 cost forever).
- **100% Privacy** — Not a single byte of user diaries, tasks, or personal habits ever leaves the device.
- **1000% Mathematical Accuracy** — Facts and metrics are directly extracted from local PowerSync SQLite, completely eliminating AI hallucinations.

---

## 🏛️ 1. Zero-API Architecture Diagram

```mermaid
graph TD
    UI[App Features: Day / Week / Goal / Diary / Notes / Reports] 
        │
        ▼
    PowerSyncDB[(PowerSync Local SQLite Database)]
        │
        ├──> [1. Deterministic SQL Fact Engine] 
        │       • Exact task counts, completion %, streaks, focus minutes
        │       • 100% mathematical accuracy (Zero Hallucination)
        │
        ├──> [2. MemPalace Verbatim Semantic Memory]
        │       • Local vector embeddings (MiniLM / Gemma on-device)
        │       • Wings -> Rooms -> Drawers -> Closets
        │       • Instant semantic search over past diaries and notes
        │
        ▼
    NOVALocalEngine[NOVA Local Intelligence Engine]
        │
        ├──> [Offline Heuristic Engine] (Ultra-fast, <5ms, rule-based formatting)
        └──> [Local On-Device LLM] (Optional: Ollama localhost / llama.cpp / on-device Gemma)
        │
        ▼
    Verified Accurate Output (100% Private, 0 External APIs, 100% Offline)
```

---

## 🗄️ 2. The 3 Core Local Pillars

### Pillar 1: The PowerSync SQL Fact Engine (Exact Truth)
The biggest flaw of cloud AI is hallucination—models invent numbers and misremember dates. 
In NOVA, **all facts come directly from PowerSync SQLite**:
- Task completion rates: `SELECT count(*) FROM day_tasks WHERE is_completed = 1`
- Focus time: `SUM(duration_minutes)`
- Active streaks & goals: `SELECT * FROM long_goals WHERE is_active = 1`
- **Result:** Math is 1000% exact before any text is generated.

### Pillar 2: MemPalace Verbatim Memory Engine (Semantic Recall)
For natural language memory (e.g., *"What did I write when I was feeling burned out 3 weeks ago?"*), MemPalace runs directly on the device:
- **Wings:** Broad scopes (`wing:projects`, `wing:personal_goals`, `wing:habits`).
- **Rooms:** Time and session bounds (`room:2026-10-23`, `room:sunday_reflection`).
- **Drawers:** Exact, verbatim text chunks (never summarized, never paraphrased).
- **Local Embeddings:** Runs local vector similarity (`all-MiniLM-L6-v2` or `embeddinggemma`) on CPU/GPU with **0 API calls**.

### Pillar 3: NOVA Local Generation Engine (Zero-API Synthesis)
When producing coaching questions, daily feedback, or weekly PDF reports:
1. **Rule-Based Deterministic Synthesis (< 5ms):** High-speed, data-driven templates that format verified SQLite metrics into psychological insights.
2. **Local Model (Optional for Rich Chat):** Connects to a local engine running on localhost (e.g., [Ollama](https://ollama.com) with `llama3.2:3b` or `qwen2.5:3b`) or on-device via Flutter MediaPipe. Requires **no internet and no API key**.

---

## 🚫 3. What Was Removed (Legacy Cloud Stack vs New Local Stack)

| Component | Legacy Cloud Architecture (Removed) | New Local NOVA Architecture |
|---|---|---|
| **External APIs** | Groq, DeepSeek, Gemini, OpenAI, Mistral | **NONE (0 External APIs)** |
| **API Keys** | 8+ keys per provider in `.env` | **0 Keys Needed** |
| **Monthly Cost** | Paid per 1,000 tokens | **$0.00 Free Forever** |
| **Data Privacy** | Sent to third-party US cloud servers | **100% Stays on User Device** |
| **Offline Behavior** | Failed or timed out without Wi-Fi | **Works 100% in Airplane Mode** |
| **Data Accuracy** | AI guessed and hallucinated numbers | **1000% True (Powered by local SQLite)** |
| **Memory Recall** | Truncated by token context limits | **Complete historical memory via MemPalace** |

---

## 🧭 4. How Each App Feature Operates Locally

| Feature | Local Engine Responsible | How It Works Without Any Cloud API |
| :--- | :--- | :--- |
| **Daily Reflection Questions** | `DiaryAIService` + SQLite | Selects and calibrates psychological reflection questions based on the user's active goals and logged emotions in PowerSync. |
| **Mindset & Performance Reports** | `ReportAiService` + PowerSync | Analyzes exact weekly completion percentages, focus hours, and streaks; produces structured psychological analysis for PDF export. |
| **Task Verification & Scoring** | `UniversalAIService` (Local) | Evaluates task duration, checklist completion, and logged activity timestamps deterministically. |
| **Day & Week Planning** | `DayTaskAIService` / `WeeklyTaskAIService` | Breaks high-level categories into actionable daily time blocks using proven productivity frameworks (Eisenhower matrix, Pomodoro). |
| **Goal Milestone Roadmap** | `LongGoalAIService` | Generates multi-week target milestones mathematically divided by target end dates. |
| **Notes & Bucket List** | `NoteAIService` / `BucketAIService` | Organizes notes and ideas into structured action checklists stored in local tables. |
| **Social Captions & Badges** | `CaptionAIService` | Generates punchy, milestone-driven captions from completed task data and earned badges. |
| **Historical Memory Search** | MemPalace Engine | Searches across months of verbatim diaries and completed tasks using local vector matching. |

---

## 📂 5. Local Service Directory Map

All local intelligence is organized cleanly across these services:

```
lib/
├── ai_services/
│   ├── services/
│   │   ├── universal_ai_service.dart      # Central coordinator (routes to local engines)
│   │   ├── mempalace_service.dart         # Local verbatim memory, Wings/Rooms/Drawers & semantic search
│   │   ├── nova_offline_engine.dart       # High-speed deterministic heuristic synthesis
│   │   ├── nova_cache_engine.dart         # Local in-memory caching
│   │   └── token_manager_service.dart     # Local quota & usage tracking
│   ├── constants/
│   │   └── ai_constants.dart              # Local personas & task categories
│   └── models/
│       └── ai_response_model.dart         # Standardized result model
│
├── features/
│   ├── personal/
│   │   ├── diary_model/services/diary_ai_service.dart       # Local diary reflections & coaching
│   │   ├── task_model/day_tasks/services/day_task_ai_service.dart # Local task breakdown
│   │   ├── task_model/week_task/services/weekly_task_ai_service.dart # Local weekly planning
│   │   ├── task_model/long_goal/services/long_goal_ai_service.dart # Local milestone roadmap
│   │   └── bucket_model/services/bucket_ai_service.dart     # Local bucket list generator
│   ├── notes/services/note_ai_service.dart                  # Local note action extraction
│   ├── social/services/caption_ai_service.dart              # Local caption generator
│   └── analytics/dashboard/services/report_ai_service.dart  # Data-backed psychological reports
│
└── services/
    └── powersync_service.dart                               # Local SQLite ground truth database
```

---

## 🎯 6. Key Takeaway

The new NOVA system is **100% self-sufficient**:
- **PowerSync** supplies the **100% accurate data**.
- **MemPalace** supplies the **verbatim historical memory**.
- **NOVA Engine** supplies the **local insights and guidance**.
- **Zero API keys. Zero cloud fees. 1000% accurate.**
