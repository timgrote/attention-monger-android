# Cleanroom on Google Play

Run `bash render.sh` from this directory with librsvg and Liberation Sans installed to regenerate the store artwork, in-app logos and Android launcher resources. The phone screenshots are 1080 × 1920 captures of the release build using the isolated sample library. Use demo data only for new screenshots.

The sign-in page links to [Privacy and account deletion](https://attention-monger.tail81e675.ts.net/privacy.html). Keep the public copy in sync with privacy.html when changing data handling. The privacy page is hosted separately from the app bundle.

The [closed test](https://play.google.com/console/u/0/developers/7709871223368296113/app/4975947998210707443/tracks/4700660006777652162) uses the Cleanroom Play Testers group. Closed builds need a separate Play Console rollout. The GitHub workflow still targets only the internal track. A group membership does not opt the user in. After the closed track becomes active, verify its opt-in URL in Play Console before changing the invitation service.
