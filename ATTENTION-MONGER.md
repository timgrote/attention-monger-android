# Attention Monger Android preview

This Android preview uses PinePods' existing player and connects to a PinePods server using its URL and the listener's own account. The Android application ID is `com.github.timgrote.attentionmonger`. For an ARM64 debug APK, run the **Attention Monger Android preview** GitHub Actions workflow and download its artifact. The original PinePods source and licensing information are included in this fork.

## Planned episode discussion

Put **Record a thought** beside the player controls. Capture the current episode and original playback timestamp when recording starts. Let the listener review the transcript and send it with the recording to the episode thread. A second listener can jump to the same moment, play the voice note, read its transcript, and reply from the Android app or web app. Each listener keeps their own playback position. An edited episode uses its timeline map to translate between player time and original episode time.

## Planned agent access

Use the same account and thread permissions as the web app. Start with a read-only API for getting episode metadata, searching transcripts, and listing notes and replies in threads the account can access. Give each agent a revocable credential with explicit scopes. Mark can keep a thread private or grant access to another account, which can then authorize its agent to read that thread. Keep write access out of the initial API.
