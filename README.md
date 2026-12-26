# Daily Deck (`harbour-dailydeck`)

An **unofficial**, open-source, keypad-first reader for [Kagi News](https://news.kagi.com) built for the **Commodore Callback 8020** running **Sailfish OS 5.3** (`aarch64`).

> **Disclaimer:** Daily Deck is an independent community project and is not affiliated with, sponsored by, or endorsed by Kagi Inc.

## Features

- **Keypad-first navigation:** Physical D-pad + numeric shortcuts across Feeds, Categories, Stories, Saved Links, Settings, and Credits.
- **Socket-activated Go backend:** Fetches and normalizes public Kagi News feeds with offline SQLite caching and Save for Later persistence.
- **Native Sailfish Silica UI:** Tailored for the 480×640 portrait display with an F1 App Switcher Glance Card.

## Build

```bash
# Run Go tests
go test -v ./...

# Cross-compile backend binary for aarch64
CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -trimpath -ldflags="-s -w" -o build/dailydeck .

# Build aarch64 RPM
rpmbuild -bb --target aarch64-linux \
  --define "_topdir $(pwd)/build/rpmbuild" \
  --define "_sourcedir $(pwd)" \
  --define "__strip /bin/true" \
  --define "_build_id_links none" \
  rpm/harbour-dailydeck.spec
```

## Credits & Attribution

A huge thank you to **Kagi's owners and team** for their work on Kagi and Kagi News, and for their mission to humanize the web and bring calm, thoughtful, ad-free daily journalism to everyone.

- **News data:** Powered by [Kagi News](https://news.kagi.com) ([`kagisearch/kite-public`](https://github.com/kagisearch/kite-public)), licensed under **Creative Commons Attribution-NonCommercial 4.0 International (CC BY-NC 4.0)**. Daily Deck is strictly non-commercial.

## License

Daily Deck source code is licensed under the **MIT License** — see [LICENSE](LICENSE).
