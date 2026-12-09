# Calorie Buddy for iPhone

Native SwiftUI app. Same server as the web app and Siri shortcuts (Supabase edge function `calorie-buddy`).
Each person signs in once by pasting their invite link (`…/calorie-buddy/#k=KEY`).

Build on a Mac with Xcode 16+:

```sh
# one time: get XcodeGen (no Homebrew needed)
curl -L -o /tmp/xcodegen.zip https://github.com/yonaskolb/XcodeGen/releases/latest/download/xcodegen.zip
unzip -o /tmp/xcodegen.zip -d ~/.xcodegen
# set DEVELOPMENT_TEAM in project.yml to your Apple Team ID, then:
~/.xcodegen/xcodegen/bin/xcodegen generate
xcodebuild -project CalorieBuddy.xcodeproj -scheme CalorieBuddy -destination 'generic/platform=iOS' \
  -archivePath build/CalorieBuddy.xcarchive -allowProvisioningUpdates archive
xcodebuild -exportArchive -archivePath build/CalorieBuddy.xcarchive -exportOptionsPlist ExportOptions.plist \
  -exportPath build/export -allowProvisioningUpdates   # uploads to App Store Connect / TestFlight
```

Siri: "Log calories in Calorie Buddy", "Log my weight in Calorie Buddy", "How am I doing in Calorie Buddy".
