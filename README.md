# Zulhaco Admin (Android)

The staff app for the Zulhaco Group operations portal. It signs in with the same staff accounts as the website
(password, then the two-factor code) and talks to the website's API. Nothing is stored on the phone except the
signed-in session, which is kept in Android's encrypted storage and lasts 14 days.

## What is native and what is the website

| In the app | Opened as the website's page inside the app |
| --- | --- |
| Today (figures, requests waiting, my tasks) | Quotes, invoices, payments |
| Requests and website call-backs | Money, books, payroll, records |
| Request details: status, notes, messages, call/WhatsApp | People, roles, settings, security |
| Orders and order status | Marketing, content, reports |
| New request (walk-in, phone, WhatsApp, call-back) | Everything else in the menu |
| My tasks, notifications, QR scan | |

Every permission check is done by the website, so a person sees exactly what they see on the web admin.

## Build

Each push to `main` builds an APK on GitHub (Actions > Android APK) and attaches it to a release named "Build N".
Signing needs four repository secrets: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`,
`ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. Keep a copy of the keystore and passwords somewhere safe: without the
same key, Android will not install a new build over the old one.

Local build (Flutter 3.50.3):

```
flutter pub get
flutter test
flutter build apk --release --dart-define=SITE_URL=https://zulhacogroup.vercel.app
```

`SITE_URL` changes which website the app talks to (for example a staging copy).

## Website side

The website routes the app uses are `/api/app/*` plus the existing `/api/admin/*` actions. The app session is sent
as `Authorization: Bearer`. The website can ask staff to update an old APK by setting `APP_MIN_BUILD` on the server
to a build number.
