# Releasing the Android app

Status: the plumbing is written but has NOT been run. No signed build exists yet, and nothing has been sent to any store.

## What exists

- Test builds: the normal workflow makes a debug APK signed with a public test key. It talks to STAGING. It cannot go on the Play Store.
- Release build: `.github/workflows/mobile-release.yml`, started by hand from the Actions tab. It runs tests, builds a signed bundle (.aab) pointing at PRODUCTION, and attaches it to the run for 7 days. It does not publish.
- If any secret below is missing, the workflow stops with the names of the missing ones.

## Secrets (GitHub, repo Settings, Secrets and variables, Actions)

| Name                                  | What                                          |
| ------------------------------------- | --------------------------------------------- |
| LEARIVO_KEYSTORE_BASE64               | The upload key file, base64 text              |
| LEARIVO_KEYSTORE_PASSWORD             | Keystore password                             |
| LEARIVO_KEY_ALIAS                     | Key alias                                     |
| LEARIVO_KEY_PASSWORD                  | Key password                                  |
| LEARIVO_PROD_SUPABASE_URL             | Production project URL                        |
| LEARIVO_PROD_SUPABASE_PUBLISHABLE_KEY | Production publishable key (public by design) |

Never paste the keystore or passwords in chat or commit them. Lose the key and you cannot update the app unless Play App Signing recovery is set up, so keep a backup in two private places.

## Making the upload key (needs a computer with Java, not only a phone)

1. Run: `keytool -genkeypair -v -keystore upload.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000`
2. Answer the questions and choose strong passwords.
3. Make the base64 text: `base64 -w0 upload.jks` and paste it as LEARIVO_KEYSTORE_BASE64.
4. If there is no computer, ask Claude to run this in a private session and walk through storing the result; the passwords still must be typed by the owner into GitHub.

## Running a release build

1. Actions tab, "Mobile release (manual)", Run workflow.
2. Type BUILD and run.
3. When green, download `learivo-release-aab` from the run page.
4. Upload it in Play Console (Production or Internal testing track). Use Play App Signing.

## Before the first production build

- Run the TEST_MATRIX and STAGING_CHECK on a phone.
- Make sure production Supabase has the same migrations as staging (owner approval needed; Claude does not change production without it).
- Raise the version in `mobile/pubspec.yaml` (`version: x.y.z+build`); Play rejects a repeated build number.
