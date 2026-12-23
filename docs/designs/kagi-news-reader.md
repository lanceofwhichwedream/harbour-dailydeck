# Design Specification: Callback Kagi News Reader (v1)

> **Status:** Revised — Go Backend + Thin Silica QML (Post-Goldfish Review, EGM Lite)  
> **Glossary:** [`docs/glossary.md`](../glossary.md)  
> **Concept Brief:** [`concepts_brief.md`](../../concepts_brief.md)  
> **UI Mockup:** [`docs/mockup.html`](../mockup.html)  
> **Goldfish Review:** [`docs/designs/goldfish_review_report.md`](goldfish_review_report.md)

---

## 1. Goal & Non-Goals

### Goal
Deliver an open-source, native Sailfish OS `.rpm` (`harbour-kaginews`) that lets Commodore Callback 8020 users read [Kagi News](https://news.kagi.com) completely in-app, offline-capable, and one-handed via the physical T9 keypad on a `480×640` (3:4) display—backed by a clean, unit-tested Go engine ready for future sync/export extensions.

### Non-Goals (Deferred to v1.1+)
- Out-of-app export/sync integrations for **Save for Later** (email, Wallabag/Karakeep, Syncthing). *(The Go backend + CLI lay the groundwork so adding `kaginews export` later is trivial.)*
- In-app HTML scraping / Reader Mode for external Source URLs (due to paywalls, Cloudflare challenges, and JS-only news sites).
- Background scheduled pre-fetching timer or push notifications.
- Kagi account login or cross-device preference sync.
- Dedicated `OnThisDay` (`events[]`) feed renderer (filtered out in v1).

---

## 2. Architecture, Target Platform & Packaging

- **Device / OS:** Commodore Callback 8020 (`aarch64`), Sailfish OS 5.3.0.27 (Tammela), `480×640` portrait screen (3:4), physical T9 keypad.
- **Two-layer architecture (open-source friendly, zero JS logic bloat):**
  1. **Go Backend + CLI (`/usr/bin/kaginews`):** Static `aarch64` Go binary (`CGO_ENABLED=0 GOOS=linux GOARCH=arm64`, pure-Go SQLite via `modernc.org/sqlite`). Owns all HTTPS fetching, timeouts, JSON parsing, `onthisday.json` filtering, inline citation cleanup, mixed-type section normalization, SQLite caching, read state, and Save for Later queue.
     - Activated on demand by a **user-level** systemd socket (`127.0.0.1:18021`, **no root required**), exits cleanly after 90 seconds of inactivity (0 MB idle RAM).
     - Stores all user data in `~/.local/share/harbour-kaginews/kaginews.db`.
     - Also usable directly as a CLI (`kaginews daemon`, `kaginews feed [category]`, `kaginews categories`, `kaginews saved`).
  2. **Thin Sailfish Silica QML UI (`/usr/share/harbour-kaginews/qml/`):** Launched via `/usr/bin/sailfish-qml harbour-kaginews` (provided by `libsailfishapp`). Calls `http://127.0.0.1:18021/api/...` and renders pre-cleaned, pre-structured JSON with zero heavy parsing on the QML UI thread. Any tiny glue code in QML stays strictly **Qt 5.6 ES5** (`var` only).
- **Sailjail `.desktop` declaration (required on Sailfish OS 5.3):**
  ```ini
  [Desktop Entry]
  Type=Application
  Name=Kagi News
  Icon=harbour-kaginews
  Exec=sailfish-qml harbour-kaginews

  [X-Sailjail]
  Permissions=Internet
  OrganizationName=org.callback
  ApplicationName=harbour-kaginews
  ```
  `Permissions=Internet` allows QML `XMLHttpRequest` to `127.0.0.1:18021` (and optional `primary_image` loads + `Qt.openUrlExternally`).
- **RPM package:** `harbour-kaginews-1.0.0-1.aarch64.rpm` (`Requires: libsailfishapp`).
- **Installed file paths:**
  - `/usr/bin/kaginews`
  - `/usr/lib/systemd/user/harbour-kaginews.socket`
  - `/usr/lib/systemd/user/harbour-kaginews.service`
  - `/usr/share/harbour-kaginews/qml/harbour-kaginews.qml`
  - `/usr/share/harbour-kaginews/qml/pages/` (`FeedPage.qml`, `StoryPage.qml`, `CategoryPickerPage.qml`, `SavedLinksPage.qml`, `SettingsPage.qml`, `KeyMapPage.qml`)
  - `/usr/share/harbour-kaginews/qml/cover/CoverPage.qml`
  - `/usr/share/applications/harbour-kaginews.desktop`
  - `/usr/share/icons/hicolor/86x86/apps/harbour-kaginews.png` (plus `108x108`, `128x128`)

---

## 3. External Kagi API Contract & Go Local HTTP API

### Upstream Kagi News Endpoints (Fetched by Go Backend)
1. `GET https://news.kagi.com/kite.json` (~198 Categories).
   - Filter out `onthisday.json` (its payload uses `events[]` instead of `clusters[]`).
2. `GET https://news.kagi.com/<url.PathEscape(file)>` (~12 Stories per Category; safely encodes `australia_|_victoria.json`).
- **HTTP client:** 15-second timeout (`http.Client{Timeout: 15 * time.Second}`), context-cancellable.
- **Cache-first & slimmed storage:**
  - Go parses raw Kagi JSON into clean normalized Go structs (dropping unused `domains` favicon data, `secondary_image`, and `articles[].image*`), stores the normalized JSON in SQLite `editions`, and keeps an in-memory map for instant Category switches.
  - Auto-skips upstream fetch if `fetched_at` is under 30 minutes old (`?force=1` bypasses cache).
  - If upstream fetch fails and cached data exists, returns cached Edition with `"offline": true` so QML shows a non-blocking inline banner (`Offline · showing cached edition`).

### Local Loopback API (`http://127.0.0.1:18021`)
- `GET /api/bootstrap` — Returns `active_categories`, `settings`, `saved_count`, and cached/fresh Edition for `last_category_file`.
- `GET /api/feed?file=<file>&force=0|1` — Returns normalized Edition (`category`, `file`, `edition_timestamp`, `fetched_at`, `offline`, `error`, `stories[]` with pre-cleaned summary, ordered `sections[]`, `sources[]`, and `read` boolean).
- `GET /api/catalog?force=0|1` — Returns all ~197 cluster-based Categories + `active` flags/positions.
- `PUT /api/categories` — Replaces ordered `active_categories` (rejects empty list; updates `last_category_file` if removed).
- `POST /api/read` — Body `{ "story_key": "...", "category_file": "...", "read": true|false }`; persists read state.
- `GET /api/saved` / `POST /api/saved` / `DELETE /api/saved?url=...` — Manages the **Save for Later** Reading Queue (`INSERT OR IGNORE` on `url`).
- `PUT /api/settings` — Updates `font_size`, `show_images`, `hide_read`, `last_category_file`.
- `POST /api/cache/clear` — Clears `editions` cache while preserving `active_categories`, `read_stories`, and `saved_links`.

### QML Request Concurrency Safety
- QML tracks a monotonic `requestId` per view and aborts/ignores stale `XMLHttpRequest` responses on rapid `7`/`9` Category switching, with a QML-owned `Timer` + `settled` boolean guard.

---

## 4. Local SQLite Schema (`~/.local/share/harbour-kaginews/kaginews.db`)

Managed exclusively by Go (`modernc.org/sqlite`, WAL mode):

```sql
CREATE TABLE IF NOT EXISTS catalog (
    file TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    sort_index INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS active_categories (
    file TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    position INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS editions (
    file TEXT PRIMARY KEY,
    edition_timestamp INTEGER NOT NULL,
    fetched_at INTEGER NOT NULL,
    normalized_json TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS read_stories (
    story_key TEXT PRIMARY KEY,
    category_file TEXT NOT NULL,
    read_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS saved_links (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    url TEXT NOT NULL UNIQUE,
    title TEXT NOT NULL,
    domain TEXT NOT NULL,
    story_title TEXT NOT NULL,
    saved_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS settings (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
);
```

### Key Data Decisions
- **Stable per-category `story_key`:** `category_file + "::" + strings.ToLower(strings.TrimSpace(title))`. Read state is intentionally **per-category** (`twin_of` stories stay independent across categories) and rows older than 30 days are pruned on daemon startup.
- **Seeded defaults:** First launch seeds both `active_categories` and `catalog` with `World` (`world.json`), `USA` (`usa.json`), `Technology` (`tech.json`), `Science` (`science.json`), `Business` (`business.json`) so Category Picker works even offline before `kite.json` has synced.
- **Default `settings`:** `font_size="medium"`, `show_images="false"`, `hide_read="false"`, `last_category_file="world.json"`.

---

## 5. Story Normalization & Section Mapping (in Go)

### Inline Citation Cleanup
1. Strip raw bracketed citation tags: `\[[a-zA-Z0-9._-]+#\d+\]`.
2. Remove stray spaces before punctuation: `\s+([.,;:?!])` → `$1`.
3. Collapse repeated horizontal spaces (`[ \t]{2,}` → `" "`) while preserving paragraph breaks (`\n\n`).

### Plain-Text Rendering & `primary_image`
- All QML news `Label`/`Text` elements set `textFormat: Text.PlainText`.
- `primary_image` is decoded as `{ url, caption, credit, link } | null`. When `show_images == "true"` and `url != ""`, QML renders `Image { asynchronous: true; sourceSize.width: width; fillMode: Image.PreserveAspectFit }` with compact caption/credit below.

### Ordered Story Sections (Collapsed by Default in QML)
Header + Title + cleaned `short_summary` (+ optional `primary_image`) are always visible at top. Below Summary, Go emits only populated Sections in this deterministic order:

1. **Talking Points** (`talking_points`: `[]string` → bullets)
2. **Perspectives** (`perspectives`: `[{ text, sources }]` → cleaned bullets)
3. **Quote** (`quote` + `quote_author` / `quote_source_domain`)
4. **Timeline** (`timeline`: `[{ date, content }]` → `date — cleaned content`)
5. **Historical Background** (`historical_background`: `string`)
6. **Did You Know** (`did_you_know`: `string`)
7. **Context & Impact** — normalized in Go using a custom `json.RawMessage` helper that accepts `string`, `[]string`, or `null` across:
   - `geopolitical_context`, `economic_implications`, `humanitarian_impact`, `future_outlook`, `business_angle_text`
   - `scientific_significance`, `technical_details`, `business_angle_points`, `industry_impact`
8. **Sources** (`articles`: `[{ title, link, domain, date }]` + `saved` flag; QML initially displays 30 with a keyboard-selectable `"Show all N sources"` row when larger).

---

## 6. UI Layout & State Transitions (`480×640` Portrait)

### 6.1 Focus Management (Silica `PageStack`)
- Single page-level `FocusScope` (`keyRoot`) owns `Keys.onPressed` and sets `event.accepted = true` on handled keys.
- `SilicaListView` / `SilicaFlickable` do not take competing keyboard focus.
- Re-acquire focus on `onStatusChanged: if (status === PageStatus.Active) keyRoot.forceActiveFocus()` and when `PullDownMenu.active` closes.

### 6.2 Feed View (`FeedPage.qml`)
- **Top bar (~44 px):** Single-line Active Category pill strip + right-aligned Edition age (`2h` / `Offline`).
- **Headline list:** Compact rows (~86 px, 5–6 visible), sub-topic tag + source count, 2-line headline, left accent bar on `selectedIndex`, dimmed text on read stories. No full-screen `ViewPlaceholder` overlays.
- **Explicit read behavior & boundaries:**
  - Opening a story does **not** auto-mark it read (`#` and `*` control read state explicitly).
  - With `hide_read` on, `#` removes the row, clamps `selectedIndex`, and shows `"All caught up · press * to show read"` when 0 unread remain.
  - With `hide_read` off and all stories read, `#` shows `"All stories read"` without looping.
- **PullDownMenu (`Options`):** Categories, Saved Links (`N`), Refresh, Settings, Key Map.
- **Bottom hint bar (26 px):** `5/0 Move · 7/9 Cat · 8 Open · # Read+Next · 1 Cats`.

### 6.3 Story Reader (`StoryPage.qml`)
- **Top meta bar (~36 px):** Sub-topic tag, story index (`1 / 12`), source count, Read/Unread badge.
- **Section focus (`focusedSectionIndex`):** Starts at `-1` (Summary); `4`/`6` cycles populated Sections and scrolls them into view (`8`/`OK` toggles expand/collapse; safe no-op when `sections.length === 0`).
- **`#` Read+Next:** Marks current Story read and opens the next unread Story in the Category (wraps once to check earlier unread stories before returning to `FeedPage` if none remain).
- **Expanded Sources focus mode (`focusedSourceIndex`):**
  - Starts at `-1` (Sources header). **D-pad Up/Down** steps `-1` (header), `0..shown-1` (source rows), and `"Show all N"` row.
  - **`8`/`OK` on `-1`:** collapses Sources.
  - **`8`/`OK` on a source row:** toggles **Save / Saved**.
  - **`8`/`OK` on `"Show all N"`:** shows remaining sources.
  - **`2` on a source row:** opens URL in browser (`Qt.openUrlExternally`).
  - **`5`/`0`:** Page Up/Down; **`4`/`6`:** exits Sources mode to prev/next Section.
- **Bottom hint bar (26 px):** `5/0 Page · 4/6 Sect · 8 Toggle · # Read+Next` (switches to `↑↓ Src · 8 Save · 2 Open · 4/6 Exit` inside expanded Sources).

### 6.4 Glance Card (`CoverPage.qml` — `F1` App Switcher)
- Targets the Callback 8020's **3×3 `F1` App Switcher** (~`145×175` px tile, `Back | OK | Options` footer, **no** `CoverActionList` inline buttons).
- Bound to shared root properties on `ApplicationWindow` (`coverCategory`, `coverUnreadCount`, `coverHeadline`, `coverEditionTimestamp`, `coverOffline`) and refreshes relative Edition age whenever `status === Cover.Active`.

### 6.5 Secondary Pages & Keypad Navigation
- **Category Picker (`CategoryPickerPage.qml`):** Search `TextField` (commits via `Qt.inputMethod.commit()`). D-pad Down enters list; D-pad Up from row 0 returns to `TextField`. `8`/`OK` toggles Add/Remove (blocked on last remaining Active Category); `4`/`6` reorders Active Categories.
- **Saved Links (`SavedLinksPage.qml`):** D-pad Up/Down or `5`/`0` selects; `8`/`OK` opens in browser; `#` removes.
- **Settings (`SettingsPage.qml`):** D-pad Up/Down moves between Font Size, Show Images, and Clear Cache; `8`/`OK` cycles/activates.
- **Key Map (`KeyMapPage.qml`):** Scrollable reference sheet.

---

## 7. Context-Smart Keypad Map (v2)

OS-Reserved Keys (`F1`, `C=`, Left Softkey Back) are never intercepted. Numeric keys pass through to T9/multi-tap when a `TextField` has focus.

| Physical Key | Qt Key Constant(s) | Feed View | Story Reader View |
|---|---|---|---|
| **D-pad Up / Down** | `Qt.Key_Up` / `Qt.Key_Down` | Prev / Next headline | Smooth scroll (`±72 px`) — or step Source rows inside expanded Sources |
| **D-pad Left / Right** | `Qt.Key_Left` / `Qt.Key_Right` | Prev / Next Active Category | Prev / Next Story in Category |
| **OK** | `Qt.Key_Return`, `Qt.Key_Enter`, `Qt.Key_Select` | Open focused Story | Toggle focused Section (or toggle Save on focused Source row) |
| **5 / 0** (`▲` / `▼`) | `Qt.Key_5` / `Qt.Key_0` | Prev / Next headline | Page Up / Page Down (`±75%` viewport) |
| **7 / 9** (`◀` / `▶`) | `Qt.Key_7` / `Qt.Key_9` | Prev / Next Active Category | Prev / Next Story in Category |
| **8** (`⊕`) | `Qt.Key_8` | Open focused Story | Toggle focused Section (or toggle Save on focused Source row) |
| **4 / 6** | `Qt.Key_4` / `Qt.Key_6` | *(unassigned)* | Prev / Next populated Section (highlight + scroll; exits Sources mode) |
| **2** | `Qt.Key_2` | *(unassigned)* | Toggle current Story read / unread (stay in Story) |
| **#** | `Qt.Key_NumberSign` | Mark focused Story read & jump to next unread | Mark current Story read & open next unread Story (wraps once; returns to Feed if none left) |
| **\*** | `Qt.Key_Asterisk` | Toggle Unread-only filter | Smart Collapse section → Back to Feed |
| **1** | `Qt.Key_1` | Open Category Picker | Scroll Story Reader to top |
| **3** | `Qt.Key_3` | Force Refresh current Category | Jump to & expand Sources section |

---

## 8. Implementation & Verification Plan

### Automated Checks on Dev VM
1. `go test -v ./...` covering citation cleanup, mixed-type Context & Impact decoding, `primary_image` object parsing, `onthisday.json` filtering, URL path escaping (`australia_|_victoria.json`), SQLite CRUD/seeding/pruning, idempotent `saved_links`, active category removal fallback, and HTTP API handlers (tested against real `world.json` and `tech.json` snapshots).
2. Cross-compile `CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -ldflags="-s -w"` and verify static AArch64 ELF with `file`.
3. Build `harbour-kaginews-1.0.0-1.aarch64.rpm` via `rpmbuild` and inspect with `rpm -qlp`, `rpm -qp --requires`, and `rpm -qp --scripts`.

### On-Device Verification Checklist (Callback 8020)
- Installs cleanly via `devel-su pkcon install-local harbour-kaginews-1.0.0-1.aarch64.rpm`.
- User systemd socket activates `kaginews daemon` on first app open without root and exits after 90s idle.
- Fetches live `world.json` and opens offline on second launch from `~/.local/share/harbour-kaginews/kaginews.db`.
- All keypad bindings work cleanly on the physical Callback 8020 keypad without colliding with `F1`, `C=`, or Back.
- `F1` App Switcher displays the Glance Card cleanly inside the 3×3 tile.
- Category Picker searches, toggles, and reorders across all 197 cluster-based categories; Save for Later persists across restarts.
