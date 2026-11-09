# Time Chart Features & Architecture Documentation

All functional features, modules, navigation drawers, and visual canvas components across the Time Chart application have been audited and documented.

Please view the core architectural documents:
* 🚀 **[Futuristic_App_Replacements_Blueprint.md](file:///D:/flutter_projects/time_chart/Documentation/FEATCHER/Futuristic_App_Replacements_Blueprint.md)** *(How Time Chart Replaces WhatsApp, Instagram, Twitter, LinkedIn, YouTube, Snapchat, TikTok & Todo apps)*
* 📖 **[Comprehensive_Features_Catalog.md](file:///D:/flutter_projects/time_chart/Documentation/FEATCHER/Comprehensive_Features_Catalog.md)** *(Full technical catalog of all existing modules, screens, and files)*

---

### 📱 Functional User Features (Engines)
1. **Personal Productivity** (`lib/features/personal/`): Day Tasks, Week Tasks, Long Goals, Bucket List, Diary & Categories.
2. **Social Action Network** (`lib/features/social/`): Feed, Reels, Polymorphic Post Sharing (Tasks, Goals, Diary), Reactions, Comments, Saves, Follows.
3. **Real-Time Calling** (`lib/features/calling/`): WebRTC 1-on-1 Encrypted Voice & HD Video Calling, Draggable PiP, and Global Incoming Call Overlay.
4. **Chats & Messaging** (`lib/features/chats/`): Direct 1:1 Messages, Groups, Communities, Media Vaults, Disappearing Messages.
5. **Analytics & Performance Audits** (`lib/features/analytics/`): Productivity Dashboards, Executive 8-Page PDF Report Generator, AI Mindset Analysis, Competitions, Mentorship.
6. **Study Notes & Academic System** (`lib/features/study_notes/`): Notebooks, StudyBooks, OCR Scanner, Exam Planner, Flashcards & AI Smart Feedback.
7. **Timekeeper & Pomodoro Engine** (`lib/features/time_promo/`): Pomodoro Timer, Timekeeper interval sessions, deep work streaks.
8. **NOVA AI Chatbot & Universal AI Services** (`lib/features/nova_chat_bot/` & `lib/ai_services/`): Floating Chatbot, Universal LLM Router, Token Manager, Offline Intelligence, AI Caption Generator.
9. **Alarm & Notifications** (`lib/notifiations_alarm/` & `lib/notifications/`): Fullscreen Waking Alarms (DND bypass), FCM Cloud Messaging, Habit Reminders.
10. **Gamified Rewards** (`lib/reward_tags/`): Interactive Scratch Cards & Achievement Badges.
11. **User Profile & Identity** (`lib/user_profile/`): Bio, Avatar/Banner, Milestone Showcase.
12. **Security & App Lock** (`lib/user_settings/` & `lib/config/`): Biometrics (Fingerprint/Face), 4-Digit PIN Lock, Custom Theme Engine.
13. **Media Utility** (`lib/media_utility/`): Compression, Trimming, and Cropping Pipeline.
14. **Subscription, Plans & Monthly Audit Hub** (`lib/subscription/` & `lib/user_settings/screens/all_plans_screen.dart`): AllPlansScreen (Free, Pro, Squad, Sachet Passes, Signup-based MonthlyReportCycle PDF Audits).

---

### 🎨 Sidebar Navigation & Animated Visual Headers (UI Components)
1. **Personal Sidebar Drawer** ([personal_sidebar.dart](file:///D:/flutter_projects/time_chart/lib/features/personal/task_model/personal_sidebar.dart)): Slide-out drawer navigation for tasks, goals, habits, and diary.
   - **Ocean Wave Header** ([personal_sidebar_header.dart](file:///D:/flutter_projects/time_chart/lib/features/personal/task_model/personal_sidebar_header.dart)): Cinematic animated ocean wave canvas scene.
2. **Analytics Sidebar Drawer** ([analytics_sidebar.dart](file:///D:/flutter_projects/time_chart/lib/features/analytics/analytics_sidebar.dart)): Slide-out drawer navigation for analytics, leaderboards, and mentoring.
   - **Solar System 3D Header** ([analytics_sidebar_header.dart](file:///D:/flutter_projects/time_chart/lib/features/analytics/analytics_sidebar_header.dart)): Mathematical 3D cosmic planetary canvas simulation.
