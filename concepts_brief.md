# Concepts Brief — Callback Kagi News (v1)

> Structured following the [Elephant-Goldfish Model (EGM)](https://egm.dev/) Lite workflow. See [`docs/glossary.md`](docs/glossary.md) for defined terms.

## 1. Goal

Build a fast, lightweight, keypad-first native Sailfish OS reader (`.rpm`) for [Kagi News](https://news.kagi.com) tailored to the Commodore Callback 8020 (`480×640` screen, physical T9 keypad), enabling completely in-app, offline-capable daily news reading with zero browser bloat.

## 2. Target Environment & Constraints

- **Device / OS:** Commodore Callback 8020 running Sailfish OS 5.3.0.27 (`aarch64`), `480×640` portrait display (3:4 aspect ratio).
- **Available runtime:** `/usr/bin/sailfish-qml` (`libsailfishapp`), Qt 5.6 / Sailfish Silica, QtQuick `LocalStorage` (SQLite). No `python3` or `sqlite3` CLI preinstalled.
- **Architecture:** Static `aarch64` Go backend (`modernc.org/sqlite`, zero CGO) activated on demand via a **user-level** systemd socket (`127.0.0.1:18021`, no root required, exits when idle) + thin Sailfish Silica QML UI (`harbour-kaginews-1.0.0-1.aarch64.rpm`). Bonus `kaginews` CLI included in the same binary.
- **Data source:** Public, auth-free JSON endpoints at `https://news.kagi.com/kite.json` (198 Categories) and `https://news.kagi.com/<file>` (~12 Stories per Category).
- **Small-screen lessons (from `harbour-t9words`):**
  - Never use full-screen `ViewPlaceholder` overlays that collide with headers on `480×640`.
  - Keep headers compact (avoid oversized top padding) and reserve a 1-line bottom key hint bar.
  - Strip or cleanly format raw inline citation tags (e.g. `[bbc.co.uk#1]`) in Kagi prose.

## 3. Agreed v1 Feature Scope

1. **Configurable Category Picker:** Loads all 198 Categories from `kite.json`; ships with defaults (`World`, `USA`, `Technology`, `Science`, `Business`). Users can search, enable/disable, and reorder Active Categories in **Options → Categories**.
2. **Offline Cache & Read State:** Persists the latest Edition JSON per Active Category (keyed by Kagi's `timestamp` to avoid redundant downloads) and per-Story read state in local SQLite. Opens immediately offline with cached data.
3. **Structured In-App Story Reader:** Renders Headline, sub-topic badge, and Summary immediately at top. Renders only populated Sections below, **collapsed by default** (Talking Points, Perspectives, Quote, Timeline, Historical Background, Did You Know, domain-specific angles, Sources).
4. **Sources & Save for Later (Reading Queue):** Sources section displays cited headlines, domains, and dates from cached JSON. Users can bookmark any Source (or Story) into a local **Save for Later** queue, or explicitly hand off a URL to the device browser.
5. **Glance Card (`F1` App Switcher Cover):** Compact 3×3 switcher tile (~`145×175` px, no inline cover buttons) showing Active Category + unread count badge, top unread headline (2–3 lines max), and Edition age (`2h ago` / `Offline`).
6. **Options Menu (Set-Once Preferences):** Categories, Saved Links (Reading Queue), Font size (S / M / L), Show images (Off / On), Key Map help sheet.

## 4. Context-Smart Keypad Map (v2)

OS-Reserved Keys (`F1`, `C=`, Left Softkey Back) are untouched.

| Physical Key | Legend | Feed View | Story Reader View |
|---|---|---|---|
| **D-pad Up / Down** | — | Prev / Next headline | Smooth line scroll |
| **D-pad Left / Right** | — | Prev / Next category | Prev / Next story |
| **OK** | — | Open story | Expand / collapse highlighted section |
| **5 / 0** | `▲` / `▼` | Prev / Next headline | Page up / Page down |
| **7 / 9** | `◀` / `▶` | Prev / Next category | Prev / Next story |
| **8** | `⊕` | Open story | Expand / collapse highlighted section |
| **4 / 6** | mid row | *(unassigned)* | Prev / Next populated section (auto-scroll + highlight) |
| **#** | `T9` | Mark read & next unread | Mark read & next unread |
| **\*** | `⇧+` | Toggle Unread-only filter | Toggle read / unread (stay) |
| **1 / 3** | top corners | Categories (`1`), Refresh (`3`) | Jump to top (`1`), Jump to Sources (`3`) |

## 5. Explicit Non-Goals for v1 (Deferred to v1.1+)

- Out-of-app export/sync for Save for Later (email, Syncthing, Wallabag/Karakeep, etc.).
- In-app HTML scraping / Reader Mode for external Source URLs (due to paywalls, Cloudflare, and JS-only sites).
- Background scheduled pre-fetching daemon.
- Kagi account login or synced preferences across devices.

## 6. Next Steps (EGM Lite Workflow)

1. Review the `480×640` UI mockup (`docs/mockup.html`) for the Glance Card, Feed View, and Story Reader.
2. Draft the full specification in `docs/designs/kagi-news-reader.md` section-by-section.
3. Run a fresh **Goldfish** review (zero prior context) against `docs/designs/kagi-news-reader.md` and `docs/glossary.md`.
4. Resolve findings and build the `.rpm`.
