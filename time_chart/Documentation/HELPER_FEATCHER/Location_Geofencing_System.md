# 🗺️ Unified Live Location & Geofencing System Specification

A complete engineering and functional guide for the **High-Accuracy GPS (5m–50m), Address Search, Geofencing, and Map Navigation Engine** across Time Chart's Personal modules.

---

## 🧭 1. Overview & Architectural Goals

In Time Chart, productivity and life management are context-aware. Physical presence matters for accountability—whether attending a gym session, arriving at an office meeting, conquering a mountain on a bucket list, or relocating for a life goal.

The location engine provides:
1. **5m–50m Precision Geofencing**: Configurable arrival radius tailored to specific desks, buildings, campuses, or cities.
2. **High-Accuracy Device GPS**: Native dual-frequency GNSS/GPS locking with battery-optimized request lifecycle.
3. **Smart Address Autocomplete & Reverse Geocoding**: Converts raw coordinates into human-readable street names and landmarks.
4. **1-Tap Navigation**: Deep links directly to Google Maps / Apple Maps for turn-by-turn routing.
5. **Zero Breaking Schema**: Persisted seamlessly in existing JSON structures (`aboutTask.location`, `details.location`, `description.location`) without requiring table migrations.

---

## 🎯 2. Geofence Precision Tiers (5m to 50m)

| Tier | Radius (Meters) | Recommended Use Cases | Accuracy Behavior |
| :--- | :--- | :--- | :--- |
| **🎯 Ultra-Tight Spot** | **5m – 15m** | Specific desk, library table, classroom, gym equipment zone, laboratory. | Highest GPS precision (`LocationAccuracy.high`). Detects exact physical footprint. |
| **🏢 Standard Venue** | **20m – 35m** | Gym, office building, coffee shop, restaurant, retail store. | **Recommended Default (30m)**. Avoids urban multipath bounce while guaranteeing 100% arrival capture. |
| **🏟️ Large Complex** | **40m – 50m** | University campus, sports stadium, airport terminal, shopping mall. | Encompasses broad property boundary. |
| **🌍 Regional / City** | **100m – 10 km** | Bucket list destinations (e.g. Mount Fuji, Eiffel Tower), Long goal relocation cities. | High-level coordinate boundary for travel proximity radar. |

---

## 📐 3. Mathematical Geofencing & Distance Engine

Geofence detection uses the **Haversine formula** implemented natively via `Geolocator.distanceBetween`:

$$\Delta \sigma = 2 \arcsin \left( \sqrt{\sin^2\left(\frac{\Delta \phi}{2}\right) + \cos(\phi_1)\cos(\phi_2)\sin^2\left(\frac{\Delta \lambda}{2}\right)} \right)$$

$$d = R \cdot \Delta \sigma$$

Where:
- $\phi_1, \phi_2$: Latitudes of user and destination in radians.
- $\Delta \lambda$: Longitude difference in radians.
- $R$: Earth radius ($\approx 6,371,000$ meters).

### Arrival Condition:
$$\text{Is Arrived} = d \le \text{radiusMeters}$$

---

## 💾 4. Data Model Specification (`TaskLocationModel`)

Location data is structured uniformly across all personal modules:

```json
{
  "name": "Equinox Hudson Yards",
  "address": "35 Hudson Yards, New York, NY 10001",
  "latitude": 40.7538,
  "longitude": -74.0022,
  "radius_meters": 30.0,
  "city": "New York",
  "country": "United States"
}
```

### Dart Model Implementation:
Located at `lib/features/personal/shared_widgets/location/task_location_model.dart`:
- `name` (String): Display title or venue label.
- `address` (String?): Full street address.
- `latitude` (double): Decimal coordinate.
- `longitude` (double): Decimal coordinate.
- `radiusMeters` (double): Geofence boundary (5.0 to 50.0).
- `city` (String?): Locality name.
- `country` (String?): Country name.

---

## 🧩 5. Module-by-Module Integration

### 📅 A. Day Tasks (`day_tasks`)
- **Attached to**: `DayTaskModel.aboutTask.location`
- **Creation UI**: [add_edit_day_task_screen.dart](file:///d:/flutter_projects/time_chart/lib/features/personal/task_model/day_tasks/screens/add_edit_day_task_screen.dart) includes a dedicated **Venue & Geofence (5m–50m)** card with 1-tap picker.
- **Card Display**: [day_task_card.dart](file:///d:/flutter_projects/time_chart/lib/features/personal/task_model/day_tasks/widgets/day_task_card.dart) shows `📍 Venue Name (30m)` chip.
- **Action**: Tapping the chip launches turn-by-turn navigation in Google / Apple Maps.
- **Arrival Trigger**: During task schedule window, geofence arrival prompts check-in or starts focus timer.

### 🗓️ B. Week Tasks (`week_task`)
- **Attached to**: `WeekTaskModel.aboutTask.location`
- **Route Planning**: Connects scheduled meetings and venue stops chronologically across the 7-day sprint.
- **Venue Tagging**: Associates weekly commitments with client locations, satellite offices, or study halls.

### 🪣 C. Bucket List (`bucket_model`)
- **Attached to**: `BucketModel.details.location`
- **World Dream Pinning**: Pins global travel aspirations (e.g., *"Scuba diving in Great Barrier Reef"*, *"Northern Lights in Tromsø"*).
- **Proximity Radar**: Detects when the user is within range of a bucket list destination during transit.

### 🎯 D. Long Goals (`long_goal`)
- **Attached to**: `LongGoalModel.description.location`
- **Geographic Anchoring**: Anchors multi-year visions to target cities or relocation hubs (e.g., *"Open European branch in Zurich"*).
- **Milestone Mapping**: Tracks multi-year progress across geographical life chapters.

---

## ⚡ 6. Battery Conservation Strategy

To ensure zero unnecessary battery drain:
1. **No 24/7 background GPS polling**: High-power GPS (`LocationAccuracy.high`) is strictly requested **on-demand** when the user opens the location picker or verifies arrival during an active scheduled task window.
2. **OS Geofencing / Significant Motion**: Uses platform-native geofencing APIs where available to minimize CPU wakeups.
3. **Cached Placemarks**: Geocoding results are cached in-memory during search sessions.
