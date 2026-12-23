# Glossary — Callback Kagi News

Shared domain terminology for `callback-kagi-news`. Every term below has one meaning across specifications, UI copy, and code so a fresh reviewer with no prior conversation can read any document unambiguously.

- **Callback 8020**: Commodore Callback 8020 flip phone running Sailfish OS 5.3 (`aarch64`), with a `480×640` (3:4) portrait screen and a physical T9 keypad.
- **Category**: One of the ~198 topic or regional feeds listed in `https://news.kagi.com/kite.json` (each pointing to a static JSON file such as `world.json` or `tech.json`).
- **Active Categories**: The user-configured, ordered subset of Categories shown as switchable tabs in the Feed View (defaults: `World`, `USA`, `Technology`, `Science`, `Business`).
- **Edition**: A single daily snapshot of a Category JSON file, identified by its `timestamp` field from Kagi News.
- **Story (Cluster)**: One synthesized news item inside an Edition's `clusters` array (containing `title`, sub-topic `category`, `short_summary`, optional structured `Sections`, and `Sources`).
- **Section**: A structured sub-block inside a Story (such as Talking Points, Perspectives, Quote, Timeline, Historical Background, Did You Know, domain-specific angles, or Sources). Only sections populated in the Story's JSON are rendered; all non-summary sections start collapsed in the Story Reader.
- **Sources (References)**: The `articles` list inside a Story's JSON citing the external news outlets Kagi synthesized (headline, domain, publication date, URL).
- **Save for Later (Reading Queue)**: A local, persistent in-app list of bookmarked Source links (or Stories) saved by the user for later reading. Out-of-app export/sync is deferred to v1.1.
- **Feed View**: The main screen showing the Active Category strip and the vertical list of ~12 Stories for the selected Category, with read/unread state.
- **Story Reader**: The in-app reading screen for a single Story, displaying the clean Headline + Summary at top followed by collapsed, keyboard-navigable Sections.
- **Glance Card**: The Sailfish OS `CoverPage` tile shown in the Callback 8020's `F1` App Switcher (3×3 grid, ~`145×175` px per tile, `Back | OK | Options` footer with no inline cover-action buttons). Displays three compact signals only—Active Category + unread count badge, top unread headline (2–3 lines max), and Edition age (or `Offline`). Never scrolls or shows body text.
- **Lower-Thumb Cluster**: The molded directional keys on the Callback 8020 keypad: `5` (`▲`), `7` (`◀`), `8` (`⊕`), `9` (`▶`), and `0` (`▼`), used for one-handed navigation without reaching up to the top D-pad.
- **OS-Reserved Keys**: Physical keys owned by Sailfish OS that the app must never intercept: `F1` (app switcher), `C=` (home), and the Left Softkey above the green Phone key (Back).
