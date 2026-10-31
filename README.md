# AMMA — AI-Enabled Maternal Monitoring Assistant 🤰⚡

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Platform](https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white)](https://developer.android.com)
[![Hardware](https://img.shields.io/badge/Hardware-ESP32--S3-E7352C?logo=espressif&logoColor=white)](https://www.espressif.com)
[![Connectivity](https://img.shields.io/badge/Connectivity-BLE%20%7C%20ThingSpeak%20IoT-00769D)](https://thingspeak.mathworks.com)
[![Tests](https://img.shields.io/badge/Tests-32%20Passing-brightgreen)](test/)
[![Latest Release](https://img.shields.io/github/v/release/OnkarJ09/amma-maternal-assistant?color=02569B&logo=github)](https://github.com/OnkarJ09/amma-maternal-assistant/releases/latest)
[![Download APK](https://img.shields.io/badge/Download-Release_APK-success?logo=android&logoColor=white)](https://github.com/OnkarJ09/amma-maternal-assistant/releases/latest)

> **A non-invasive, continuous fetal movement tracking and maternal telemetry suite.**  
> Designed to pair with a multi-sensor wearable abdominal belt powered by the **ESP32-S3**, AMMA captures objective fetal movement, cancels maternal motion artifacts, and provides expectant mothers and clinicians with date-accurate clinical insights.

---

## 📋 Table of Contents

- [📥 Direct Download (APK)](#-direct-download-apk)
- [Overview & Vision](#-overview--vision)
- [System Architecture](#-system-architecture)
- [Key Features](#-key-features)
- [Hardware & Sensor Mapping](#-hardware--sensor-mapping)
- [Signal Processing & Kick Algorithm](#-signal-processing--kick-algorithm)
- [App Navigation & Screens](#-app-navigation--screens)
- [Getting Started](#-getting-started)
- [Testing & Quality Assurance](#-testing--quality-assurance)
- [Project Structure](#-project-structure)
- [Clinical & Ethical Disclaimer](#-clinical--ethical-disclaimer)

---

## 📥 Direct Download (APK)

Get the latest pre-compiled Android release APK directly from the GitHub Releases page:

[![Download AMMA APK](https://img.shields.io/badge/Download-AMMA_Release_APK-02569B?style=for-the-badge&logo=android&logoColor=white)](https://github.com/OnkarJ09/amma-maternal-assistant/releases/latest)

### Fast Install Steps:
1. Download **`AMMA-release.apk`** from [**Releases**](https://github.com/OnkarJ09/amma-maternal-assistant/releases/latest).
2. On your Android phone, open your **Downloads** or **Files** app and tap `AMMA-release.apk`.
3. If prompted by Android, tap **Settings** and toggle **"Allow from this source"**.
4. Tap **Install** and launch AMMA.

> **System Compatibility**: Android 5.0+ (Lollipop, API level 21 or newer). Compatible with phone architectures `arm64-v8a`, `armeabi-v7a`, and `x86_64`.

---

## 🌟 Overview & Vision

During the third trimester (weeks 28–40), monitoring **fetal movement count (FMC)** is one of the most accessible indicators of fetal health. Traditionally, mothers perform subjective manual counting (e.g., the Cardiff "Count-to-Ten" method), which is prone to maternal distraction, sleep, anxiety, or misinterpretation of maternal body movement.

**AMMA** bridges this gap by combining:
1. An ergonomic, elastic abdominal belt equipped with **dual piezoelectric sensors** and **dual 6-axis IMUs** connected to an ESP32-S3 microcontroller.
2. A companion **Android application** written in Flutter that processes high-frequency telemetry in real time via **Bluetooth Low Energy (BLE)** and historical snapshots via **ThingSpeak IoT Cloud**.
3. **Cardiff-Sadovsky clinical protocols** to compute daily, weekly, and 30-day cumulative movement distributions with strict timestamp accuracy.

---

## 🏗️ System Architecture

```mermaid
flowchart TD
    subgraph Wearable Belt [AMMA Wearable Abdominal Belt]
        PL["Left Piezoelectric (PL)"]
        PR["Right Piezoelectric (PR)"]
        ML["Left IMU (MPU6050 - ML)"]
        MR["Right IMU (MPU6050 - MR)"]
        ESP32["ESP32-S3 Microcontroller (10 Hz Sampling)"]
        PL & PR & ML & MR --> ESP32
    end

    subgraph Connectivity [Data Channels]
        ESP32 -->|Real-Time GATT 10Hz| BLE["Bluetooth Low Energy (BLE)"]
        ESP32 -->|Wi-Fi HTTP REST ~20s| Cloud["ThingSpeak IoT (Channel 3465279)"]
    end

    subgraph AndroidApp [AMMA Flutter Application]
        BLE --> BleService["BleTelemetryService"]
        Cloud --> ThingSpeakService["ThingSpeakService"]
        
        BleService & ThingSpeakService --> DSP["SignalProcessor (Dual-Stage Gating)"]
        DSP --> KickEngine["KickHistoryService (Cardiff-Sadovsky)"]
        
        KickEngine --> UI_Overview["Overview Dashboard"]
        KickEngine --> UI_Trends["Trends & Analytics"]
        DSP --> UI_Sandbox["Telemetry Sandbox"]
        BleService --> UI_Device["Hardware Manager"]
    end
```

---

## 🚀 Key Features

### 1. Dual-Path Hardware Telemetry
* **Direct BLE Streaming (10 Hz)**: Connects directly to the ESP32-S3 belt using custom GATT characteristics (`0000ffe0...`) for ultra-low latency real-time sensor visualization.
* **ThingSpeak Cloud Sync (HTTP REST)**: Automatically pulls historical data feeds and monitors connection latency, stale-data warnings, and offline states.

### 2. Objective Fetal Movement Detection
* **Dual-Stage Gating**: Evaluates bilateral piezoelectric deflections ($\max(PL, PR) \ge \text{threshold}$).
* **Maternal Motion Cancellation**: Uses maternal IMU acceleration variance ($\text{accel} < \text{threshold}$) to reject walking, coughing, laughing, or position changes as false positives.
* **Refractory Cooldown**: Enforces a 1.2-second lockout between detections to prevent multi-counting a single prolonged roll or flutter.

### 3. Date-Accurate Kick History Engine
* Strictly gates readings by ISO-8601 timestamps against `DateTime.now()`:
  * **Today**: Real-time counter resetting at midnight.
  * **Past 7 Days**: Daily historical bins against the Cardiff 10-kick reference mark.
  * **Past 30 Days**: Monthly cumulative activity and daily averages.
* Intelligent **Offline Inactivity Banners** indicating days since the last recorded belt session.

### 4. Maternal Observation Sessions
* Dedicated 1-hour or 2-hour observation mode with live timer, dynamic interactive kick chart, and **CSV export** for sharing with healthcare professionals.

### 5. Telemetry Sandbox & Calibration Studio
* **Independent Dual-Threshold Calibration**: Toggle and adjust the Bilateral Piezo Spike Gate (0–8,000 ADC counts) and Maternal Dynamic Motion Gate (0.05–1.50 m/s²) together or independently.
* **Flexible Sensor Gating Modes**: Disable either threshold completely to inspect isolated sensor sensitivity or evaluate noisy environments.
* **Apply Calibration to App**: One-tap synchronization that instantly broadcasts custom tuned thresholds across Overview (live kick gating & Cardiff count) and Trends (visual threshold overlay). Includes factory reset capability.

### 6. Circadian Maternal Rest & Sleep Health
* **24-Hour Rolling Sleep Cycle**: Tracks maternal rest across a daily 10:00 PM to 10:00 PM next day window, retaining sleep metrics until the next evening's rollover.
* **Clinical Circadian Window Evaluation**:
  * **Night Sleep (10:00 PM – 07:00 AM)**: 40% score weight (target 8h to 9h).
  * **Afternoon Nap (01:00 PM – 03:00 PM)**: 20% score weight (target 1h to 2h).
  * **Circadian Hygiene Restriction**: Penalty applied for naps extending past 3:30 PM to preserve night sleep onset.
* **Telemetry Verification**: Analyzes 3-axis gyroscope tranquil stillness (< 0.08 rad/s) and supine resting posture ($A_z \approx 10.68\,\text{m/s}^2$).
* **Honest Offline Detection**: Intelligently identifies wearable inactivity or stale telemetry (> 4h gap), safely displaying `-- NO DATA` and stale warnings instead of fabricating unrecorded sleep.

---

## 🔌 Hardware & Sensor Mapping

### Pin & Sensor Configuration (ESP32-S3)

| Sensor Label | Component | Pin / Bus | Telemetry Mapping |
|---|---|---|---|
| **PL** | Piezoelectric Disc (Left) | ADC1 / GPIO 4 | ThingSpeak `field1` (Raw ADC 0–4095) |
| **PR** | Piezoelectric Disc (Right) | ADC1 / GPIO 5 | ThingSpeak `field2` (Raw ADC 0–4095) |
| **ML** | 6-Axis IMU (MPU6050 Left) | I2C (0x68) | ThingSpeak `field3` (Magnitude), `field5` (X), `field6` (Y) |
| **MR** | 6-Axis IMU (MPU6050 Right)| I2C (0x69) | ThingSpeak `field4` (Magnitude), `field7` (X), `field8` (Y) |

### BLE GATT Service Specifications

* **Service UUID**: `0000ffe0-0000-1000-8000-00805f9b34fb`
* **Telemetry Characteristic UUID**: `0000ffe1-0000-1000-8000-00805f9b34fb` (Notify)
* **Control Characteristic UUID**: `0000ffe2-0000-1000-8000-00805f9b34fb` (Write)
* **Frame Format**: 20-byte binary payload encoded in little-endian format:
  `[PL: u16] [PR: u16] [ML_Mag: float32] [MR_Mag: float32] [Flags: u8] [Battery: u8] [CRC: u16]`

---

## 🧠 Signal Processing & Kick Algorithm

The kick detection pipeline runs locally on-device:

$$\text{Valid Kick} = \left(\max(PL, PR) \ge \theta_{\text{piezo}}\right) \land \left(\text{IMU}_{\text{maternal}} \le \theta_{\text{motion}}\right) \land (\Delta t \ge 1.2\,\text{s})$$

1. **Baseline Tracking**: A rolling exponential moving average (EMA) removes baseline DC drift from belt tension.
2. **Threshold Crossing**: High-frequency spikes exceeding sensitivity thresholds indicate abdominal wall deflection.
3. **Maternal Artifact Rejection**: High IMU variance on either left or right flank gates out maternal movement artifacts.
4. **Debounce Window**: Fetal movements within 1,200 ms of an initial spike are coalesced into a single event.

---

## 📱 App Navigation & Screens

The app features a bottom navigation bar with 5 primary sections:

1. **Overview (`OverviewScreen`)**:
   * Wearable connection status & channel sync badge.
   * Fetal Movement Activity cards for Today, Past Week, and Past Month.
   * 7-day bar chart with the Cardiff 10-kick reference line.
   * Real-time sensor reading gauges (PL, PR, ML, MR).
2. **Trends (`TrendsScreen`)**:
   * Multi-day trend line charts, time-of-day distribution heatmaps, and Cardiff compliance ratios.
3. **Sandbox (`SandboxScreen`)**:
   * Interactive calibration studio with live threshold sliders, visual trigger alerts, real-time sync status, an event log, and an **"Apply Calibration to App"** button that synchronizes algorithm parameters across all screens.
4. **Device (`DeviceScreen`)**:
   * BLE hardware scanning, RSSI signal meter, GATT service inspection, battery level, and firmware version.
5. **About (`AboutScreen`)**:
   * Clinical Cardiff protocol guide, sensor placement instructions, team credits, and safety disclaimers.

---

## 🛠️ Getting Started

### Prerequisites
* [Flutter SDK](https://flutter.dev) (v3.22.0 or newer recommended)
* [Android SDK](https://developer.android.com/studio) (API 34 / Android 14+ recommended, minSdk 21)
* Android Device or Emulator with Bluetooth / Wi-Fi support

### Installation & Run

1. **Clone the repository:**
   ```bash
   git clone https://github.com/OnkarJ09/amma-maternal-assistant.git
   cd amma-maternal-assistant
   ```

2. **Fetch dependencies:**
   ```bash
   flutter pub get
   ```

3. **Run static analysis:**
   ```bash
   flutter analyze
   ```

4. **Launch the application:**
   ```bash
   # Launch with default public channel (3465279)
   flutter run

   # Or supply a private ThingSpeak Read API Key
   flutter run --dart-define=THINGSPEAK_READ_API_KEY=YOUR_READ_KEY
   ```

5. **Build Release APK:**
   ```bash
   flutter build apk --release
   # Output located at: build/app/outputs/flutter-apk/app-release.apk
   ```

---

## 🧪 Testing & Quality Assurance

AMMA maintains an automated test suite across all architectural layers:

```bash
flutter test
```

### Test Coverage Highlights (32 Passing Tests):
* **`maternal_sleep_service_test.dart`**: Validates 10 PM–10 PM circadian rolling cycles, sleep window weights, supine posture detection, and honest offline/stale telemetry handling.
* **`calibration_flow_test.dart`**: Tests independent threshold disabling/enabling and cross-screen broadcast propagation from Sandbox to Overview.
* **`monitoring_session_test.dart`**: Validates session durations, kick counting intervals, and RFC-4180 CSV export generation.
* **`signal_processor_test.dart`**: Tests dual-sensor threshold gating, IMU artifact cancellation, and refractory cooldown.
* **`thingspeak_service_test.dart`**: Validates JSON feed parsing, network error handling, and field mapping.
* **`ble_service_test.dart`**: Validates 20-byte binary frame GATT encoding/decoding, hardware scanning states, and connection stream lifecycles.
* **`kick_history_service_test.dart`**: Ensures strict calendar timestamp gating (verifying 0 kicks today/week when devices have been offline).
* **`widget_test.dart`**: End-to-end UI rendering, tab navigation, period switching, and scroll interactions.

---

## 📁 Project Structure

```text
├── android/                   # Native Android host project (Kotlin, Gradle DSL)
├── docs/                      # IEEE conference paper, project reports & specifications
│   ├── Amma_IEEE_Conference.pdf
│   ├── AMMA-Mini Project Report.pdf
│   └── PROJECT_UNDERSTANDING.md
├── lib/
│   ├── main.dart              # Application entrypoint & global Material 3 theme
│   ├── models/                # Data models (SensorReading, MonitoringSession)
│   ├── screens/               # 5 Primary app views (Overview, Trends, Sandbox, Device, About)
│   ├── services/              # Core logic (BLE, ThingSpeak, SignalProcessor, KickHistory)
│   └── widgets/               # Reusable UI sheets (BLE scanner, Sync settings, Session dialogs)
├── test/                      # Comprehensive unit and widget tests
├── pubspec.yaml               # Flutter package dependencies and assets
└── README.md                  # Project documentation
```

---

## ⚠️ Clinical & Ethical Disclaimer

> **IMPORTANT MEDICAL NOTICE**  
> AMMA is an engineering research prototype and mobile telemetry platform. It is **not** a certified medical diagnostic device under FDA, CE, or CDSCO regulations.
> 
> * Fetal movement patterns vary significantly between pregnancies.
> * This application is intended to complement, **never replace**, standard clinical antenatal care or maternal perception.
> * If you ever notice a significant reduction or sudden cessation in your baby's movements, **contact your obstetrician, midwife, or maternity emergency triage immediately**, regardless of any reading displayed in the application.
