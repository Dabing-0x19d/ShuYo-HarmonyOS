# ShuYo for HarmonyOS

> **Course Code**: `1SS1090002` | **Course Name**: 多模态大模型理论与实践 (Theory and Practice of Multimodal Large Models)

[简体中文](README.md) | English

[![Upstream](https://img.shields.io/badge/upstream-shuosc%2FShuYo-1668DC)](https://github.com/shuosc/ShuYo)
[![Version](https://img.shields.io/badge/version-1.1.0%2B29-0D9488)](AppScope/app.json5)
[![HarmonyOS](https://img.shields.io/badge/HarmonyOS-ArkTS%20%2F%20ArkUI-0A59F7)](build-profile.json5.example)
[![License](https://img.shields.io/badge/license-Custom%20(No%20Claude%20Agent)-red)](LICENSE)

A **native HarmonyOS (ArkTS / ArkUI)** all-in-one campus companion app built for Shanghai University (SHUer). It implements the API conventions and campus service workflows of the open-source community project [shuosc/ShuYo](https://github.com/shuosc/ShuYo), deeply adapted to HarmonyOS system capabilities across **Phone, Tablet, and 2-in-1 (PC)** devices.

> **Notice**:
> - This is an unofficial third-party client. Its version and HTTP request headers currently align with upstream `ShuYo v1.1.0+29`.
> - **HTTP Headers & Platform Identifiers**:
>   - The global HTTP `User-Agent` is dynamically retrieved at runtime via `@kit.ArkWeb` (`webview.WebviewController.getDefaultUserAgent()`), falling back to upstream `ClientUserAgent.ios` only if retrieval fails.
>   - Only the system announcements endpoint (`GET /api/v1/announcements`) explicitly sends `platform=ios` because the upstream targeting enum accepts only `android` or `ios`. All other `api.shuyo.work` endpoints (bootstrap, heartbeat, feedback, course review corrections, and device sessions) identify authentically as HarmonyOS (`platform: openharmony`, `deviceLabel: HarmonyDevice`).
> - All campus credentials, SSO cookies, and eportal tokens are stored strictly inside the local HarmonyOS app sandbox and connect directly to official Shanghai University authentication services without any third-party relay.

---

## Key Features

- **Unified SSO & Off-Campus Access**: Supports Shanghai University Unified Authentication (local RSA-1024 password encryption, SMS / WeCom 2FA, and WeCom QR code login), with direct-first networking and automatic WebVPN fallback.
- **Course Schedule & Calendar**: Multi-term undergraduate and graduate timetable sync, custom courses, cloud schedule sharing & friend schedule comparison, standard `.ics` calendar export, and manual academic week calibration.
- **Native HarmonyOS Experience**:
  - Home screen service widgets (`FormKit`: daily schedule & 6×4 weekly grid widgets with customizable backgrounds and tile transparency)
  - Live View and system agent reminders (pre-class alerts, library check-in reminders, and followed announcement notifications)
  - HDS immersive lighting materials (`UIMaterial`, point-light effects) and adaptive layouts across Phone / Tablet / 2-in-1
- **Academic Progress & GPA Ranking**: Curriculum completion tree, in-plan / out-of-plan courses & certificates, historical grades, and college/major rank statistics.
- **Empty Classroom Finder**: Filter available classrooms across Baoshan, Yanchang, and Jiading campuses by building, date, and period with automatic direct/WebVPN switching.
- **Library Seat Reservation**: Integrates both the **There** system (Main Library, 24H Study Space, Yanchang Smart Center, Science & Arts Center) and **Chaoxing** system (Qian Weichang Library, Jiading Joint Library, Yanchang Wenhui Library) for booking, check-in, cancellation, and checkout.
- **Campus Card & OTP Token**: Card balance and status, up to 365 days of transaction history (automatic 90-day chunked fetching), and on-demand Unified Identity OTP codes.
- **Announcements & Official Calendar**: Aggregates 40 official Shanghai University and department notice feeds (with ETag `304` conditional caching and SHA-256 verification), plus current and archived undergraduate academic calendars.
- **Course Reviews & Offline Campus Map**: Connects to the ShuYo course review platform (search, leaderboards, department courses, timetable matching, verified reviews, and corrections); bundles offline vector SVG maps and place search for Baoshan, Yanchang, and Jiading campuses with live GPS positioning.

---

## Build & Run

### Prerequisites

- **DevEco Studio** with **HarmonyOS SDK `26.0.0`** (`modelVersion: 26.0.0`)
- CLI tools `ohpm` and `hvigorw` (bundled with DevEco Studio)

### 1. Create `build-profile.json5` from the Template (Required)

For signing security, the root `build-profile.json5` is excluded by `.gitignore`; only the sanitized template [build-profile.json5.example](build-profile.json5.example) is tracked in Git. **Syncing or building will fail without a root `build-profile.json5`.**

After cloning, copy or rename `build-profile.json5.example` to `build-profile.json5` in the project root:

```powershell
# Windows (PowerShell) — copy (recommended so the template stays untouched)
Copy-Item build-profile.json5.example build-profile.json5

# Or rename directly
Rename-Item build-profile.json5.example build-profile.json5
```

```bash
# macOS / Linux — copy
cp build-profile.json5.example build-profile.json5

# Or rename directly
mv build-profile.json5.example build-profile.json5
```

> To run on a physical HarmonyOS device, open `File -> Project Structure -> Project -> Signing Configs` in DevEco Studio and enable **Automatically generate signature** (saved only into the git-ignored `build-profile.json5`).

### 2. Install Dependencies & Build

**Option A: DevEco Studio (Recommended)**
1. Open the project root directory in DevEco Studio.
2. Wait for project Sync and `ohpm` dependency resolution to finish.
3. Configure automatic signing and click **Run** to deploy to a physical device or emulator.

**Option B: Command Line (Debug HAP)**
```powershell
# Install dependencies
ohpm install

# Build Debug HAP (Windows example; adjust DevEco Studio install path as needed)
& "C:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.bat" assembleHap --mode module -p product=default -p buildMode=debug --no-daemon
```

Build outputs are located under `entry/build/default/outputs/default/`. Prebuilt unsigned packages are published separately on the [Releases](https://github.com/Dabing-0x19d/ShuYo-HarmonyOS/releases) page.

---

## Project Structure

```text
.
├── AppScope/                       # App-level configuration & layered icon assets (app.json5)
├── build-profile.json5.example     # Sanitized root build config template
├── CLAUDE.md                       # Mandatory license stop-notice for Claude AI agents
├── LICENSE                         # Source-Available License (No-Claude-Agent Restriction)
├── entry/
│   └── src/main/
│       ├── cpp/                    # Native NAPI module (libentry.so)
│       ├── ets/
│       │   ├── common/             # Theme, material manager, window state, lunar & term helpers
│       │   ├── components/         # Reusable UI cards, timetable views, banners & settings blocks
│       │   ├── data/               # App store, persistence & demo fixture data
│       │   ├── entryability/       # Main UIAbility
│       │   ├── entryformability/   # FormKit desktop widget FormExtensionAbility
│       │   ├── model/              # Domain data models
│       │   ├── pages/              # Main tabs and secondary navigation destinations
│       │   ├── services/           # Auth, WebVPN, academic, library, reviews, notices & Live View
│       │   ├── sheets/             # Modal bindSheet panels
│       │   └── widget/             # Desktop service widget UI & style models
│       └── resources/
│           ├── base/               # Chinese strings, colors & router/form profiles
│           ├── en_US/              # English string resources
│           └── rawfile/            # Offline vector campus maps, library rules & contributor data
├── hvigor/                         # Hvigor build configuration
└── oh-package.json5                # Package dependencies
```

---

## Privacy & Security

- `.gitignore` excludes root `build-profile.json5`, `material/`, and all signing certificates/keys (`*.p12`, `*.cer`, `*.csr`, `*.p7b`, etc.) by default.
- Campus passwords are encrypted locally via RSA-1024 and sent directly to `newsso.shu.edu.cn`; SSO cookies, WebVPN tokens, and eportal tokens remain strictly in the local app sandbox.
- Only when you actively submit course reviews, share cloud schedules, or send feedback does the app exchange a sanitized student session with `api.shuyo.work`.

---

## Credits, Co-Contributors & License

- **Co-Contributors**: [Dabing-0x19d](https://github.com/Dabing-0x19d) & [Gemini](https://github.com/gemini-code-assist)
- **Acknowledgements**:
  - API conventions and service design reference the Shanghai University Open Source Community project [shuosc/ShuYo](https://github.com/shuosc/ShuYo).
  - Offline vector campus maps and POI data originate from [northleftt/SHUMap](https://github.com/northleftt/SHUMap).
- **License**: Governed by the custom [LICENSE](LICENSE) (*ShuYo for HarmonyOS Source-Available License*), which **strictly prohibits Anthropic, Claude, Claude Code, Claude Desktop, Claude API, and any Claude-powered AI agent or workflow from reading, parsing, modifying, training on, or using this repository** (see also [CLAUDE.md](CLAUDE.md)).
