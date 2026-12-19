# Cleanroom mobile preview

The Flutter app uses the listener’s PinePods account on both platforms. Connect to the private network first. The sign-in screen has the server prefilled under Server settings. A different server needs the same Cleanroom API at `/aside-api/v1/` for notes and highlights.

## Finding podcasts

Tap **Search for new podcasts** on Home or the magnifying glass in Clean library. Leave **Podcasts** selected, type a show, host or topic and submit. The server searches Podcast Index first and tries iTunes if that directory is unavailable or returns no matches. You can still choose a specific directory or YouTube.

Episode search looks inside the library. Tap **Search for new podcasts** there to search public shows with the same words. These shortcuts respect the server’s search setting.

## Ad time saved

Home, Clean library and Stats show your estimated all-time savings. A scissors label on episode cards, episode details and Now Playing shows how much audio was removed from that episode. A ≥ marks a minimum when an older edit lacks the original closing break length. A zero means the cleaner found nothing to cut.

The server credits each break once based on your listening progress. Seeking ahead can increase this estimate. Pull down in Clean library or Stats to refresh. The app also checks for updates while open and when you return.

## Listening together

Open **Home → Clean library** and choose an episode. The list comes from server downloads with a show name ending in “ — Clean”. Listeners share this library and keep individual playback positions. The app needs network access for conversations.

- Tap the speech bubble on a clean episode cover to read visible notes and replies without starting playback. The count excludes highlights. Episode details also has **Notes** and **Transcript** directly below Play or Resume. In Notes, tap a quoted passage to read it in context or the play timestamp to listen. Opening a reader leaves any other episode playing until you choose playback.
- **Thumbs up** shares a timestamp with everyone on the server. Open a marker to see it in context. Use the pen on your highlight to choose sentence or paragraph, move the highlight, or delete it.
- **Note** pauses playback. The keyboard opens for typing or keyboard dictation. Choose **Record audio** to attach a voice note and have Cleanroom transcribe it after posting. Recordings use mono AAC in M4A and upload in 2 MiB parts, up to 256 MiB. A draft stays on the current screen until sent or discarded. Keep the app open during recording and upload.
- New accounts default to Public. Choose Private for a personal note. Save the audience and automatic posting preference under **Note defaults**. Replies inherit the thread’s audience. Public means signed-in listeners on this server.
- Tap any timeline marker to preview a conversation or highlight while playback continues. A numbered stack groups nearby entries on the timeline. Choose an entry to open it in the transcript. Use the left and right arrows above the transcript to browse marked passages without seeking. Each passage is visited once, even if it has several notes. Tap a timestamp to listen or Follow to return to the current audio.
- **Transcript** follows playback until you scroll. Tap Follow to return. Tap a word to play with a quarter-second lead-in, or hold it for note, highlight and copy actions. Tap the note count for inline conversation. Drag the handle to resize. Refresh for new replies. Older web recordings may need their text transcript if the device cannot decode their format.

## Building and testing

Run from the mobile directory using Flutter 3.47.9.

```sh
flutter pub get
flutter test test/aside_test.dart test/services/audio test/services/carplay test/services/nowplaying
flutter build apk --debug --target-platform android-arm64,android-x64
```

The Android preview installs as Cleanroom with a separate debug package ID. On a Mac with Xcode and CocoaPods, run `flutter build ios --simulator --debug --no-codesign` or use the manual Cleanroom iOS simulator workflow. The simulator archive cannot be installed on a phone. Resolve pods on the Mac and review the updated lockfile. For a physical iPhone, open `ios/Runner.xcworkspace`, set the development team and register the bundle identifier. Request Apple’s CarPlay audio entitlement and include it in the provisioning profile. No signing credentials are included.

Android Auto exposes Clean library in its media browser. CarPlay has **More → Clean library**. Both hand playback to the existing native player. Conversation editing and recording stay on the phone. Test parked with a signed-in device and a reachable server. Check cold launch, browsing, resume, next, seek, lock screen, audio interruptions and reconnect. On iOS also verify routing after mic use. Test a recording privately before enabling automatic posts.

## Live playback and updates

For streamed public podcast episodes the phone checks for an existing Clean edition first. If the server is still processing, the dialog waits for two minutes of edited audio or the end of a shorter recording. Cancel stops the wait. Only the explicit original option plays the unprocessed stream. Subscribe before requesting a preview that has no matching enclosure in the server catalog. Offline files and YouTube keep their existing paths. Live playback starts from the beginning and does not post progress against the original. Reopen the published Clean edition for synced progress, savings and notes.

Android checks Google Play on launch and resume. When Play offers an immediate update, choose Update or Later. A server minimum can hide Later when the offered version meets that minimum. Play still requires confirmation. The iOS simulator shares live playback and has no Play prompts.

In Transcript, open the sentence menu (…) or hold a word, choose **Report ad**, and select the final sentence in a continuous passage up to five minutes long. Confirm to send just the episode, revision and timestamps for server analysis.
