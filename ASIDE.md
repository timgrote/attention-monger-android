# Cleanroom Android preview

This Android preview uses PinePods' existing player and connects to a PinePods server using its URL and the listener's own account. Release builds use `com.github.timgrote.attentionmonger`. Debug builds install separately as **Cleanroom** (`com.github.timgrote.attentionmonger.dev`). For an ARM64 debug APK, run the **Cleanroom Android preview** GitHub Actions workflow and download its artifact. The original PinePods source and licensing information are included in this fork.

## Episode discussion

Open a clean episode’s note count to browse conversations before playing. Use the transcript to jump to a passage, share a highlight, or write a note. Record audio to post a voice note with automatic transcription. See the [mobile guide](mobile/ASIDE_MOBILE.md) for playback, permissions and testing.

## Planned agent access

Use the same account and thread permissions as the web app. Start with a read-only API for getting episode metadata, searching transcripts, and listing notes and replies in threads the account can access. Give each agent a revocable credential with explicit scopes. Mark can keep a thread private or grant access to another account, which can then authorize its agent to read that thread. Keep write access out of the initial API.

## Preview status

The Android preview has been installed on a Pixel 10 Pro. The emulator verified episode playback, transcript navigation, recording controls and Android media browsing. Physical car displays and iOS still need testing. The manual iOS simulator workflow builds an unsigned simulator app.

## Local Android development

Use Flutter 3.47.9, JDK 17 and the Android SDK with platform 37, platform-tools,
and command-line tools. Make sure `flutter`, `java`, and `adb` are on PATH and
`ANDROID_HOME` points to the SDK. Run `flutter doctor -v` to check the toolchain.
An optional, ignored `.mise.local.toml` can supply these settings for this checkout.
Flutter generates `mobile/android/local.properties` with local SDK paths.

Run these commands from the repository root.

- `./dev build` runs the preview workflow's ARM64 debug build. The APK is at
  `mobile/build/app/outputs/flutter-apk/app-debug.apk`.
- `./dev install` builds and installs on a connected ARM64 phone. Enable USB
  debugging and authorize the computer first. Use `adb devices -l` to list phones
  and `./dev install SERIAL` to select one.
- `./dev run -d SERIAL` starts a debug session. Press `r` for hot reload or
  `R` for hot restart. Omit `-d SERIAL` to let Flutter select the device.
- `./dev test` runs the Flutter suite. To run one file, use a path relative to
  `mobile`, for example `./dev test test/rewind_test.dart`.

### Debug signing across machines

Restore the team's debug keystore from the password manager as
`~/.android/attention-monger/debug.keystore` before the first build on a new
machine. Restrict access to your account (`chmod 600`). The file uses Android's
standard debug signing settings. Never use it for release builds or commit it.

Without this file, Gradle uses the machine's default debug key. GitHub previews
can therefore have a different signature. Android requires matching signatures
to update the same package in place. Restore the original key before rebuilding
to preserve app data. The original preview used the release package ID and can
remain installed alongside the debug build.

## Podcast clubs preview

Open the people icon in Clean library. Share your listener tag with a club owner, accept an invitation or create a club and invite another existing listener. Members can read the full club history. In the episode reader, choose Just me, Everyone on this server or an accepted club when composing. Replies keep the thread audience. Server invitations are managed in the web player.

For Cleanroom, choose **Sign in with email** on the startup page. Administrators use **Admin or existing password sign-in**. Complete email verification in the browser session that opened from the app. The invitation opens /join on the player host. Only the release package is associated with this path through the host’s Digital Asset Links file.

For ARM64 updates, reuse the private release keystore configured in the ignored mobile/android/key.properties. From mobile run `flutter build apk --release --target-platform android-arm64 --build-number=N` with N greater than the previous release (initially 20261216). Verify the signer with apksigner before replacing the hosted APK. Keep a secure backup of both the keystore and its credentials outside the repository.

### Google Play internal testing

Run `./dev bundle VERSION_CODE` in the Android repository. Increase the version code for each release. The first sideloaded release used 20261216. The command builds and verifies a signed Android App Bundle and prints its signing fingerprint. It does not publish or change the APK served by Thorin.

Internal release 20261218 uses the original Android signing key. Use higher codes for subsequent builds across Play and sideloaded releases. Confirm the Play **app signing** certificate matches the fingerprint on the player host at `/.well-known/assetlinks.json`. The upload key can be different. Keep all private keys and credentials outside version control.

Add Google accounts to the Cleanroom internal testers list and share the opt-in link. Upload new bundles and confirm rollout on the internal track. Building locally does not trigger a rollout. Confirm installation and the /join link on a device before changing invitations. Cleanroom listener approval remains separate from Play access.
