<div align="center">

<img src="src/main/resources/chupa/web/assets/logo.png" alt="CHUPA logo" width="110">

# CHUPA

### Campus Hub for Uncrowded Places & Availability

**A full-stack Java desktop app that helps UBC students find the right place to study, and the right place to eat afterwards.**

![Java](https://img.shields.io/badge/Java-21-orange?logo=openjdk&logoColor=white)
![Gradle](https://img.shields.io/badge/build-Gradle-02303A?logo=gradle&logoColor=white)
![JavaFX](https://img.shields.io/badge/UI-Swing%20%2B%20JavaFX%20WebView-blue)
![Tests](https://img.shields.io/badge/tests-130%20JUnit%205-brightgreen)
![Dependencies](https://img.shields.io/badge/runtime%20deps-Jackson%20%2B%20JavaFX-lightgrey)

*CPEN 221 · Group 24 · University of British Columbia · Fall 2026*

> **Mission:** No one should lose study time looking for a place to study.

</div>

---

## Table of contents

1. [What is CHUPA?](#what-is-chupa)
2. [Feature tour](#feature-tour)
3. [The algorithms](#the-algorithms)
4. [Architecture](#architecture)
5. [Engineering decisions worth calling out](#engineering-decisions-worth-calling-out)
6. [The dataset](#the-dataset)
7. [Testing and quality](#testing-and-quality)
8. [Running it](#running-it)
9. [Packaging a standalone Windows app](#packaging-a-standalone-windows-app)
10. [Project structure](#project-structure)
11. [How the project evolved](#how-the-project-evolved)
12. [The team](#the-team)
13. [Honest limitations](#honest-limitations)
14. [Documentation index](#documentation-index)

---

## What is CHUPA?

Every UBC student knows the routine: walk to a library, find it packed, walk to another one, repeat. CHUPA replaces that guesswork with data.

CHUPA is a **client-server Java application**. A custom Java HTTP server owns the data, the crowd model and the recommendation engine. A native desktop window renders a polished HTML/CSS interface on top of it. Students can:

- **Browse and search** a catalog of **77 real UBC study spaces** (libraries, academic lounges, residence commons, engineering spaces, student unions, cafés) with filters for study style, noise, and charging outlets.
- **Answer 10 questions** and get a **ranked shortlist** produced by a weighted, multi-criteria recommendation engine.
- **See estimated busyness** for any space at any hour, built from community crowd reports that decay over time.
- **See how far away everything is**, from a landmark they pick or from their actual device location.
- **Find food and coffee**: 66 campus eateries across five areas, with nearby-food links on every study space.
- **Contribute**: report how crowded a place is, rate spaces, and add photos.

CHUPA is deliberately honest about what it does and does not know. It is **not** a live seat counter, and the interface says so everywhere it matters (more on that in [Engineering decisions](#engineering-decisions-worth-calling-out)).

---

## Feature tour

### Home
A full-viewport hero with a "lamp" that fades between two photographs over ~1.55 s when you press **Switch the light**, a live indicator that the Java backend is connected, and entry points into Explore, Find My Spot and Food & Coffee.

### Explore (the campus guide)
- Instant search across names, buildings, features and food types (debounced at 90 ms so typing stays smooth in a WebView).
- Filters: **individual study**, **group study**, **charging outlets**, **noise level**. When several are on, a space must satisfy all of them.
- A **time-of-day slider (7 AM – 11 PM)** and a **finals-season switch** that drive the server-side crowd model.
- Sort by quietest, least busy predicted, or A to Z.
- Two catalogs in one place: **Study spots** (the vetted 77) and a wider **Campus directory** of research candidates, clearly labelled as *not* confirmed study spaces.
- Cards show distance, estimated crowd, photo and key facts. A details drawer adds weekly hours, an hour-by-hour busyness chart, ratings, nearby food, vending notes, a Google Maps link, and metadata-confidence labels.

### Find My Spot (personalised matching)
A three-step, ten-question flow covering faculty, year, residence, solo vs. group, noise tolerance, outlet need, crowd preference, time of day, session length and number-one priority. Results are ranked by the Java engine, show **why** each spot matched, and reveal ranks 11 to 20 on demand.

### Food & Coffee
66 listings (14 study cafés plus 52 vendors, dining rooms and restaurants) filterable by **Central / North / East / West / Wesbrook Village**, with distance from you, details panels and Google Maps links. A "suggest a vending machine" box saves locally for the team to verify.

### Distance from you
Straight-line (Haversine) distance on every card, from a landmark you choose in an **"I'm near"** selector or from **Use my location**, which does a privacy-preserving handoff (see below).

### Community features
Anonymous 1 to 5 star ratings, crowd reports (low / medium / high), and multi-photo upload per location.

### Three ways to run it
| Mode | What you get |
| --- | --- |
| **Desktop (default)** | Native Swing window with an embedded JavaFX WebView. No browser. |
| **Classic Swing** | The original, fully native "cinematic" Swing UI with its own campus guide and 10-question flow. |
| **Browser** | The same UI served at `http://localhost:8080/`. |

---

## The algorithms

All of the "smart" behaviour lives in the Java `processing` package, is pure and stateless where possible, and is covered by dedicated tests.

### 1. Multi-criteria recommendation engine
`RecommendationEngine` ranks spaces in **O(n) scoring + O(n log n) sorting**:

1. **Eliminate** spaces that miss a *required* amenity or fall outside an optional radius. Hard constraints are never traded off against score.
2. **Score** each survivor from 0 to 100 on four criteria:
   - **Quietness (Q):** `QUIET = 100`, `MODERATE = 50`, `LIVELY = 0`
   - **Occupancy (O):** `(3 − v) / 2 × 100`, where `v` is the time-weighted crowd estimate
   - **Distance (D):** `100 × (1 − d / range)`, clamped, with `d` from Haversine
   - **Amenities (A):** share of the *preferred* amenities provided
3. **Combine:** `S = wQ·Q + wO·O + wD·D + wA·A` (default weights **30 / 30 / 20 / 20**, normalised so they always sum to 1 and user-adjustable).
4. **Sort** by score, with deterministic tie-breaking by name, then id.

Missing data never produces a misleading extreme. An unknown noise level or unknown occupancy scores a **neutral 50** and attaches a human-readable note to the result. If the request has no origin, the distance weight is **redistributed** across the other criteria instead of silently scoring everything zero.

### 2. Time-decayed occupancy estimation
`OccupancyEstimator` turns raw community reports into a crowd estimate. A report of age *t* minutes gets weight

```
w = exp(−λ·t),   λ = ln(2) / 30
```

so every report **loses half its influence every 30 minutes**, and reports older than **120 minutes** are ignored entirely. With LOW = 1, MODERATE = 2, HIGH = 3:

```
O = Σ(wᵢ · oᵢ) / Σ(wᵢ)          →  < 5/3 LOW · < 7/3 MODERATE · else HIGH
```

If no report is fresh enough, the answer is an explicit **"unavailable"**, never a guess, and the engine falls back to the dataset's recorded crowding label. Reports timestamped more than five minutes in the future are discarded as clock errors.

### 3. Haversine geographic distance
`GeoUtils` computes great-circle distance (`d = 2R·asin(√a)`, R = 6,371,000 m) with strict coordinate validation (NaN and out-of-range inputs are rejected) and a floating-point guard before `asin`. It is documented everywhere as straight-line distance, not a walking route.

### 4. Evidence-aware "fit index" for the web UI
On top of the raw engine score (still exposed as `engineScore`), `RecommendationFitScorer` produces a **stricter comparative fit index** for the match screen. The engine contributes 51% of it. The remainder reflects requested noise vs. recorded noise, whether the space is open at your chosen time for your session length, faculty relevance, **data confidence** (sourced > estimated), your stated #1 priority, and small observable conveniences. The result is **capped at 96.5** because the catalog contains estimates and unverified access, and the UI explains that a "90% fit" is *not* a 90% chance of finding a seat. Ties stay ties; no fake differences are injected.

---

## Architecture

```mermaid
flowchart LR
  subgraph Client["Desktop client"]
    UI["HTML/CSS/JS UI<br/>(JavaFX WebView in a Swing JFrame)"]
    SW["Classic Swing UI<br/>(ChupaSwingView + panels)"]
    CT["StudySpotController"]
    AC["StudySpotApiClient"]
    SW --> CT --> AC
  end

  subgraph Server["Java HTTP server (com.sun.net.httpserver)"]
    SS["StudySpotServer<br/>/api/spaces …"]
    WX["WebExperienceApi<br/>/api/catalog, /api/web/…"]
    RE["RecommendationEngine<br/>+ FitScorer"]
    OS["OccupancyService<br/>+ OccupancyEstimator"]
  end

  subgraph Data["Model & persistence"]
    SR["StudySpotRepository<br/>(immutable catalog)"]
    OR["OccupancyRepository<br/>(thread-safe, crash-safe)"]
    J1[("study_spaces.json")]
    J2[("occupancy_reports.json")]
    J3[("ratings · photos")]
  end

  UI -- "HTTP / JSON" --> WX
  AC -- "HTTP / JSON" --> SS
  SS --> RE & OS
  WX --> RE & OS
  RE --> SR
  OS --> OR
  SR --> J1
  OR --> J2
  WX --> J3
```

The project follows **MVC with a real client/server split**:

| Layer | Package | Responsibility |
| --- | --- | --- |
| **Model** | `ca.ubc.chupa.model` | Immutable, self-validating domain objects (`StudySpot`, `DailyHours`, `OccupancyReport`), search (`SearchCriteria`, `StudySpotFilter`), and the two repositories. |
| **Processing** | `ca.ubc.chupa.processing` | Recommendation engine, occupancy estimator, Haversine, weights, amenities. No UI or HTTP dependencies. |
| **Server** | `ca.ubc.chupa.server` | `StudySpotServer` (the original contract), `WebExperienceApi` (browser/desktop adapter), `RecommendationFitScorer`, entry points. |
| **Controller** | `ca.ubc.chupa.controller` | `StudySpotController` and `StudySpotApiClient` (HTTP client that maps JSON back into model objects and distinguishes "not found" from "can't connect"). |
| **View** | `ca.ubc.chupa.view` | Swing view, Discovery home, Campus Guide, Focus flow, theming, photo catalog. |
| **App** | `ca.ubc.chupa.app` | Launchers: desktop, classic, legacy, preview, and the one-click packaged launcher. |

### API surface

| Endpoint | Purpose |
| --- | --- |
| `GET /api/spaces` | The full study-space catalog |
| `GET /api/spaces/{id}` | One space (`404` if unknown) |
| `GET /api/spaces/recommendations` | Ranked recommendations from the engine |
| `GET` / `POST /api/spaces/{id}/occupancy` | Read the crowd estimate / submit a report (validated) |
| `GET /api/catalog` | Enriched catalog (categories, audiences, features, nearby food, confidence) |
| `GET /api/web/recommendations` | Engine + fit-index ranking for the Find My Spot flow |
| `GET /api/web/busyness` | Time-of-day / finals-season crowd model |
| `GET` / `POST /api/web/ratings` | Anonymous community ratings |
| `GET` / `POST /api/web/photos`, `GET /api/web/photo/{file}` | Photo upload and cached serving |
| `POST /api/web/location/start` · `GET …/status` · `POST …/submit` | One-time-token device-location handoff |

---

## Engineering decisions worth calling out

**Validation at the boundary.** `StudySpot` and `OccupancyReport` enforce their invariants in the constructor (non-blank ids, a complete seven-day schedule, coordinates in range, valid enums), so an invalid object cannot exist anywhere downstream.

**Fail loudly on a broken file, tolerate a broken record.** A missing or unparseable catalog stops the server with a clear error. A single bad or duplicate record is skipped and reported via `getWarnings()`, so one typo can't take the whole app down. A test requires **zero** warnings on the shipped dataset.

**Concurrency without locks on the read path.** The catalog is immutable after load. The occupancy store publishes an **immutable snapshot through a `volatile` field**, so request threads never block and never see half-updated state. Writes are `synchronized`, so simultaneous submissions are serialised and none is lost. A test fires **16 threads × 10 submissions** and verifies every one is retained and persisted.

**Crash-safe persistence.** A report is written to disk **before** it becomes visible in memory, using a temp file moved into place atomically. If the write fails, the submission is rejected and memory is unchanged, so memory and disk never disagree. Reports older than 24 hours are pruned.

**Privacy-preserving device location.** An embedded WebView can't reliably use `navigator.geolocation`, so "Use my location" mints a **one-time token** on the local server and opens the system browser to a localhost page that asks for permission. Coordinates return to the server **in RAM only**, expire after **5 minutes**, and are **never written to disk**.

**Honest about uncertainty.** Hours are "typical, not holiday-aware". Crowd meters are "server-generated estimates, not Google Maps or live seat counts". Residence and faculty matches are "relevance hints, not building-access permissions". Every catalog record carries a **confidence** label (`SOURCED`, `SOURCED_BASE`, `ESTIMATED`) and a **coordinate-status** label, and those labels feed back into ranking. No prices, hours, ratings or photos were invented for food listings.

**Performance work for an embedded browser.** Images are cached static assets (not ~1.7 MB of Base64 in JS), scroll-wheel interception was removed in favour of native scrolling, blur effects on scrolling overlays were dropped, search rendering is debounced, hidden pages aren't redrawn on crowd updates, photos are recompressed to ≤ 920 px, and served with 7-day cache headers.

**One-click distribution.** `ChupaLauncher` starts the backend and the window **in one process**, scans ports **8080 to 8099** for a free one, takes an **OS file lock** so a second copy can't corrupt the data folder, and seeds per-user data on first run. Closing the window shuts everything down.

---

## The dataset

`data/study_spaces.json` holds **77 hand-curated records**, grown from an original 16 seed spaces (`study_spaces.base.json`, never edited) by a reproducible Python pipeline.

| Category | Count |
| --- | ---: |
| Academic lounges | 31 |
| Cafés | 14 |
| Libraries | 13 |
| Residence commons | 8 |
| Engineering spaces | 6 |
| Student union | 2 |
| Learning commons | 2 |
| Archive | 1 |

Each record carries: id, name, building and building code, individual/group suitability, outlets, noise level, recorded crowding, a **full seven-day schedule**, accessibility, coordinates (with status), category, access policy, audience (faculty relevance), feature tags, on-site and nearby food (with walk times), and a confidence label.

**Tooling (`tools/`)**

| Script | What it does |
| --- | --- |
| `build_dataset.py` | Merges the 16 base records with the v2 overlay and 61 additional spots, validating every record against the same rules as the Java loader so nothing is silently skipped. |
| `enrich_from_google.py` | Optional, one-time enrichment (coordinates, rating snapshots) from Google Places, cached to disk so the demo never needs the network. |
| `bulk_upload_photos.py` | Bulk-uploads photos to the running server against a manifest of location ids. |
| `install_collected_photos.py` | Matches collected photos to catalog ids and registers them. |

Distance anchors come from the public-domain [UBCGeodata / ubcv-locations](https://github.com/UBCGeodata/ubcv-locations) building main-entrance dataset, supplemented with approximate coordinates for newer facilities.

---

## Testing and quality

**130 JUnit 5 tests** across **18 test files (~2,000 lines)**, organised to mirror the production packages.

| Area | What's checked |
| --- | --- |
| **Model & loading** | Opening-hour validation, valid/invalid records, duplicates, persistence round-trips, warnings |
| **Search & filters** | Case-insensitive queries, combined filters, blank queries, invalid criteria, result ordering |
| **Processing** | Required vs. preferred amenities, ranking order, score arithmetic, missing data, Haversine against known distances, decay curve, freshness window |
| **Concurrency** | 16 threads × 10 simultaneous submissions, all retained and persisted |
| **HTTP / API** | Catalog and by-id retrieval, recommendations, occupancy endpoints, `400/404/405` handling, malformed input |
| **Web adapter** | Enriched catalog, ratings, photos, ranking responses |
| **Swing view** | Result display, empty-result and unknown-crowding messages, headless presentation logic |

```bash
./gradlew clean test          # macOS / Linux
.\gradlew.bat clean test      # Windows
```

Tests live in a root-level `test/java` folder, wired up in `build.gradle`. See [`docs/QUALITY_CHECKS.md`](docs/QUALITY_CHECKS.md) for what was verified at each release and, just as importantly, what was **not**.

---

## Running it

**Requirements:** JDK 21+ and internet access on first run (Gradle, Jackson and JavaFX are downloaded automatically). No database and no Docker.

```bash
git clone https://github.com/<your-username>/chupa.git
cd chupa
```

**Everything in one process (recommended)**

```bash
./gradlew runApp            # macOS / Linux
.\gradlew.bat runApp        # Windows
```

**Server and desktop window separately** (two terminals)

```bash
./gradlew runServer         # backend on http://localhost:8080
./gradlew runDesktop        # native window with the embedded UI
```

**Browser instead of a desktop window**

```bash
./gradlew runWeb            # opens http://localhost:8080/
```

**Other entry points**

```bash
./gradlew runClassicDesktop     # the original fully-native Swing UI
./gradlew runLegacyDashboard    # earlier native-controls prototype
```

Windows users can also double-click the `START_CHUPA_*.bat` files; macOS/Linux have `START_CHUPA_MAC_LINUX.sh` and `START_CHUPA_WEB_MAC_LINUX.sh`. Only one backend can use port 8080 at a time.

> Run from the project root so `data/study_spaces.json` resolves correctly.

---

## Packaging a standalone Windows app

```bash
gradlew runApp                # server + window in one process (what the .exe does)
gradlew packageApp            # build/jpackage/app/CHUPA/CHUPA.exe
gradlew zipApp                # build/distributions/CHUPA-portable.zip
gradlew packageInstaller      # CHUPA-1.0.0.exe Setup (needs WiX Toolset 3.x)
```

`jpackage` bundles its own Java runtime, so end users **don't need Java installed**. `BUILD_EXE_WINDOWS.bat` wraps this for a double-click build, and a **GitHub Actions workflow** (`.github/workflows/build-windows.yml`) builds the portable app and installer on a Windows runner, so nobody needs a Windows machine with a JDK. Run it from the **Actions** tab and download the `CHUPA-windows` artifact.

---

## Project structure

```
.
├── src/main/java/ca/ubc/chupa/
│   ├── model/         domain objects, validation, search/filter, repositories
│   ├── processing/    recommendation engine, occupancy estimator, Haversine
│   ├── server/        HTTP server, web adapter, fit scorer, entry points
│   ├── controller/    controller + HTTP API client
│   ├── view/          Swing UI: discovery home, campus guide, focus flow
│   └── app/           launchers (desktop, classic, packaged one-click)
├── src/main/resources/chupa/
│   ├── web/index.html the HTML/CSS/JS interface
│   └── branding/      logo and pin
├── data/              77-record catalog, base seed records, verification checklist
├── test/java/…        130 JUnit 5 tests, mirroring the main packages
├── tools/             Python dataset builder, enrichment, photo importers
├── packaging/         Windows icon for jpackage
├── docs/              milestones, design notes, data docs, changelog
└── .github/workflows/ Windows build pipeline
```

About **7,500 lines of production Java** (45 files), **~2,000 lines of tests**, and a 630-line single-file web UI.

---

## How the project evolved

CHUPA was built over several milestones and many design iterations. The paper trail is in [`docs/`](docs/).

| Phase | What happened |
| --- | --- |
| **Milestone 1 to 2** | Defined an MVP with 34 numbered, testable requirements (R01 to R34), an MVC + client/server architecture, and compiling Java stubs. See [`docs/milestones/`](docs/milestones/). |
| **Milestone 3** | After feedback that a plain directory was too simple, the team **expanded scope** into recommendations, community occupancy estimation, Haversine distance, concurrent persistent storage, validation and API design, and defined component ownership, timeline and verification plan. |
| **Implementation** | Built the server, repositories, engine, estimator, search/filter and Swing client against agreed interfaces, with tests alongside. |
| **Dataset growth** | 16 seed spaces → **77** records via a validated build pipeline, then enrichment with categories, audiences, features, confidence and nearby food. |
| **UI redesign** | Replaced the first Swing dashboard with a designer-quality HTML/CSS interface rendered inside a native window, keeping the original Swing app intact as an alternative. |
| **Photos** | Imported team-collected photos for 74 of 77 spaces, added multi-photo upload, a bulk importer, and honest "photo not added yet" placeholders instead of fake images. |
| **Ranking refinement** | Added the evidence-aware fit index and a 10 / 20 progressive reveal. |
| **Distance + dining** | Added Haversine distances everywhere, landmark and device-location origins, and 52 new food listings across five campus areas. |
| **Distribution** | `jpackage`-based standalone app, single-instance locking, port scanning, and CI that builds the Windows installer. |

Per-release notes are in [`docs/changelog/`](docs/changelog/).

---

## The team

CHUPA was built by **CPEN 221 Group 24**:

| Member | Role | Contribution |
| --- | --- | --- |
| **Angad Sidhu** | Project management & integration | Milestone planning, schedules, requirements scoping, component integration, final verification and demo preparation |
| **Yash Dumra** | Frontend design & integration | The home screen, navigation, Explore, cards, filters, detail views, visual assets and the 10-question Find My Spot flow; connecting the UI to the server and recommendation API |
| **Mason Choe** | Search & filtering | `SearchCriteria` and `StudySpotFilter`: case-insensitive search, combined filters, and their tests |
| **Jack Sun** | Backend & HTTP | The HTTP server and API client, request handling, JSON responses, input validation, recommendation and occupancy endpoints, and API tests |
| **Yash Kulkarni** | Data models & recommendations | Domain models, JSON dataset and loader, occupancy estimation, Haversine, the weighted recommendation engine, and their tests |

The team coordinated through feature branches, peer review before merge, and a project-manager final check. See [`docs/milestones/milestone3_project_management.md`](docs/milestones/milestone3_project_management.md).

---

## Honest limitations

CHUPA is a course project, and it says so.

- **Not an official UBC service.** Hours, amenities, access rules and crowding may be approximate or out of date. Verify with UBC before travelling.
- **Crowding is modelled, not measured.** It comes from community reports plus a time-of-day curve. There are no sensors, and it is not a Google Maps feed.
- **Distances are straight-line.** They are not walking routes.
- **Some quiz answers don't change ranking** (such as atmosphere or familiarity) because the dataset can't evaluate them reliably yet.
- **Ratings and photo upload are anonymous and unmoderated**, intended for a local demo. Don't expose the server publicly without authentication and abuse controls.
- **Opening hours ignore holidays and exam-period changes.**
- **JavaFX WebView smoothness varies by hardware** and needs real-device validation.

### A note on photos
The original project shipped campus, residence and food photos collected from team research. Their **reuse rights were never confirmed**, so they are **not included in this public repository**, and the app falls back to its "photo not added yet" placeholders. Six Wikimedia Commons reference images are linked remotely (not bundled), each credited in [`docs/data-and-photos/PHOTO_CREDITS.md`](docs/data-and-photos/PHOTO_CREDITS.md). To restore photos locally, use `tools/bulk_upload_photos.py` or the in-app uploader with images you have permission to use.

---

## Documentation index

| Document | Contents |
| --- | --- |
| [`docs/milestones/`](docs/milestones/) | Milestone 2 requirements and architecture; Milestone 3 project management and complexity scope |
| [`docs/data-and-photos/data_management.md`](docs/data-and-photos/data_management.md) | Data layer design, algorithms and concurrency, in depth |
| [`docs/WEB_INTEGRATION_README.md`](docs/WEB_INTEGRATION_README.md) | How each UI feature maps to a Java service |
| [`docs/desktop_start_here.md`](docs/desktop_start_here.md) | Desktop launch guide |
| [`docs/INSTALLER_README.md`](docs/INSTALLER_README.md) | Standalone app and installer |
| [`docs/QUALITY_CHECKS.md`](docs/QUALITY_CHECKS.md) | What was and wasn't verified |
| [`docs/changelog/`](docs/changelog/) | UI refinements, ranking/photo updates, distance and dining additions |

---

<div align="center">

**CHUPA** · *Less searching. More studying. Made for UBC.*

</div>
