# MiddleSchools Android signing - never change

Package: com.middleschools.app for every release.
Permanent release keystore created 2026-12-26, stored only in GitHub Secrets:
ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS, ANDROID_KEY_PASSWORD.
Never regenerate, never replace, never commit keystore or passwords.
Every release signed with this same key updates over the old app with no conflict.
Note: releases up to v0.3.9 used the GitHub runner debug key, which changes per run,
so the first permanently signed release may need one uninstall of the old debug-signed
app. From that release onward, updates install over the old app.
Feature-host: new features arrive by server manifest declaration where possible,
so students do not download a new APK for every feature.
