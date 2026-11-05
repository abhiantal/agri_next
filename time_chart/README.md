# Time Chart

**Time Chart** is a comprehensive, AI-enhanced personal growth, productivity, and habit-tracking ecosystem. It goes beyond simple task management by combining deep cycle tracking, social features, and AI-driven psychological analysis. Track, improve, and manage your cycles, habits, actions, and tasks to reach your ultimate potential.

## ✨ Features

- **Advanced Personal Tracking & Organization:** Multi-layered goal setting, cycle/habit management, streaks tracking, and an interactive calendar.
- **AI-Powered Mindset Analysis:** Personalized psychological and behavioral insights driven by advanced AI (Claude) based on your unique data.
- **Enterprise-Grade Analytics & Reporting:** Beautiful, highly polished PDF performance reports featuring donut charts, heatmaps, and detailed trend breakdowns.
- **Gamification & Rewards:** Earn experience points, unlock premium tiers (Spark to Nova), and gain customized category rewards.
- **Social Connectivity:** Connect with friends or mentors, share achievements on your feed, and communicate via direct chat.
- **Offline-First:** Robust local storage using SQLite ensures you never lose progress, seamlessly syncing once back online.

## 🛠️ Technology Stack

- **Framework:** [Flutter](https://flutter.dev/) (Cross-platform for iOS and Android)
- **Backend Services:** Supabase (Database, Auth, Edge Functions)
- **Offline Database:** sqlite_async & PowerSync
- **Push Notifications:** Firebase Cloud Messaging (FCM) & local notifications
- **Multimedia:** Built-in camera, audio recording, and photo pickers with intelligent caching and compression
- **UI/Charts:** Custom PDF generator, fl_chart, google_fonts

## 🚀 Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

### Prerequisites
- Flutter SDK (version ^3.9.2)
- Dart SDK
- Supabase Account & Project configuration
- Firebase Account (for FCM configuration)

### Running the App Locally

1. **Clone the repository**
   ```bash
   git clone https://github.com/your-username/time_chart.git
   cd time_chart
   ```

2. **Install Dependencies**
   ```bash
   flutter pub get
   ```

3. **Environment Setup**
   Create a `.env` file at the root of the project to store your API keys and configuration secrets (e.g., Supabase keys, AI service keys). Make sure it matches the variables required in `lib/config/env_manager.dart` or similar.

4. **Run the Application**
   ```bash
   flutter run
   ```

## 📂 Project Structure

- `lib/features/`: Contains the core feature modules (analytics, chats, personal, social).
- `lib/ai_services/`: Everything related to the AI integration and psychological analysis.
- `lib/Authentication/`: User authentication and sign-in flows.
- `lib/services/`: Core application services (PDF generation, reporting, etc.).
- `lib/widgets/`: Reusable, custom-designed UI components.
- `lib/core/`: Application themes, configurations, and core utilities.

## 📄 License

This project is proprietary and not open for public distribution unless explicitly specified. All rights reserved.
