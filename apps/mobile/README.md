# Khazzan customer app

A Flutter app for customers, in Arabic and English: sign in, properties, tanks, asking for a
cleaning and reporting a problem. It uses the same API and the same words as the website.
It is an Android app for now. **Test version: sample data only.**

```bash
flutter pub get
flutter run                                                   # uses the online test version
flutter run --dart-define=KHAZZAN_API=http://10.0.2.2:8000    # uses an API on your computer (from an emulator)
flutter analyze && flutter test
```

- `lib/api.dart` talks to the server. The long-lived sign-in token stays in the phone's secure
  storage; the short one stays in memory.
- `lib/words.dart` holds every text. Change it together with `apps/web/src/i18n.ts`.
- The font is Readex Pro, under the licence in `assets/ReadexPro-OFL.txt`.

## Make an app file

`flutter build apk --release` writes `build/app/outputs/flutter-apk/app-release.apk`.

A phone installs an update only if it is signed with the same key as before. Put the key's details in
`android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). That file and the key
are ignored by git: **never commit them, this repository is public.** Without them the build uses a
throwaway key.

## Before the app stores

- Everything under "Before real customers" in the main README, including the paid map service.
- A new signing key for the store, kept safe by the owner, and a final app ID (`sa.khazzan.customer`
  can't change after the first release).
- An iPhone version, which needs a Mac and an Apple developer account.
- Reminder notifications are not built yet.
