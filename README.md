# CRM Notificator

Safari Web Extension for macOS. It watches the Easy-MO “Без ответа” dialog
counter and sends a notification through ntfy when a new message appears.
When the CRM row is available, the notification includes the sender and the
message preview. The ntfy topic is stored in the macOS Keychain.

## Open and build

1. Open `CRM_Notificator.xcodeproj` in Xcode.
2. Select the macOS app scheme and choose **My Mac** as the run destination.
3. In **Signing & Capabilities**, select your own development team if Xcode
   asks for one.
4. Build and run the macOS app. Enable the extension in Safari Settings.
5. Open the extension’s toolbar button and save your own ntfy topic.

The topic should be personal to each user. Do not put an ntfy topic, access
token, signing key, or provisioning profile in the source repository.

## macOS app updates

The macOS app uses Sparkle. Its public update feed is `appcast.xml` in this
repository; downloadable app archives are published as GitHub Release assets.
The feed URL is configured in the macOS app target. An EdDSA public key still
needs to be added to the app before Sparkle can be enabled. Keep the matching
private key in the developer Mac's login Keychain; never commit or upload it.

For every release, increment `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`,
archive the macOS app, create a ZIP containing only the `.app`, sign the ZIP
with Sparkle's `generate_appcast` tool, publish the ZIP as a GitHub Release
asset, and publish the generated `appcast.xml` to the `main` branch. Sparkle
checks the feed over HTTPS and verifies the archive signature before installing
an update.
