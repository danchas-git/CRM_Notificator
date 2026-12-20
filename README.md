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

## Project status

This is the initial source snapshot of the working Safari extension. Sparkle is
included as a package dependency, but public update hosting and the in-app
update interface have not been configured yet.
