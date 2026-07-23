# IMECursor macOS Port — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build `IMECursor.app` (Swift, macOS) that shows a cursor-following badge toggling Korean↔English input source via `TISSelectInputSource`, fixing remote-desktop 한영전환 failure.

**Architecture:** Swift Package with a pure-logic library `IMECursorCore` (XCTest-tested: classification, toggle decision, screen clamp, config) and an executable target `IMECursor` (AppKit + Carbon glue). No external dependencies. Global hotkey (Carbon `RegisterEventHotKey`) + menubar menu toggle badge visibility; badge click calls `TISSelectInputSource` directly.

**Tech Stack:** Swift 6 (swiftc), AppKit, Carbon (TIS + HotKey), ServiceManagement, XCTest, SPM.

## Global Constraints

- Platform: macOS 13+ (`SMAppService` requires 13). Deployment target `.macOS(.v13)`.
- No external Swift packages. System frameworks only (link Carbon, ServiceManagement explicitly).
- Korean detection is **language-based** (`kTISPropertyInputSourceLanguages` contains `"ko"`), never hardcoded bundle IDs — target machine uses Gureum (`org.youknowone.inputmethod.*`), not Apple Korean.
- Toggle = KO↔EN only. Japanese detected for display, never selected by toggle.
- Permissions required: **none** (no Accessibility, Screen Recording, or Input Monitoring prompts).
- UI is 100% programmatic (no Storyboard/NIB). App is `LSUIElement` (Dock hidden).
- Resources: reuse existing `assets/IMEE.wav`, `assets/IMEK.wav`, `assets/IMEJ.wav`.
- TIS sources from `TISCopy...`/`TISCreate...` are +1 retain → must call `.takeRetainedValue()`. TIS property values are unretained → `Unmanaged.fromOpaque(ptr).takeUnretainedValue()`.
- Build = `swift test` + `swift build -c release` + `build.sh` assembles `IMECursor.app` bundle.
- Existing Windows `src/`, `Cargo.*`, `build.cmd`, `build.ps1` remain untouched.

---

## File Structure

```
Package.swift
build.sh
Sources/
  IMECursorCore/                (pure logic, XCTest-tested)
    ImeKind.swift               language → kind enum
    InputSourcePolicy.swift     descriptor + decideToggle (pure)
    ScreenClamp.swift           rect clamp (pure)
    BadgeLabel.swift            kind → badge text (pure)
    AppConfig.swift             config struct + defaults + ConfigStore(UserDefaults)
  IMECursor/                    (AppKit + Carbon app, executable)
    main.swift                  entry, activationPolicy .accessory
    AppDelegate.swift           wires all components
    InputSourceMonitor.swift    TIS current-source read + distributed notification
    InputSourceSwitcher.swift   TIS enumerate + TISSelectInputSource using policy
    BadgePanel.swift            NSPanel (non-activating) + BadgeView (draw + click)
    CursorTracker.swift         Timer polling NSEvent.mouseLocation → panel origin
    HotKeyManager.swift         Carbon RegisterEventHotKey
    StatusItemController.swift  NSStatusItem icon + menu + double-click
    SoundPlayer.swift           NSSound WAV playback
    SettingsWindowController.swift  checkboxes + hotkey + login
    SingleInstance.swift        flock + distributed notification
    LoginItem.swift             SMAppService register/unregister
    TISBridge.swift             thin TIS helpers (source descriptors)
Tests/
  IMECursorCoreTests/
    ImeKindTests.swift
    InputSourcePolicyTests.swift
    ScreenClampTests.swift
    AppConfigTests.swift
```

---

## Task 1: SPM scaffold + ImeKind (pure, TDD)

**Files:**
- Create: `Package.swift`
- Create: `Sources/IMECursorCore/ImeKind.swift`
- Create: `Tests/IMECursorCoreTests/ImeKindTests.swift`

**Interfaces:**
- Produces: `public enum ImeKind: String, Equatable { english, korean, japanese, other }`; `public init(languages: [String])`.

- [ ] **Step 1: Write Package.swift**

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "IMECursor",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "IMECursorCore", path: "Sources/IMECursorCore"),
        .testTarget(
            name: "IMECursorCoreTests",
            dependencies: ["IMECursorCore"],
            path: "Tests/IMECursorCoreTests"
        ),
    ]
)
```

Note: the `IMECursor` executable target is added in Task 5 (the `Sources/IMECursor` path does not exist until then; declaring it here would break `swift test`).
```

- [ ] **Step 2: Write the failing test**

`Tests/IMECursorCoreTests/ImeKindTests.swift`:
```swift
import XCTest
@testable import IMECursorCore

final class ImeKindTests: XCTestCase {
    func testKoreanByLanguage() {
        XCTAssertEqual(ImeKind(languages: ["ko"]), .korean)
    }
    func testJapaneseByLanguage() {
        XCTAssertEqual(ImeKind(languages: ["ja"]), .japanese)
    }
    func testEnglishFallback() {
        XCTAssertEqual(ImeKind(languages: ["en"]), .english)
        XCTAssertEqual(ImeKind(languages: []), .english)
    }
    func testKoreanWinsOverEnglishInList() {
        XCTAssertEqual(ImeKind(languages: ["en", "ko"]), .korean)
    }
}
```

- [ ] **Step 3: Run test to verify it fails**

Run: `swift test --filter ImeKindTests`
Expected: FAIL — module/source not found (no ImeKind.swift yet).

- [ ] **Step 4: Write minimal implementation**

`Sources/IMECursorCore/ImeKind.swift`:
```swift
import Foundation

public enum ImeKind: String, Equatable {
    case english, korean, japanese, other

    public init(languages: [String]) {
        if languages.contains("ko") {
            self = .korean
        } else if languages.contains("ja") {
            self = .japanese
        } else {
            self = .english
        }
    }
}
```

- [ ] **Step 5: Run test to verify it passes**

Run: `swift test --filter ImeKindTests`
Expected: PASS (4 tests).

- [ ] **Step 6: Commit**

```bash
git add Package.swift Sources/IMECursorCore/ImeKind.swift Tests/IMECursorCoreTests/ImeKindTests.swift
git commit -m "feat(core): add ImeKind language-based classification + SPM scaffold"
```

---

## Task 2: InputSourcePolicy.decideToggle (pure, TDD)

**Files:**
- Create: `Sources/IMECursorCore/InputSourcePolicy.swift`
- Create: `Tests/IMECursorCoreTests/InputSourcePolicyTests.swift`

**Interfaces:**
- Produces: `public struct InputSourceDescriptor: Equatable { id, languages, isASCIICapable }`; `public enum ToggleDecision: Equatable { select(id), noKoreanSourceInstalled, noEnglishSourceAvailable }`; `public enum InputSourcePolicy { static func decideToggle(currentIsKorean:, candidates:, rememberedEnglishID:) -> ToggleDecision }`.

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import IMECursorCore

final class InputSourcePolicyTests: XCTestCase {
    private let ko = InputSourceDescriptor(id: "ko.src", languages: ["ko"], isASCIICapable: false)
    private let en = InputSourceDescriptor(id: "en.src", languages: ["en"], isASCIICapable: true)
    private let ja = InputSourceDescriptor(id: "ja.src", languages: ["ja"], isASCIICapable: false)

    func testFromEnglishSelectsKorean() {
        let d = InputSourcePolicy.decideToggle(currentIsKorean: false,
                                               candidates: [en, ko], rememberedEnglishID: nil)
        XCTAssertEqual(d, .select(id: "ko.src"))
    }
    func testNoKoreanInstalled() {
        let d = InputSourcePolicy.decideToggle(currentIsKorean: false,
                                               candidates: [en, ja], rememberedEnglishID: nil)
        XCTAssertEqual(d, .noKoreanSourceInstalled)
    }
    func testFromKoreanUsesRememberedEnglish() {
        let d = InputSourcePolicy.decideToggle(currentIsKorean: true,
                                               candidates: [en, ko], rememberedEnglishID: "en.src")
        XCTAssertEqual(d, .select(id: "en.src"))
    }
    func testFromKoreanFallsBackToAsciiNonCJK() {
        let d = InputSourcePolicy.decideToggle(currentIsKorean: true,
                                               candidates: [en, ko, ja], rememberedEnglishID: nil)
        XCTAssertEqual(d, .select(id: "en.src"))
    }
    func testFromKoreanNoEnglishAvailable() {
        let cjk = InputSourceDescriptor(id: "cjk.src", languages: ["ja"], isASCIICapable: false)
        let d = InputSourcePolicy.decideToggle(currentIsKorean: true,
                                               candidates: [ko, cjk], rememberedEnglishID: nil)
        XCTAssertEqual(d, .noEnglishSourceAvailable)
    }
    func testRememberedIdNotInCandidatesIgnored() {
        let d = InputSourcePolicy.decideToggle(currentIsKorean: true,
                                               candidates: [en, ko], rememberedEnglishID: "gone.src")
        XCTAssertEqual(d, .select(id: "en.src"))
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter InputSourcePolicyTests`
Expected: FAIL — type not found.

- [ ] **Step 3: Write minimal implementation**

`Sources/IMECursorCore/InputSourcePolicy.swift`:
```swift
import Foundation

public struct InputSourceDescriptor: Equatable {
    public let id: String
    public let languages: [String]
    public let isASCIICapable: Bool
    public init(id: String, languages: [String], isASCIICapable: Bool) {
        self.id = id
        self.languages = languages
        self.isASCIICapable = isASCIICapable
    }
}

public enum ToggleDecision: Equatable {
    case select(id: String)
    case noKoreanSourceInstalled
    case noEnglishSourceAvailable
}

public enum InputSourcePolicy {
    public static func decideToggle(
        currentIsKorean: Bool,
        candidates: [InputSourceDescriptor],
        rememberedEnglishID: String?
    ) -> ToggleDecision {
        if currentIsKorean {
            if let remembered = rememberedEnglishID,
               candidates.contains(where: { $0.id == remembered }) {
                return .select(id: remembered)
            }
            guard let english = candidates.first(where: {
                !$0.languages.contains("ko") && !$0.languages.contains("ja") && $0.isASCIICapable
            }) else {
                return .noEnglishSourceAvailable
            }
            return .select(id: english.id)
        } else {
            guard let korean = candidates.first(where: { $0.languages.contains("ko") }) else {
                return .noKoreanSourceInstalled
            }
            return .select(id: korean.id)
        }
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter InputSourcePolicyTests`
Expected: PASS (6 tests).

- [ ] **Step 5: Commit**

```bash
git add Sources/IMECursorCore/InputSourcePolicy.swift Tests/IMECursorCoreTests/InputSourcePolicyTests.swift
git commit -m "feat(core): add KO<->EN toggle decision policy"
```

---

## Task 3: ScreenClamp (pure, TDD)

**Files:**
- Create: `Sources/IMECursorCore/ScreenClamp.swift`
- Create: `Tests/IMECursorCoreTests/ScreenClampTests.swift`

**Interfaces:**
- Produces: `public enum ScreenClamp { static func clamp(origin: CGPoint, into rect: CGRect) -> CGPoint }`. Pure geometry; caller passes the proposed badge origin (offset already applied) and the target screen's frame.

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import IMECursorCore

final class ScreenClampTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    private let size = CGSize(width: 26, height: 22)

    func testUnclampedPasses() {
        let origin = CGPoint(x: 500, y: 500)
        // clamp uses badge size to keep fully inside
        let r = ScreenClamp.clamp(origin: origin, into: screen, badgeSize: size)
        XCTAssertEqual(r, origin)
    }
    func testClampsRightEdge() {
        let r = ScreenClamp.clamp(origin: CGPoint(x: 2000, y: 500), into: screen, badgeSize: size)
        XCTAssertEqual(r.x, screen.maxX - size.width, accuracy: 0.01)
    }
    func testClampsTopEdge() {
        let r = ScreenClamp.clamp(origin: CGPoint(x: 500, y: 2000), into: screen, badgeSize: size)
        XCTAssertEqual(r.y, screen.maxY - size.height, accuracy: 0.01)
    }
    func testClampsToNegativeOriginScreen() {
        let leftScreen = CGRect(x: -1600, y: 0, width: 1600, height: 900)
        let r = ScreenClamp.clamp(origin: CGPoint(x: -5000, y: -5000), into: leftScreen, badgeSize: size)
        XCTAssertEqual(r.x, leftScreen.minX, accuracy: 0.01)
        XCTAssertEqual(r.y, leftScreen.minY, accuracy: 0.01)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ScreenClampTests`
Expected: FAIL — type not found.

- [ ] **Step 3: Write minimal implementation**

`Sources/IMECursorCore/ScreenClamp.swift`:
```swift
import Foundation
import CoreGraphics

public enum ScreenClamp {
    public static func clamp(origin: CGPoint, into rect: CGRect, badgeSize: CGSize) -> CGPoint {
        let maxX = rect.maxX - badgeSize.width
        let maxY = rect.maxY - badgeSize.height
        let x = min(max(origin.x, rect.minX), maxX)
        let y = min(max(origin.y, rect.minY), maxY)
        return CGPoint(x: x, y: y)
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter ScreenClampTests`
Expected: PASS (4 tests).

- [ ] **Step 5: Commit**

```bash
git add Sources/IMECursorCore/ScreenClamp.swift Tests/IMECursorCoreTests/ScreenClampTests.swift
git commit -m "feat(core): add screen-edge clamp geometry"
```

---

## Task 4: BadgeLabel + AppConfig + ConfigStore (pure logic + UserDefaults, TDD)

**Files:**
- Create: `Sources/IMECursorCore/BadgeLabel.swift`
- Create: `Sources/IMECursorCore/AppConfig.swift`
- Create: `Tests/IMECursorCoreTests/AppConfigTests.swift`

**Interfaces:**
- Produces: `public enum BadgeLabel { static func text(for kind: ImeKind) -> String }`.
- Produces: `public struct AppConfig: Equatable` with fields + `static var defaults`; `public final class ConfigStore { init(defaults: UserDefaults); load() -> AppConfig; save(_:) }`. All keys namespaced `imecursor.*`.

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import IMECursorCore

final class AppConfigTests: XCTestCase {
    func testBadgeLabelText() {
        XCTAssertEqual(BadgeLabel.text(for: .english), "A")
        XCTAssertEqual(BadgeLabel.text(for: .korean), "한")
        XCTAssertEqual(BadgeLabel.text(for: .japanese), "あ")
        XCTAssertEqual(BadgeLabel.text(for: .other), "")
    }
    func testDefaultsMatchSpec() {
        let d = AppConfig.defaults
        XCTAssertTrue(d.showBadge)
        XCTAssertTrue(d.showKorean)
        XCTAssertTrue(d.playSounds)
        XCTAssertEqual(d.hotKeyCode, 40)                 // kVK_ANSI_K
        XCTAssertEqual(d.hotKeyModifiers, 4096 | 2048)   // controlKey | optionKey
        XCTAssertFalse(d.launchAtLogin)
    }
    func testRoundTripThroughUserDefaults() {
        let suite = UserDefaults(suiteName: "imecursor.test")!
        suite.removePersistentDomain(forName: "imecursor.test")
        let store = ConfigStore(defaults: suite)
        var c = AppConfig.defaults
        c.showBadge = false
        c.playKoreanSound = false
        c.hotKeyCode = 0
        store.save(c)
        let loaded = store.load()
        XCTAssertEqual(loaded, c)
    }
    func testLoadWithoutSavedValuesReturnsDefaults() {
        let suite = UserDefaults(suiteName: "imecursor.test.empty")!
        suite.removePersistentDomain(forName: "imecursor.test.empty")
        let store = ConfigStore(defaults: suite)
        XCTAssertEqual(store.load(), AppConfig.defaults)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter AppConfigTests`
Expected: FAIL — types not found.

- [ ] **Step 3: Write minimal implementation**

`Sources/IMECursorCore/BadgeLabel.swift`:
```swift
import Foundation

public enum BadgeLabel {
    public static func text(for kind: ImeKind) -> String {
        switch kind {
        case .english: return "A"
        case .korean: return "한"
        case .japanese: return "あ"
        case .other: return ""
        }
    }
}
```

`Sources/IMECursorCore/AppConfig.swift`:
```swift
import Foundation

public struct AppConfig: Equatable {
    public var showBadge: Bool
    public var showEnglish: Bool
    public var showKorean: Bool
    public var showJapanese: Bool
    public var playSounds: Bool
    public var playEnglishSound: Bool
    public var playKoreanSound: Bool
    public var playJapaneseSound: Bool
    public var showTrayState: Bool
    public var hotKeyCode: UInt32
    public var hotKeyModifiers: UInt32
    public var launchAtLogin: Bool

    public static var defaults: AppConfig {
        AppConfig(
            showBadge: true,
            showEnglish: true, showKorean: true, showJapanese: true,
            playSounds: true,
            playEnglishSound: true, playKoreanSound: true, playJapaneseSound: true,
            showTrayState: true,
            hotKeyCode: 40,
            hotKeyModifiers: 4096 | 2048,
            launchAtLogin: false
        )
    }
}

public final class ConfigStore {
    private let defaults: UserDefaults
    public init(defaults: UserDefaults) { self.defaults = defaults }

    public func load() -> AppConfig {
        let d = defaults
        return AppConfig(
            showBadge: d.bool(forKey: "imecursor.showBadge"),
            showEnglish: d.bool(forKey: "imecursor.showEnglish"),
            showKorean: d.bool(forKey: "imecursor.showKorean"),
            showJapanese: d.bool(forKey: "imecursor.showJapanese"),
            playSounds: d.bool(forKey: "imecursor.playSounds"),
            playEnglishSound: d.bool(forKey: "imecursor.playEnglishSound"),
            playKoreanSound: d.bool(forKey: "imecursor.playKoreanSound"),
            playJapaneseSound: d.bool(forKey: "imecursor.playJapaneseSound"),
            showTrayState: d.bool(forKey: "imecursor.showTrayState"),
            hotKeyCode: UInt32(d.integer(forKey: "imecursor.hotKeyCode")),
            hotKeyModifiers: UInt32(d.integer(forKey: "imecursor.hotKeyModifiers")),
            launchAtLogin: d.bool(forKey: "imecursor.launchAtLogin")
        )
    }

    public func save(_ c: AppConfig) {
        defaults.set(c.showBadge, forKey: "imecursor.showBadge")
        defaults.set(c.showEnglish, forKey: "imecursor.showEnglish")
        defaults.set(c.showKorean, forKey: "imecursor.showKorean")
        defaults.set(c.showJapanese, forKey: "imecursor.showJapanese")
        defaults.set(c.playSounds, forKey: "imecursor.playSounds")
        defaults.set(c.playEnglishSound, forKey: "imecursor.playEnglishSound")
        defaults.set(c.playKoreanSound, forKey: "imecursor.playKoreanSound")
        defaults.set(c.playJapaneseSound, forKey: "imecursor.playJapaneseSound")
        defaults.set(c.showTrayState, forKey: "imecursor.showTrayState")
        defaults.set(Int(c.hotKeyCode), forKey: "imecursor.hotKeyCode")
        defaults.set(Int(c.hotKeyModifiers), forKey: "imecursor.hotKeyModifiers")
        defaults.set(c.launchAtLogin, forKey: "imecursor.launchAtLogin")
    }
}
```

Note: `UserDefaults.bool` returns `false` for unset keys, which matches all-`true` defaults **except** `launchAtLogin` (default `false`) — correct. For booleans defaulting to `true`, registering defaults is cleaner; the next step fixes this so an unset store returns `AppConfig.defaults`.

- [ ] **Step 4: Register defaults so unset keys return `true` where required**

Replace the `load()` body's first line with registration in `init`:

Edit `Sources/IMECursorCore/AppConfig.swift` `init`:
```swift
    public init(defaults: UserDefaults) {
        self.defaults = defaults
        defaults.register(defaults: [
            "imecursor.showBadge": true,
            "imecursor.showEnglish": true,
            "imecursor.showKorean": true,
            "imecursor.showJapanese": true,
            "imecursor.playSounds": true,
            "imecursor.playEnglishSound": true,
            "imecursor.playKoreanSound": true,
            "imecursor.playJapaneseSound": true,
            "imecursor.showTrayState": true,
            "imecursor.hotKeyCode": 40,
            "imecursor.hotKeyModifiers": 4096 | 2048,
            "imecursor.launchAtLogin": false,
        ])
    }
```

- [ ] **Step 5: Run test to verify it passes**

Run: `swift test --filter AppConfigTests`
Expected: PASS (4 tests).

- [ ] **Step 6: Run full core suite**

Run: `swift test`
Expected: PASS (all Core tests).

- [ ] **Step 7: Commit**

```bash
git add Sources/IMECursorCore/BadgeLabel.swift Sources/IMECursorCore/AppConfig.swift Tests/IMECursorCoreTests/AppConfigTests.swift
git commit -m "feat(core): add badge labels + AppConfig/ConfigStore"
```

---

## Task 5: App target skeleton (builds `IMECursor.app`)

**Files:**
- Create: `Sources/IMECursor/main.swift`
- Create: `Sources/IMECursor/AppDelegate.swift`
- Create: `build.sh`
- Create: `Sources/IMECursor/Info.plist` (copied into bundle by build.sh)

**Interfaces:**
- Produces: a launching `IMECursor.app` (LSUIElement) with a minimal menu bar item. No behavior yet beyond "appears and quits cleanly."
- This task ALSO adds the `IMECursor` executable target to `Package.swift` (deferred from Task 1) and loads `AppConfig` in the AppDelegate so later tasks (6–10) have `config` available.

- [ ] **Step 0: Add the executable target to Package.swift**

In `Package.swift`, add to the `targets:` array (after the testTarget), keeping the closing `]`:
```swift
        ,
        .executableTarget(
            name: "IMECursor",
            dependencies: ["IMECursorCore"],
            path: "Sources/IMECursor",
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
            ]
        )
```

- [ ] **Step 1: Write main.swift**

`Sources/IMECursor/main.swift`:
```swift
import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
```

- [ ] **Step 2: Write a minimal AppDelegate**

`Sources/IMECursor/AppDelegate.swift`:
```swift
import AppKit
import IMECursorCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    var configStore: ConfigStore!
    var config: AppConfig!

    func applicationDidFinishLaunching(_ notification: Notification) {
        configStore = ConfigStore(defaults: .standard)
        config = configStore.load()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.title = "IME"
        let menu = NSMenu()
        menu.addItem(withTitle: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
        NSLog("[IMECursor] launched")
    }
}
```

- [ ] **Step 3: Write Info.plist**

`Sources/IMECursor/Info.plist`:
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>IMECursor</string>
    <key>CFBundleIdentifier</key><string>com.acc0mplish.IMECursor</string>
    <key>CFBundleName</key><string>IMECursor</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0.0</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
```

- [ ] **Step 4: Write build.sh**

`build.sh`:
```bash
#!/bin/bash
set -euo pipefail

APP="IMECursor.app"
swift test
swift build -c release

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources"
cp .build/release/IMECursor "$APP/Contents/MacOS/"
cp assets/IME*.wav "$APP/Contents/Resources/"
cp Sources/IMECursor/Info.plist "$APP/Contents/"

echo "Built: $APP"
```

Then: `chmod +x build.sh`

- [ ] **Step 5: Build and run**

Run: `./build.sh && open IMECursor.app`
Expected: console log `[IMECursor] launched`; a menu bar item titled "IME" appears with a Quit menu; Dock icon does NOT appear. Quit from the menu.

If build fails on `setActivationPolicy`/`statusItem` — confirm `import AppKit` present and target is `.executableTarget`.

- [ ] **Step 6: Commit**

```bash
git add Sources/IMECursor/main.swift Sources/IMECursor/AppDelegate.swift Sources/IMECursor/Info.plist build.sh
git commit -m "feat(app): IMECursor.app skeleton with menu bar item"
```

---

## Task 6: InputSourceMonitor + InputSourceSwitcher + TISBridge (TIS glue)

**Files:**
- Create: `Sources/IMECursor/TISBridge.swift`
- Create: `Sources/IMECursor/InputSourceMonitor.swift`
- Create: `Sources/IMECursor/InputSourceSwitcher.swift`
- Modify: `Sources/IMECursor/AppDelegate.swift`

**Interfaces:**
- Consumes: `IMECursorCore` (`ImeKind`, `InputSourceDescriptor`, `InputSourcePolicy`, `ToggleDecision`).
- Produces:
  - `InputSourceMonitor`: `init(); var onChange: ((ImeKind) -> Void)?; var current: ImeKind; func start(); func stop()`.
  - `InputSourceSwitcher`: `init(); func toggle() -> ToggleDecision` (performs `TISSelectInputSource`).
- Verified by integration (manual), not unit test (changes system input state).

- [ ] **Step 1: Write TISBridge.swift**

```swift
import Carbon
import IMECursorCore

enum TISBridge {
    static func currentDescriptor() -> InputSourceDescriptor? {
        guard let unmanaged = TISCopyCurrentKeyboardLayoutInputSource() else { return nil }
        return descriptor(unmanaged.takeRetainedValue())
    }

    static func enabledDescriptors() -> [InputSourceDescriptor] {
        guard let unmanaged = TISCreateInputSourceList(nil, false) else { return [] }
        let list = unmanaged.takeRetainedValue() as? [TISInputSource] ?? []
        return list.compactMap { descriptor($0) }
    }

    static func selectSource(id: String) -> OSStatus {
        guard let unmanaged = TISCreateInputSourceList(nil, false) else { return -1 }
        let list = unmanaged.takeRetainedValue() as? [TISInputSource] ?? []
        guard let target = list.first(where: { descriptor($0)?.id == id }) else { return -2 }
        return TISSelectInputSource(target)
    }

    private static func descriptor(_ source: TISInputSource) -> InputSourceDescriptor? {
        let id = stringProperty(source, kTISPropertyInputSourceID)
        let langs = arrayProperty(source, kTISPropertyInputSourceLanguages)
        let ascii = boolProperty(source, kTISPropertyInputSourceIsASCIICapable)
        guard let id else { return nil }
        return InputSourceDescriptor(id: id, languages: langs, isASCIICapable: ascii)
    }

    private static func stringProperty(_ s: TISInputSource, _ key: CFString) -> String? {
        guard let ptr = TISGetInputSourceProperty(s, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
    }
    private static func arrayProperty(_ s: TISInputSource, _ key: CFString) -> [String] {
        guard let ptr = TISGetInputSourceProperty(s, key) else { return [] }
        return (Unmanaged<CFArray>.fromOpaque(ptr).takeUnretainedValue() as? [String]) ?? []
    }
    private static func boolProperty(_ s: TISInputSource, _ key: CFString) -> Bool {
        guard let ptr = TISGetInputSourceProperty(s, key) else { return false }
        return (Unmanaged<CFBoolean>.fromOpaque(ptr).takeUnretainedValue() as? Bool) ?? false
    }
}
```

- [ ] **Step 2: Write InputSourceMonitor.swift**

```swift
import Carbon
import IMECursorCore

final class InputSourceMonitor {
    var onChange: ((ImeKind) -> Void)?
    private(set) var current: ImeKind = .english
    private var observer: Unmanaged<CFString>?

    func start() {
        current = readCurrent()
        onChange?(current)
        let center = CFNotificationCenterGetDistributedCenter()
        let name = "com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged" as CFString
        // observer self pointer
        CFNotificationCenterAddObserver(
            center, Unmanaged.passUnretained(self).toOpaque(), { _, observer, _, _, _ in
                guard let observer else { return }
                let me = Unmanaged<InputSourceMonitor>.fromOpaque(observer).takeUnretainedValue()
                let next = me.readCurrent()
                if next != me.current {
                    me.current = next
                    me.onChange?(next)
                }
            },
            name, nil, .deliverImmediately)
    }

    func stop() {
        CFNotificationCenterRemoveEveryObserver(
            CFNotificationCenterGetDistributedCenter(),
            Unmanaged.passUnretained(self).toOpaque())
    }

    func readCurrent() -> ImeKind {
        guard let desc = TISBridge.currentDescriptor() else { return .english }
        return ImeKind(languages: desc.languages)
    }
}
```

- [ ] **Step 3: Write InputSourceSwitcher.swift**

```swift
import Carbon
import IMECursorCore

final class InputSourceSwitcher {
    private var rememberedEnglishID: String?

    @discardableResult
    func toggle() -> ToggleDecision {
        guard let current = TISBridge.currentDescriptor() else {
            return .noEnglishSourceAvailable
        }
        let candidates = TISBridge.enabledDescriptors()
        let currentIsKorean = current.languages.contains("ko")

        // Remember the English source whenever we observe one active.
        if !currentIsKorean {
            rememberedEnglishID = current.id
        }

        let decision = InputSourcePolicy.decideToggle(
            currentIsKorean: currentIsKorean,
            candidates: candidates,
            rememberedEnglishID: rememberedEnglishID)

        if case .select(let id) = decision {
            let status = TISBridge.selectSource(id: id)
            NSLog("[IMECursor] select \(id) status=\(status)")
        } else {
            NSLog("[IMECursor] toggle decision: \(decision)")
        }
        return decision
    }
}
```

- [ ] **Step 4: Wire into AppDelegate (logging only)**

Replace `Sources/IMECursor/AppDelegate.swift` body of `applicationDidFinishLaunching` to add:
```swift
        let monitor = InputSourceMonitor()
        let switcher = InputSourceSwitcher()
        monitor.onChange = { kind in NSLog("[IMECursor] input source -> \(kind.rawValue)") }
        monitor.start()
        // store as properties so they are retained:
        self.inputMonitor = monitor
        self.inputSwitcher = switcher
```
Add properties to the class:
```swift
    private var inputMonitor: InputSourceMonitor!
    private var inputSwitcher: InputSourceSwitcher!
```

- [ ] **Step 5: Build and verify integration**

Run: `./build.sh && open IMECursor.app`
Expected: console logs `[IMECursor] input source -> english` (or current). Switch the system input source via the macOS menubar; console should log the change (`-> korean` / `-> english`).

- [ ] **Step 6: Verify TISSelectInputSource works (acceptance probe)**

Temporarily call `switcher.toggle()` once at launch (e.g., add `DispatchQueue.main.asyncAfter(deadline: .now()+3) { self.inputSwitcher.toggle() }`). Run the app. Within 3s the system input source must visibly switch in the macOS menubar. Remove the probe line afterward.

Expected: menubar input source flips; console logs `select ... status=0`.

- [ ] **Step 7: Commit**

```bash
git add Sources/IMECursor/TISBridge.swift Sources/IMECursor/InputSourceMonitor.swift Sources/IMECursor/InputSourceSwitcher.swift Sources/IMECursor/AppDelegate.swift
git commit -m "feat(app): TIS input source monitor + KO/EN switcher"
```

---

## Task 7: BadgePanel + BadgeView + CursorTracker (floating cursor badge)

**Files:**
- Create: `Sources/IMECursor/BadgePanel.swift`
- Create: `Sources/IMECursor/CursorTracker.swift`
- Modify: `Sources/IMECursor/AppDelegate.swift`

**Interfaces:**
- Consumes: `IMECursorCore` (`ScreenClamp`, `BadgeLabel`, `ImeKind`).
- Produces:
  - `BadgePanelController`: `init(); func show(); func hide(); func setVisible(_ b: Bool); var onClick: (() -> Void)?; func update(kind: ImeKind)`.
  - `CursorTracker`: `init(panel: BadgePanelController); func start(); func stop()`.

- [ ] **Step 1: Write BadgePanel.swift**

```swift
import AppKit
import IMECursorCore

private final class BadgeView: NSView {
    var text: String = "" { didSet { needsDisplay = true } }
    var color: NSColor = NSColor(calibratedRed: 0.15, green: 0.39, blue: 0.92, alpha: 1.0)
    var onClick: (() -> Void)?

    override var acceptsFirstMouse: Bool { true }
    override func mouseUp(with event: NSEvent) { onClick?() }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
        color.setFill()
        path.fill()
        let attr: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attr)
        let origin = NSPoint(x: (bounds.width - size.width) / 2,
                             y: (bounds.height - size.height) / 2)
        (text as NSString).draw(at: origin, withAttributes: attr)
    }
}

final class BadgePanelController {
    static let size = CGSize(width: 26, height: 22)
    private let panel: NSPanel
    private let view = BadgeView()

    var onClick: (() -> Void)? {
        get { view.onClick }
        set { view.onClick = newValue }
    }

    init() {
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: BadgePanelController.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary]
        panel.hidesOnDeactivate = false
        view.frame = NSRect(origin: .zero, size: BadgePanelController.size)
        panel.contentView = view
    }

    func setVisible(_ visible: Bool) {
        if visible { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
    }
    func show() { setVisible(true) }
    func hide() { setVisible(false) }

    func update(kind: ImeKind) {
        view.text = BadgeLabel.text(for: kind)
        switch kind {
        case .korean: view.color = NSColor(calibratedRed: 0.15, green: 0.39, blue: 0.92, alpha: 1.0)
        case .japanese: view.color = NSColor(calibratedRed: 0.49, green: 0.23, blue: 0.93, alpha: 1.0)
        case .english: view.color = NSColor(calibratedRed: 0.33, green: 0.33, blue: 0.33, alpha: 1.0)
        case .other: view.color = NSColor(calibratedRed: 0.5, green: 0.5, blue: 0.5, alpha: 1.0)
        }
    }

    func setOrigin(_ origin: NSPoint) {
        panel.setFrameOrigin(origin)
    }
}
```

- [ ] **Step 2: Write CursorTracker.swift**

```swift
import AppKit
import IMECursorCore

final class CursorTracker {
    private let panel: BadgePanelController
    private var timer: Timer?

    init(panel: BadgePanelController) { self.panel = panel }

    func start() {
        let t = Timer(timeInterval: 1.0/30.0, repeats: true) { [weak self] _ in
            self?.reposition()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // Offset: right of and below the cursor (AppKit uses bottom-left origin, so
    // "below" = smaller y). Clamped to the screen that contains the cursor.
    private func reposition() {
        let cursor = NSEvent.mouseLocation
        guard let containing = NSScreen.screens.first(where: { $0.frame.contains(cursor) }) ?? NSScreen.main else { return }
        let proposed = CGPoint(x: cursor.x + 18, y: cursor.y - 18 - BadgePanelController.size.height)
        let clamped = ScreenClamp.clamp(origin: proposed, into: containing.frame, badgeSize: BadgePanelController.size)
        panel.setOrigin(clamped)
    }
}
```

- [ ] **Step 3: Wire into AppDelegate**

Add properties and instantiation in `applicationDidFinishLaunching`:
```swift
    private var badge: BadgePanelController!
    private var tracker: CursorTracker!
```
```swift
        let badge = BadgePanelController()
        let tracker = CursorTracker(panel: badge)
        badge.update(kind: monitor.current)
        badge.onClick = { [weak self] in self?.inputSwitcher.toggle() }
        badge.show()
        tracker.start()
        // update badge when input source changes:
        monitor.onChange = { [weak badge] kind in
            NSLog("[IMECursor] input source -> \(kind.rawValue)")
            badge?.update(kind: kind)
        }
        self.badge = badge
        self.tracker = tracker
```

- [ ] **Step 4: Build and verify**

Run: `./build.sh && open IMECursor.app`
Expected: a small badge (`A` / `한`) appears to the lower-right of the cursor and follows it across the screen and across monitors. Clicking the badge switches the input source (menubar reflects it; badge label + console log update). The active text field under the cursor keeps focus (typing continues without reactivation).

If the badge steals focus on click, confirm `styleMask` includes `.nonactivatingPanel` and `canBecomeKey` is false (NSPanel default for nonactivatingPanel).

- [ ] **Step 5: Commit**

```bash
git add Sources/IMECursor/BadgePanel.swift Sources/IMECursor/CursorTracker.swift Sources/IMECursor/AppDelegate.swift
git commit -m "feat(app): floating cursor-following badge with click-to-toggle"
```

---

## Task 8: HotKeyManager (Carbon global hotkey ⌃⌥K)

**Files:**
- Create: `Sources/IMECursor/HotKeyManager.swift`
- Modify: `Sources/IMECursor/AppDelegate.swift`

**Interfaces:**
- Produces: `final class HotKeyManager { init(); func register(keyCode: UInt32, modifiers: UInt32); func unregister(); var onTrigger: (() -> Void)? }`.

- [ ] **Step 1: Write HotKeyManager.swift**

```swift
import Carbon

final class HotKeyManager {
    var onTrigger: (() -> Void)?
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    func register(keyCode: UInt32, modifiers: UInt32) {
        unregister()
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            let me = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            me.onTrigger?()
            return noErr
        }, 1, &spec, selfPtr, &handlerRef)

        let hotKeyId = EventHotKeyID(signature: OSType(0x494D4563), id: UInt32(1))  // 'IMEc'
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyId,
                                         GetApplicationEventTarget(), 0, &hotKeyRef)
        NSLog("[IMECursor] hotkey register status=\(status)")
    }

    func unregister() {
        if let ref = hotKeyRef { UnregisterEventHotKey(ref); hotKeyRef = nil }
        if let ref = handlerRef { RemoveEventHandler(ref); handlerRef = nil }
    }

    deinit { unregister() }
}
```

- [ ] **Step 2: Wire into AppDelegate**

Add property + register:
```swift
    private var hotkey: HotKeyManager!
```
In `applicationDidFinishLaunching`:
```swift
        let hotkey = HotKeyManager()
        hotkey.onTrigger = { [weak self] in self?.toggleBadgeVisibility() }
        hotkey.register(keyCode: config.hotKeyCode, modifiers: config.hotKeyModifiers)
        self.hotkey = hotkey
```
Add method:
```swift
    func toggleBadgeVisibility() {
        badgeVisible.toggle()
        badge.setVisible(badgeVisible)
        NSLog("[IMECursor] badge visible=\(badgeVisible)")
    }
```
Add property `private var badgeVisible: Bool = true` and load initial from config in `applicationDidFinishLaunching`:
```swift
        badgeVisible = config.showBadge
        badge.setVisible(badgeVisible)
```
(`config` is loaded in Task 5's AppDelegate, available here.)

- [ ] **Step 3: Build and verify**

Run: `./build.sh && open IMECursor.app`
Expected: pressing `⌃⌥K` anywhere (even while another app is focused) toggles the badge on/off; console logs `badge visible=true/false`. No permission prompt appears.

If nothing happens, check console for `hotkey register status=0`; non-zero means a conflict — change the default to e.g. `⌃⌥J` (keyCode 38) and retry.

- [ ] **Step 4: Commit**

```bash
git add Sources/IMECursor/HotKeyManager.swift Sources/IMECursor/AppDelegate.swift
git commit -m "feat(app): global Carbon hotkey ⌃⌥K to toggle badge"
```

---

## Task 9: StatusItemController + ConfigStore wiring

**Files:**
- Create: `Sources/IMECursor/StatusItemController.swift`
- Modify: `Sources/IMECursor/AppDelegate.swift`

**Interfaces:**
- Consumes: `IMECursorCore` (`AppConfig`, `BadgeLabel`, `ImeKind`).
- Produces: `final class StatusItemController { init(); func update(kind: ImeKind); var onToggleInput: (()->Void)?; var onToggleBadge: (()->Void)?; var onToggleSound: (()->Void)?; var onShowSettings: (()->Void)?; var onAbout: (()->Void)? }`.

- [ ] **Step 1: Write StatusItemController.swift**

```swift
import AppKit
import IMECursorCore

final class StatusItemController {
    private let item: NSStatusItem
    private var lastKind: ImeKind = .english

    var onToggleInput: (() -> Void)?
    var onToggleBadge: (() -> Void)?
    var onToggleSound: (() -> Void)?
    var onShowSettings: (() -> Void)?

    init() {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(click(_:))
        rebuildMenu()
    }

    func update(kind: ImeKind) {
        lastKind = kind
        item.button?.title = BadgeLabel.text(for: kind)
        item.button?.image = nil
    }

    @objc private func click(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.clickCount ?? 1 >= 2 {
            onToggleSound?()
        } else {
            rebuildMenu()
            item.menu?.popUp(positioning: nil, at: .zero, in: sender)
        }
    }

    private func rebuildMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "배지 보이기/숨기기", action: #selector(doBadge), keyEquivalent: "").target = self
        menu.addItem(withTitle: "한영전환", action: #selector(doInput), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "소리 재생", action: #selector(doSound), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "설정", action: #selector(doSettings), keyEquivalent: "").target = self
        menu.addItem(withTitle: "정보", action: #selector(doAbout), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "종료", action: #selector(doQuit), keyEquivalent: "q").target = self
        item.menu = menu
    }

    @objc private func doBadge() { onToggleBadge?() }
    @objc private func doInput() { onToggleInput?() }
    @objc private func doSound() { onToggleSound?() }
    @objc private func doSettings() { onShowSettings?() }
    @objc private func doAbout() {
        let alert = NSAlert()
        alert.messageText = "IMECursor"
        alert.informativeText = "macOS IME 커서 배지. ⌃⌥K: 배지 토글, 배지 클릭: 한영전환."
        alert.runModal()
    }
    @objc private func doQuit() { NSApp.terminate(nil) }
}
```

- [ ] **Step 2: Wire StatusItemController into AppDelegate**

`configStore` and `config` already exist (added in Task 5). Add only the status property:
```swift
    private var status: StatusItemController!
```
Replace the existing `statusItem` setup with:
```swift
        let status = StatusItemController()
        status.update(kind: .english)
        status.onToggleBadge = { [weak self] in self?.toggleBadgeVisibility() }
        status.onToggleInput = { [weak self] in self?.inputSwitcher.toggle() }
        status.onToggleSound = { [weak self] in
            self?.config.playSounds.toggle()
            if let c = self?.config { self?.configStore.save(c) }
        }
        status.onShowSettings = { /* Task 10 */ }
        self.status = status
```
Remove the old minimal `statusItem` property/menu code from Task 5. Ensure `toggleBadgeVisibility()` also persists: append inside it
```swift
        config.showBadge = badgeVisible
        configStore.save(config)
```
Wire monitor onChange to also `status.update(kind:)`:
```swift
        monitor.onChange = { [weak self] kind in
            NSLog("[IMECursor] input source -> \(kind.rawValue)")
            self?.badge.update(kind: kind)
            self?.status.update(kind: kind)
        }
```
And pass config to hotkey: `hotkey.register(keyCode: config.hotKeyCode, modifiers: config.hotKeyModifiers)`.

- [ ] **Step 3: Build and verify**

Run: `./build.sh && open IMECursor.app`
Expected: menu bar item shows current letter (`A`/`한`). Menu items: 배지 보이기/숨기기 (toggles badge), 한영전환 (switches input), 소리 재생 (toggle, wired in Task 11), 설정 (no-op until Task 10), 정보 (alert), 종료. Double-click status icon → toggles sound flag (no sound yet).

- [ ] **Step 4: Commit**

```bash
git add Sources/IMECursor/StatusItemController.swift Sources/IMECursor/AppDelegate.swift
git commit -m "feat(app): menu bar status item + config wiring"
```

---

## Task 10: SoundPlayer (bundle WAV playback)

**Files:**
- Create: `Sources/IMECursor/SoundPlayer.swift`
- Modify: `Sources/IMECursor/AppDelegate.swift`

**Interfaces:**
- Consumes: `IMECursorCore` (`AppConfig`, `ImeKind`).
- Produces: `final class SoundPlayer { init(config: AppConfig); func play(for kind: ImeKind) }`.

- [ ] **Step 1: Write SoundPlayer.swift**

```swift
import AppKit
import IMECursorCore

final class SoundPlayer {
    private var config: AppConfig
    private let englishSound: NSSound?
    private let koreanSound: NSSound?
    private let japaneseSound: NSSound?

    init(config: AppConfig) {
        self.config = config
        self.englishSound = Self.load("IMEE")
        self.koreanSound = Self.load("IMEK")
        self.japaneseSound = Self.load("IMEJ")
    }

    func updateConfig(_ c: AppConfig) { self.config = c }

    func play(for kind: ImeKind) {
        guard config.playSounds else { return }
        let sound: NSSound?
        let enabled: Bool
        switch kind {
        case .english: sound = englishSound; enabled = config.playEnglishSound
        case .korean: sound = koreanSound; enabled = config.playKoreanSound
        case .japanese: sound = japaneseSound; enabled = config.playJapaneseSound
        case .other: return
        }
        guard enabled else { return }
        sound?.play()
    }

    private static func load(_ name: String) -> NSSound? {
        if let url = Bundle.main.url(forResource: name, withExtension: "wav") {
            return NSSound(contentsOf: url)
        }
        return nil
    }
}
```

- [ ] **Step 2: Wire into AppDelegate**

Add property:
```swift
    private var sounds: SoundPlayer!
```
In `applicationDidFinishLaunching` after config load:
```swift
        sounds = SoundPlayer(config: config)
```
In `monitor.onChange`, play sound on change:
```swift
            self?.badge.update(kind: kind)
            self?.status.update(kind: kind)
            self?.sounds.play(for: kind)
```
Update `onToggleSound` to refresh player config:
```swift
        status.onToggleSound = { [weak self] in
            self?.config.playSounds.toggle()
            if let c = self?.config {
                self?.configStore.save(c)
                self?.sounds.updateConfig(c)
            }
        }
```

- [ ] **Step 3: Build and verify**

Run: `./build.sh && open IMECursor.app`
Expected: switching the input source (via badge click or menubar) plays the matching WAV from the bundle's `Resources/`. Toggling "소리 재생" off mutes subsequent switches.

- [ ] **Step 4: Commit**

```bash
git add Sources/IMECursor/SoundPlayer.swift Sources/IMECursor/AppDelegate.swift
git commit -m "feat(app): play bundle WAV on input source change"
```

---

## Task 11: SettingsWindowController

**Files:**
- Create: `Sources/IMECursor/SettingsWindowController.swift`
- Modify: `Sources/IMECursor/AppDelegate.swift`

**Interfaces:**
- Produces: `final class SettingsWindowController { init(config: AppConfig); var onSave: ((AppConfig) -> Void)?; func show() }`.

- [ ] **Step 1: Write SettingsWindowController.swift**

```swift
import AppKit
import IMECursorCore

final class SettingsWindowController {
    private var config: AppConfig
    var onSave: ((AppConfig) -> Void)?
    private weak var window: NSWindow?

    init(config: AppConfig) { self.config = config }

    func show() {
        if let window { window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); return }
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 360),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "IMECursor 설정"
        let view = NSStackView(frame: w.contentView!.bounds)
        view.orientation = .vertical
        view.alignment = .leading
        view.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        view.spacing = 10

        let toggles: [(String, Bool, (Bool) -> Void)] = [
            ("배지 표시", config.showBadge, { self.config.showBadge = $0 }),
            ("영문 표시", config.showEnglish, { self.config.showEnglish = $0 }),
            ("한글 표시", config.showKorean, { self.config.showKorean = $0 }),
            ("일본어 표시", config.showJapanese, { self.config.showJapanese = $0 }),
            ("전체 소리", config.playSounds, { self.config.playSounds = $0 }),
            ("영문 전환음", config.playEnglishSound, { self.config.playEnglishSound = $0 }),
            ("한글 전환음", config.playKoreanSound, { self.config.playKoreanSound = $0 }),
            ("일본어 전환음", config.playJapaneseSound, { self.config.playJapaneseSound = $0 }),
            ("메뉴바 언어 표시", config.showTrayState, { self.config.showTrayState = $0 }),
            ("로그인 시 실행", config.launchAtLogin, { self.config.launchAtLogin = $0 }),
        ]
        for (title, on, setter) in toggles {
            let btn = NSButton(checkboxWithTitle: title, target: self, action: #selector(toggle(_:)))
            btn.state = on ? .on : .off
            btn.tag = toggles.firstIndex(where: { $0.0 == title }) ?? 0
            view.addArrangedSubview(btn)
        }
        let close = NSButton(title: "확인", target: self, action: #selector(saveAndClose))
        view.addArrangedSubview(close)

        w.contentView = view
        w.center()
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = w
    }

    @objc private func toggle(_ sender: NSButton) {
        // tag maps to a closure via a parallel array
        let map: [(Bool) -> Void] = [
            { self.config.showBadge = $0 },
            { self.config.showEnglish = $0 },
            { self.config.showKorean = $0 },
            { self.config.showJapanese = $0 },
            { self.config.playSounds = $0 },
            { self.config.playEnglishSound = $0 },
            { self.config.playKoreanSound = $0 },
            { self.config.playJapaneseSound = $0 },
            { self.config.showTrayState = $0 },
            { self.config.launchAtLogin = $0 },
        ]
        map[Int(sender.tag)](sender.state == .on)
    }

    @objc private func saveAndClose() {
        onSave?(config)
        window?.close()
    }
}
```

Note: hotkey editing is intentionally omitted from the UI in v1 (configurable by editing `UserDefaults` directly; default `⌃⌥K`). The spec allows this; document it in the README.

- [ ] **Step 2: Wire into AppDelegate**

Add property:
```swift
    private var settings: SettingsWindowController!
```
In `applicationDidFinishLaunching`:
```swift
        settings = SettingsWindowController(config: config)
        settings.onSave = { [weak self] newConfig in
            guard let self else { return }
            self.config = newConfig
            self.configStore.save(newConfig)
            self.sounds.updateConfig(newConfig)
            self.badge.setVisible(newConfig.showBadge)
            self.badgeVisible = newConfig.showBadge
        }
```
Wire `status.onShowSettings = { [weak self] in self?.settings.show() }`.

- [ ] **Step 3: Build and verify**

Run: `./build.sh && open IMECursor.app`
Expected: Settings window opens from 메뉴 → 설정, shows checkboxes reflecting current config, 확인 saves (verify by toggling e.g. "전체 소리" off, confirming muting persists after Quit+reopen).

- [ ] **Step 4: Commit**

```bash
git add Sources/IMECursor/SettingsWindowController.swift Sources/IMECursor/AppDelegate.swift
git commit -m "feat(app): settings window (toggles + login-at-login)"
```

---

## Task 12: SingleInstance + LoginItem (SMAppService)

**Files:**
- Create: `Sources/IMECursor/SingleInstance.swift`
- Create: `Sources/IMECursor/LoginItem.swift`
- Modify: `Sources/IMECursor/main.swift`, `Sources/IMECursor/AppDelegate.swift`

**Interfaces:**
- Produces:
  - `final class SingleInstance { init(); func acquire() -> Bool }` (flock-based; posts nothing — second instance just prints + exits).
  - `enum LoginItem { static func setEnabled(_ b: Bool) }`.

- [ ] **Step 1: Write SingleInstance.swift**

```swift
import Foundation
import Darwin

final class SingleInstance {
    private var fd: Int32 = -1

    func acquire() -> Bool {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("IMECursor", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let path = dir.appendingPathComponent("single.lock").path
        fd = open(path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else { return true } // fail-open
        return flock(fd, LOCK_EX | LOCK_NB) == 0
    }
}
```

- [ ] **Step 2: Write LoginItem.swift**

```swift
import ServiceManagement

enum LoginItem {
    static func setEnabled(_ enabled: Bool) {
        do {
            let service = SMAppService.mainApp
            if enabled {
                if service.status != .enabled { try service.register() }
            } else {
                if service.status == .enabled { try service.unregister() }
            }
        } catch {
            NSLog("[IMECursor] login item error: \(error)")
        }
    }
}
```

Note: `SMAppService.mainApp.register()` requires the app to be launched from a proper `.app` bundle (which `build.sh` produces). Unsigned dev builds may fail; the `catch` logs and continues. Document in README.

- [ ] **Step 3: Wire SingleInstance into main.swift**

Replace `Sources/IMECursor/main.swift`:
```swift
import AppKit

let lock = SingleInstance()
if !lock.acquire() {
    fputs("IMECursor already running.\n", stderr)
    exit(0)
}
_ = lock // keep alive for process lifetime

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
```

- [ ] **Step 4: Wire LoginItem into AppDelegate settings save**

In the `settings.onSave` closure, after saving config:
```swift
            LoginItem.setEnabled(newConfig.launchAtLogin)
```
Also apply on launch in `applicationDidFinishLaunching` (best-effort):
```swift
        if config.launchAtLogin { LoginItem.setEnabled(true) }
```

- [ ] **Step 5: Build and verify**

Run: `./build.sh && open IMECursor.app && sleep 1 && open IMECursor.app`
Expected: first instance runs; second launch prints `IMECursor already running.` to stderr and exits immediately (single menu bar item remains).

Toggle "로그인 시 실행" in Settings → System Settings → General → Login Items shows IMECursor (or a logged error for unsigned builds).

- [ ] **Step 6: Commit**

```bash
git add Sources/IMECursor/SingleInstance.swift Sources/IMECursor/LoginItem.swift Sources/IMECursor/main.swift Sources/IMECursor/AppDelegate.swift
git commit -m "feat(app): single instance lock + SMAppService login item"
```

---

## Task 13: Final wire-up reconciliation + remote acceptance test + docs

**Files:**
- Modify: `Sources/IMECursor/AppDelegate.swift` (full reconcile of all wiring)
- Modify: `README.md` (append macOS section)

- [ ] **Step 1: Reconcile AppDelegate**

Read `Sources/IMECursor/AppDelegate.swift` end-to-end. Confirm exactly one `monitor.onChange` assignment that does: `badge.update`, `status.update`, `sounds.play`. Confirm `config` is loaded before any component that needs it (status, sounds, settings, hotkey). Remove any leftover Task-5 placeholder `statusItem`/`title = "IME"`. Confirm `toggleBadgeVisibility()` persists `config.showBadge`.

- [ ] **Step 2: Full build + local acceptance**

Run: `./build.sh && open IMECursor.app`
Verify all acceptance criteria locally:
1. Menu bar icon shows current language; no Dock icon.
2. `⌃⌥K` toggles badge show/hide.
3. Badge follows cursor across monitors.
4. Badge click switches KO↔EN (system input source changes in macOS menubar).
5. Sound plays on switch; toggle works.
6. Settings save persists across Quit+reopen.
7. Second instance exits.

- [ ] **Step 3: Remote acceptance test (PRIMARY GOAL)**

On the Windows machine, connect to this Mac via Screen Sharing (or the VNC tool in use). Over the remote session:
- Pressing Caps Lock (the previously broken path) may still fail — that is expected.
- Click the floating badge → the Mac's input source must switch (type to confirm 한/영 actually changes in the focused field).
- Use 메뉴바 "배지 보이기/숨기기" (click) → badge toggles even if `⌃⌥K` does not arrive over remote.

Expected: badge click reliably switches 한/영 over the remote session. This is the core success criterion.

- [ ] **Step 4: Append macOS section to README**

Add to `README.md` a section `## macOS (IMECursor.app)` covering: build (`./build.sh`), run, `⌃⌥K` badge toggle, badge-click 한영전환, settings, known Gureum detection (language-based), login-at-login, unsigned-app SMAppService caveat, hotkey not editable in UI (edit `UserDefaults` `imecursor.hotKeyCode`/`hotKeyModifiers`; `kVK_ANSI_K`=40, `controlKey|optionKey`=4096|2048).

- [ ] **Step 5: Commit**

```bash
git add Sources/IMECursor/AppDelegate.swift README.md
git commit -m "feat(app): finalize wiring + remote acceptance + macOS docs"
```

---

## Self-Review Notes

**Spec coverage check:**
- TIS 직접 호출 (메뉴바 동일 경로) → Task 6 (`TISSelectInputSource`).
- 항상 커서 옆 배지 + 클릭 토글 → Task 7.
- 단축키 show/hide (Carbon, 권한 無) → Task 8.
- 한영 토글만 (정책) → Task 2/6 (언어 기반, 일본어 제외).
- 메뉴바 아이콘/메뉴/더블클릭 → Task 9.
- 사운드 → Task 10.
- 설정 (UserDefaults) → Task 4/11.
- 단일 인스턴스 → Task 12.
- 로그인 자동실행 (SMAppService) → Task 12.
- 빌드(build.sh, swiftc, 번들) → Task 5/13.
- 권한 無 → 전체 (TIS 폴링 + Carbon 핫키, 접근성 요구 없음).
- 화면 clamp/다중 모니터 → Task 3/7.

**Validated against target machine (this Mac):** TIS `takeRetainedValue`, property `Unmanaged.fromOpaque`, language-based Korean detection (Gureum present), Carbon `RegisterEventHotKey` returns status 0. All risky FFI confirmed compiling/running.

**Type consistency:** `ImeKind`, `InputSourceDescriptor`, `ToggleDecision`, `AppConfig`, `BadgePanelController` names match across tasks.

**Known deviations from spec (documented):**
- Sources live under `Sources/IMECursorCore` + `Sources/IMECursor` (SPM convention) instead of the spec's `src-mac/`.
- Hotkey is not editable in the Settings UI in v1 (default `⌃⌥K`); editable via `UserDefaults`.
