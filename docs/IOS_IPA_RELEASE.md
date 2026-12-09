# BldTrack — IPA banake TestFlight release (Hindi + English)

## Status

**IPA aapke Windows PC par yahan se auto-build nahi hota.** Release tab complete hota hai jab **Mac** par IPA ban kar **TestFlight** par upload ho jaye.

---

## Tumhein kya chahiye

| Cheez | Zaroori? |
|--------|----------|
| Mac + Xcode (latest) | Haan |
| Apple Developer ($99/year) | Haan |
| App Store Connect par app (Bundle ID `ai.bldtrack.avidusProduct`) | Haan |
| Windows par banaya hua project folder | Haan — Mac ko bhejna |

---

## Mac developer — 10 minute steps

```bash
cd BLDTrack-version-7-flutter
chmod +x scripts/build_ios_ipa_release.sh
./scripts/build_ios_ipa_release.sh
```

Agar signing error aaye:

1. `open ios/Runner.xcworkspace` (`.xcodeproj` nahi)
2. **Runner** target → **Signing & Capabilities** → **Team** select
3. **Bundle Identifier:** `ai.bldtrack.avidusProduct`
4. Script dubara chalao

IPA path:

```text
build/ios/ipa/*.ipa
```

Upload:

1. Mac par **Transporter** app (Apple)
2. IPA drag → Upload
3. [App Store Connect](https://appstoreconnect.apple.com) → **TestFlight** → processing ke baad testers add

---

## iPhone users ko kya bhejna

- **Sahi:** TestFlight email invite ya public link (Connect se)
- **Galat:** WhatsApp par `.ipa` — install nahi hoga

---

## Windows se Mac ko kya bhejo

1. Folder: `BLDTrack-version-7-flutter` (ya GitHub: `skydarshan/BLDTrack-version-7-flutter`)
2. Ye file padhne ko: `docs/IOS_IPA_RELEASE.md`
3. Version abhi: **1.0.11+28**, API: **https://api.bldtrack.ai**

---

## Bina Mac ke (optional)

GitHub repo par `.github/workflows/ios-testflight.yml` — signing secrets ke saath Actions se IPA artifact.