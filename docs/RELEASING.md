# Releasing Mindful

This guide covers local signed builds, automated Google Play deployment via GitHub Actions, and pre-release checks.

## Prerequisites

- **JDK 17** (configured in [`android/app/build.gradle`](../android/app/build.gradle))
- **Flutter SDK** compatible with `pubspec.yaml` (`sdk: ">=3.1.0 <4.0.0"`)
- **Android SDK / NDK** (`ndkVersion '27.0.12077973'`)

---

## Local Release Builds (APK & AAB)

[`android/app/build.gradle`](../android/app/build.gradle) reads signing credentials strictly from environment variables. **Do not modify `android/app/build.gradle` for local signing**, as committing local signing changes can break CI/CD.

| Environment variable | Purpose |
| --- | --- |
| `KEYSTORE_FILE` | Absolute path to the `.jks` keystore file |
| `STORE_PASSWORD` | Password for the keystore |
| `KEY_ALIAS` | Alias of the signing key inside the keystore |
| `KEY_PASSWORD` | Password for the signing key |

> When `KEYSTORE_FILE` is not set, `debug` and `profile` builds automatically fall back to `signingConfigs.debug`, while `release` builds fail with `SigningConfig 'release' is missing required property 'storeFile'`.

### 1. Using an existing release keystore

```bash
export KEYSTORE_FILE=/absolute/path/to/upload-keystore.jks
export STORE_PASSWORD="your-store-password"
export KEY_ALIAS="your-key-alias"
export KEY_PASSWORD="your-key-password"

flutter build apk --release
flutter build appbundle --release
```

Outputs:
- APK: `build/app/outputs/flutter-apk/app-release.apk`
- AAB: `build/app/outputs/bundle/release/app-release.aab`

### 2. Using a temporary keystore for local testing

If you only need to verify a release build locally without access to the production upload key:

```bash
keytool -genkeypair -v \
  -keystore /tmp/mindful-temp.jks \
  -alias mindful-temp \
  -keyalg RSA \
  -keysize 2048 \
  -validity 30 \
  -storepass tempstorepass \
  -keypass tempkeypass \
  -dname "CN=Mindful Local, OU=Dev, O=Mindful, L=Local, ST=NA, C=US"

KEYSTORE_FILE=/tmp/mindful-temp.jks \
STORE_PASSWORD=tempstorepass \
KEY_ALIAS=mindful-temp \
KEY_PASSWORD=tempkeypass \
  flutter build apk --release

KEYSTORE_FILE=/tmp/mindful-temp.jks \
STORE_PASSWORD=tempstorepass \
KEY_ALIAS=mindful-temp \
KEY_PASSWORD=tempkeypass \
  flutter build appbundle --release

rm -f /tmp/mindful-temp.jks
```

> Never commit `.jks` files or upload a temporary-keystore build to Google Play.

---

## Automated Play Store Release (GitHub Actions)

Releases are automated by [`.github/workflows/build_and_deploy.yml`](../.github/workflows/build_and_deploy.yml).

### Trigger

Push a Git tag matching `v*` (for example, `v1.2.1+121`):

```bash
git tag v1.2.1+121
git push origin v1.2.1+121
```

The workflow strips the leading `v` from the tag, updates `version:` in `pubspec.yaml`, builds `build/app/outputs/bundle/release/app-release.aab`, uploads it to the Google Play **internal** track as a **draft** using `r0adkll/upload-google-play@v1`, and removes `build/` and the temporary keystore.

### Required GitHub Repository Secrets

Configure these under **Settings → Secrets and variables → Actions**:

| Secret | Description |
| --- | --- |
| `KEYSTORE_BASE64` | Base64-encoded release `.jks` keystore file (single line) |
| `KEY_ALIAS` | Alias of the upload/signing key inside the keystore |
| `KEY_PASSWORD` | Password for the signing key |
| `STORE_PASSWORD` | Password for the keystore |
| `PACKAGE_NAME` | Android application ID (e.g. `com.mindful.android`) |
| `SERVICE_ACCOUNT_JSON` | Plain-text JSON credentials for the Play Console service account |
| `UPDATE_PRIORITY` | In-app update priority integer from `0` (lowest) to `5` (highest) |
| `DONT_SEND_CHANGES_FOR_REVIEW` | `true` or `false` (passed to `changesNotSentForReview`) |

To encode your keystore for `KEYSTORE_BASE64`:

```bash
# Linux
base64 -w 0 /path/to/upload-keystore.jks

# macOS
base64 -i /path/to/upload-keystore.jks | tr -d '\n'
```

---

## Pre-Release Verification Checklist

Run these checks before tagging a release:

- [ ] `flutter gen-l10n` — regenerate localization files cleanly after any `.arb` updates
- [ ] `flutter analyze` — confirm zero analyzer errors and review any warnings
- [ ] `flutter test` — confirm all unit and widget tests pass
- [ ] `flutter build apk --release` — verify release APK compiles and signs cleanly
- [ ] `flutter build appbundle --release` — verify Play Store AAB compiles and signs cleanly
- [ ] Verify the release tag follows `v<versionName>+<versionCode>` (matching `pubspec.yaml` format, e.g. `v1.2.0+120`) and that `<versionCode>` is strictly higher than the previous Play Store upload
- [ ] For distributed APKs, verify certificate fingerprints against [`docs/VERIFICATION.md`](VERIFICATION.md)
