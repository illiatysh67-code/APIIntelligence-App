# API Intelligence

A simple iOS chat client for AI providers. Add up to 20 API keys (OpenAI, Anthropic, or any OpenAI-compatible endpoint), pick the models you set up, and chat. Keys live in the iOS Keychain on the device only. Chats are saved locally.

## Build the IPA with GitHub Actions

1. Create a new GitHub repository and upload everything in this folder (keep the folder structure).
2. Optional: change `com.example.openaiapp` in `project.yml` to your own bundle ID.
3. Commit/push to `main`. The workflow **Build IPA** runs automatically (or run it from the Actions tab with "Run workflow").
4. When it finishes, open the run and download the `APIIntelligence-ipa` artifact. It contains `APIIntelligence.ipa`.

The IPA is unsigned. To install it on a device, sign it with a tool such as Sideloadly or AltStore, or sign it yourself in Xcode with your Apple ID or Developer account.

## Requirements

- Liquid Glass styling is used on iOS 26 and later. Older iOS versions fall back to material backgrounds.
- The CI uses the `macos-26` runner with the latest stable Xcode.

## Project layout

- `project.yml`: XcodeGen spec. The Xcode project is generated in CI.
- `APIIntelligenceApp/`: Swift source and assets.
- `.github/workflows/build-ipa.yml`: builds and packages the IPA.
