# Build and Release Checklist

This project publishes Android APK releases from GitHub Actions using `.github/workflows/flutter-apk.yml`.

**CI does not run on normal code pushes.** Builds only run when you:

- Push a version tag (`vX.Y.Z`) → Flutter APK release
- Manually run **Flutter Release APK** or **Deploy Web to GitHub Pages** from the Actions tab

The Android app checks `https://github.com/saurabhraturi2000/anitrack/releases/latest` on launch (every 12h) and from **Settings → Check for updates**, then downloads the release APK and opens the system installer.

## One-time setup

### Required GitHub Actions secrets

Add these under `Settings` → `Secrets and variables` → `Actions`:

- [ ] `ANILIST_CLIENT_ID`
- [ ] `ANDROID_KEYSTORE_BASE64` (base64 of your `.jks` / `.keystore` file)
- [ ] `ANDROID_KEYSTORE_PASSWORD`
- [ ] `ANDROID_KEY_ALIAS`
- [ ] `ANDROID_KEY_PASSWORD`
- [ ] (optional) `GH_RELEASE_PAT` — only if you need a PAT instead of `GITHUB_TOKEN`

### Create a release keystore (once)

```powershell
cd app/android/app
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Encode it for GitHub:

```powershell
# PowerShell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("upload-keystore.jks")) | Set-Clipboard
```

Keep the `.jks` private. It is gitignored (`*.jks`, `key.properties`).

### Local release signing (optional)

Create `app/android/key.properties`:

```properties
storePassword=YOUR_STORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=upload
storeFile=app/upload-keystore.jks
```

`storeFile` is resolved relative to `app/android/` (or use an absolute path).

Without `key.properties`, local `flutter build apk --release` falls back to the debug keystore. CI never does that — release jobs require the signing secrets.

### Repo access

- [ ] You have push access to `main` and tags.
- [ ] Local branch is up to date:

```powershell
git checkout main
git pull origin main
```

## Per-release checklist

- [ ] Choose next app version (example: `0.0.4`).
- [ ] Update `app/pubspec.yaml` `version:` to `X.Y.Z+BUILD` (example: `0.0.4+5`).
- [ ] Commit and push the version change.
- [ ] Create and push git tag `vX.Y.Z` (must match `pubspec` version exactly).
- [ ] Confirm GitHub Action passed.
- [ ] Confirm GitHub Release is created with `anitrack-vX.Y.Z.apk` + `.sha256`.

## Commands (tag-triggered release, recommended)

```powershell
# 1) Update local main
git checkout main
git pull origin main

# 2) Edit app/pubspec.yaml:
# version: 0.0.4+5

# 3) Commit and push version bump
git add app/pubspec.yaml app/pubspec.lock
git commit -m "chore(release): bump version to 0.0.4+5"
git push origin main

# 4) Create release tag (must match pubspec version: v0.0.4)
git tag v0.0.4
git push origin v0.0.4
```

Result:
- GitHub Action `Flutter Release APK` runs automatically.
- A release named `v0.0.4` is created.
- `anitrack-v0.0.4.apk` and `anitrack-v0.0.4.apk.sha256` are uploaded.

## Manual release run (workflow_dispatch)

Use this only when needed.

Requirements:
- `app/pubspec.yaml` version must already be `X.Y.Z+BUILD`.
- Input `tag_name` must be exactly `vX.Y.Z`.

Steps:
1. Open `Actions` → `Flutter Release APK` → `Run workflow`.
2. Enter `tag_name` (example: `v0.0.4`).
3. Run workflow on `main`.

## Validation and troubleshooting

If action fails with missing secrets:
- Add all required secrets listed above.
- Re-run the workflow after saving secrets.

If action fails with tag/version mismatch:
- Ensure `app/pubspec.yaml` is `version: 0.0.4+...`
- Ensure release tag is exactly `v0.0.4` (pattern `vX.Y.Z`)

If action fails at `flutter pub get --enforce-lockfile`:

```powershell
cd app
flutter pub get
cd ..
git add app/pubspec.lock
git commit -m "chore(lockfile): sync pubspec.lock"
git push origin main
```

If release is not created:
- Check workflow logs for `Prepare release metadata` and `Publish GitHub release asset`.
- Confirm `GITHUB_TOKEN` has `contents: write` (already set in workflow).

If in-app update install fails with a signature error:
- You changed keystores. Users on the old signature must uninstall first, or you must keep using the original upload keystore forever.
