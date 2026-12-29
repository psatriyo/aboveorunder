# Above or Under for iPhone

A small SwiftUI app with the same pace rules as the web page, plus widgets for the Home Screen and Lock Screen. Needs Xcode 16 or newer and iOS 17 or newer.

- **App:** several limits (weekly, monthly or 5-hour), usage entry, verdict and projection, days off.
- **Widgets:** small and medium for the Home Screen, and three for the Lock Screen. The medium one has buttons to change the number without opening the app. They show the tightest limit unless you choose one.
- **Shortcuts:** "Update usage" sets a limit's percentage and says whether you're on pace.

Numbers stay on the device. They don't sync with the web page.

## Run it

1. Open `AboveOrUnder.xcodeproj` and choose your team for the `AboveOrUnder` and `AboveOrUnderWidget` targets.
2. The app and widget share data through the App Group `group.com.pyudi.aboveorunder`. If you change it, change `LimitStore.appGroup` and both files in `Config/` together.
3. Run the `AboveOrUnder` scheme. Debug builds take `-demo` for sample limits (it replaces the saved ones) and `-widgetGallery` to see the widgets in the app.

## Layout

- `Shared/`: pace maths, storage, texts, translations and intents, built into both the app and the widget
- `App/`, `Widget/`, `Tests/`: one folder per target. New files are picked up by themselves.
- `Config/`: entitlements and the widget's Info.plist

The rules live twice, here in `Shared/Pace.swift` and in the web app's `<script id="core">`. Change them together.
