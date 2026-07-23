# Remote-bug

![cover](docs/images/cover.gif)

macOS 메뉴바 상주 앱. Windows→Mac 원격 데스크톱 세션에서 한/영 입력 전환이 씹히는 macOS 자체 버그를 우회합니다.

## 배경

macOS는 물리 `⌃Space`를 눌러도(또는 `TISSelectInputSource`로 전환해도) 메뉴바 표시만 바뀌고 실제 포커스된 앱의 입력 컨텍스트에는 반영되지 않는 경우가 있습니다. 이 저장소에서 확인한 바로는 Windows→Mac 원격 데스크톱 세션에서 재현되며, OS 레벨 결함이라 Apple이 고칠 계획도 없습니다.

유일하게 확실히 동작하는 방법은 메뉴바의 입력 소스 아이콘을 마우스로 직접 클릭하는 것입니다. 이 앱은 마우스 근처에 떠 있는 배지를 클릭하면 System Events(Accessibility/AppleScript)로 그 메뉴 클릭을 그대로 재현해, 실제로 언어가 전환되게 만듭니다.

## 사용법

```bash
./build.sh          # 테스트 + 빌드 + Remote-bug.app 조립
open Remote-bug.app  # 실행 (Dock 아이콘 없음, 메뉴바에만 상주)
```

최초 실행 시 System Events를 제어할 수 있도록 **Automation 권한**(시스템 설정 → 개인정보 보호 및 보안 → 자동화) 승인 창이 뜹니다 — 허용해야 전환이 동작합니다.

### 단축키

| 단축키 / 동작 | 기능 |
|---|---|
| `⌃⌥K` (Control+Option+K) | 배지 표시/숨기기 토글 |
| 배지 클릭 | **한영전환** (핵심 기능) |
| 메뉴바 아이콘 클릭 | 드롭다운 메뉴 열기 |
| 메뉴바 아이콘 더블클릭 | 전체 알림음 켜기/끄기 |
| `⌘Q` (메뉴 안에서) | 종료 |

배지는 마우스 포인터 근처에 항상 떠 있고(I-Beam 여부 무관), 마우스가 멈추면 그 자리에 고정되어(freeze-on-idle) 클릭할 수 있게 됩니다. 클릭하면 실제 메뉴바 입력 소스 아이콘을 클릭하는 것과 동일한 동작을 재현하므로 **전환까지 1.5~2초 정도 걸립니다** (OS 쪽 고정 비용, 자세한 이유는 아래 "알려진 제한" 참고). 그동안 앱은 멈추지 않고 계속 반응합니다.

메뉴바 아이콘을 한 번 클릭하면 뜨는 메뉴 항목:

- 배지 보이기/숨기기 — `⌃⌥K`와 동일
- 한영전환 — 배지 클릭과 동일
- 소리 재생 — 전체 알림음 켜기/끄기
- 설정 — 설정 창 (배지/언어별 표시, 전환음, 로그인 시 실행 등)
- 정보 — 앱 정보
- 종료

단축키 자체(`⌃⌥K`)를 바꾸고 싶으면 아래 "단축키 변경 (고급)" 섹션 참고.

## 알려진 버그 사례 — 왜 이 앱이 필요한가

"메뉴바는 바뀌는데 실제 타이핑 언어는 그대로"인 이 증상은 이 저장소만의 특이 케이스가 아니라 macOS 전반에 걸쳐 오랫동안 보고되어 온, 여러 층위의 원인이 겹친 문제입니다. 직접 겪으면서 찾아본 사례들을 정리합니다. 비슷한 증상으로 헤매는 사람이 있다면 어느 층위 문제인지 구분하는 데 참고하길 바랍니다.

### 1. "단축키로는 반영 안 되고, 메뉴바 클릭이나 포커스 전환 후에만 반영" — 앱 만드는 사람들도 똑같이 겪는 버그

터미널 에뮬레이터 kitty의 GitHub 이슈에서, 0.24.2 버전이 `⌃⌘Space` 같은 단축키로 바뀐 입력 소스를 인식하지 못하고 실행 당시 소스에 그대로 고정되는 리포트가 있었습니다. 메뉴바 표시는 정상인데 실제 입력만 그대로였고, 서로 다른 세 대의 맥에서 동일하게 재현되어 개별 시스템 설정 문제는 아닌 것으로 보였습니다. 우회법으로 보고된 것은 정확히 이 앱이 하는 일과 같습니다 — 단축키 대신 메뉴바 아이콘을 직접 클릭.

Apple Developer Forums에도 비슷한 사례가 있습니다. 직접 만든 Swift 입력기 전환 도구가 `TISSelectInputSource()`로 상태 표시줄은 바로 바꾸지만, 실제 텍스트 필드는 다른 앱(Sublime Text → Xcode)으로 포커스를 옮겼다 와야만 새 입력기를 반영했다는 내용입니다. 글쓴이는 참고 삼아 뜯어본 오픈소스 도구 KAWA는 이 문제가 없었다고 하는데, 정확히 왜 그런지는 답을 못 찾고 글이 끝납니다.

macOS 26에서도 커뮤니티에 유사 리포트가 있습니다 — `⌃Space`를 한 번 눌러선 언어가 안 바뀌고 2~3번 눌러야 바뀌며, 일단 다른 창/앱으로 한 번 전환하고 나면 그다음부터는 첫 시도에 바로 먹힌다는 패턴입니다. Sierra 시절 MacRumors 포럼에도 "언어 전환에 버그 있는 거 아니냐"는 스레드가 있는 걸 보면, 이 증상은 최소 여러 macOS 세대에 걸쳐 간헐적으로 있어온 문제로 보입니다.

### 2. `TISSelectInputSource` API 자체의 알려진 한계

`TISSelectInputSource`는 시스템 레벨 선택 소스는 바꾸지만, 포커스된 앱의 활성 텍스트 입력 컨텍스트(TSM 문서)에 그 변경을 강제로 동기화하지 않는다는 게 알려진 제약입니다. 한 가이드에서는 `TISSelectInputSource` 호출 전에 `TISEnableInputSource(inputSource)`를 먼저 호출하면 증상이 나아진다는 우회법을 제시하지만, 이 앱이 실제로 부딪힌 증상(원격 세션에서 물리 `⌃Space`조차 안 먹힘)에는 통하지 않았습니다 — 애초에 API 호출 경로가 아니라 시스템 단축키 자체가 새는 상황이라서입니다.

### 3. 이 앱이 쓰는 "메뉴바 클릭 재현" 방식도 완전히 안전하진 않음

macOS 12 전후로 AppleScript의 `click` 명령 자체가 예전만큼 신뢰할 수 없어졌다는 보고가 있습니다. macOS 11에서는 System Events로 `TextInputMenuAgent` 프로세스의 메뉴 항목을 직접 클릭하는 스크립트가 잘 먹혔지만, 이후 버전에서는 안정성이 떨어졌다는 것입니다. `InputSourceSwitcher.swift`가 정확히 이 TextInputMenuAgent 메뉴-클릭 방식을 쓰고 있으므로, 앞으로 macOS 버전이 올라가면서 이 메커니즘 자체가 흔들릴 가능성을 염두에 둬야 합니다. (더 안정적인 대안을 찾으면 `⌃Space`류 단축키 자체보다는 "Select next source in input menu"처럼 다른 시스템 단축키로 갈아타는 게 낫다는 의견도 있었습니다.)

### 4. 원격 세션에서만 특히 심한 이유

이 저장소가 실제로 겪는 방향은 **Windows PC에서 Mac으로** 원격 접속하는 경우로 한정됩니다(반대 방향, 즉 Mac에서 Windows로 붙는 Microsoft Remote Desktop 클라이언트 얘기가 아닙니다). Windows는 RDP 서버가 OS에 내장되어 있지만 macOS 쪽엔 그런 게 없으므로, Windows에서 Mac을 원격 조작하는 경로는 사실상 macOS 내장 **화면 공유/원격 관리(둘 다 VNC 기반)** 이거나, 그걸 감싼 서드파티 VNC 클라이언트인 경우가 대부분입니다.

- **VNC 기반 화면 공유**: VNC 프로토콜에서는 Option 키가 `Alt`나 `Mode_switch`가 아니라 `Meta` keysym으로 매핑되는 경우가 있어, macOS 기본 입력 소스 전환 단축키(`⌃⌥Space`, `⌃Space`)가 클라이언트→호스트 키 변환 단계에서부터 이미 어긋날 수 있습니다. Apple 커뮤니티에도 macOS 화면 공유/원격 관리 세션에서 제어 자체가 먹통이거나(View-Only 모드가 실수로 켜져 있거나) 재연결해야 풀리는 사례가 다수 보고되어 있습니다.
- **참고 — 반대 방향(Microsoft Remote Desktop)**: macOS 클라이언트로 Windows 호스트에 붙는 경우엔 원인 층위가 다릅니다. RDP가 macOS 로케일에 맞는 "가장 비슷한" Windows 키보드 레이아웃으로 매핑을 시도하며, 이 매핑 차이 자체가 키 입력 오류의 원인이 되기도 합니다. 이 저장소의 증상과는 무관하지만, "원격 데스크톱 + 키보드 이상함"으로 검색하면 자주 같이 걸리는 이슈라 헷갈리지 않도록 구분해서 적어둡니다.
- 공통점은, 원격 클라이언트가 호스트 macOS로 전달하는 이벤트 스트림이 로컬 물리 키보드 이벤트와 100% 동일하지 않다는 것 — 이 앱이 굳이 키 이벤트 시뮬레이션이 아니라 **UI 클릭 재현**으로 우회하는 이유이기도 합니다.

### 5. "앱마다 마지막 입력 소스가 제각각" 문제

macOS는 앱/윈도우별로 마지막에 쓰던 입력 소스를 기억하려는 동작이 있는데("Automatically switch to a document's input source" 설정과 얽혀 있음), 이 동작 자체가 일관되지 않다는 리포트가 많습니다. 이 문제를 정면으로 다루는 서드파티 도구들도 있습니다:

- **OctoKeys**, **autokbisw** — 물리 키보드(장치)별로 마지막에 쓰던 입력 소스를 따로 기억했다가, 그 키보드가 다시 활성화되면 자동으로 복원.
- **kawa** — 앱별 입력 소스 자동 전환 도구.
- **InputSourceSwitcher** (Yang-Xijie, Swift+SwiftUI) — 이 앱과 비슷한 발상의 메뉴바 단축키 전환 앱이지만, 현재 유지보수 중단 상태.

이 도구들은 "앱 A는 항상 영문으로, 앱 B는 항상 한글로" 같은 로컬 워크플로우 문제를 풀어주지만, 이 저장소가 겪은 "원격 세션에서 전환 자체가 씹힘" 문제는 다루지 않습니다 — 그래서 따로 만들었습니다.

### 6. 커뮤니티가 이미 써본 우회법들

Hammerspoon 진영에서도 `hs.keycodes.currentSourceID()`로 입력 소스를 바꿀 때 MacVim, WeChat, Firefox 같은 특정 앱에서 반영이 늦거나 안 되는 이슈가 보고되어 있고, 널리 쓰이는 우회법은 `hs.timer.doAfter()`로 0.03~0.05초 정도 지연을 주거나, 포커스를 잃었다 다시 얻게 만드는 것입니다. 이 앱의 메뉴 클릭 스크립트에 들어 있는 `delay 0.05`도 같은 계열의 타이밍 우회입니다 — 즉흥적으로 넣은 숫자가 아니라, 커뮤니티에서 반복적으로 검증된 범위와 맞아떨어집니다.

### 참고 자료

- [kitty#4621 — input source change via shortcut ignored](https://github.com/kovidgoyal/kitty/issues/4621)
- [Apple Developer Forums — Swift input method switcher works only after changing focus](https://developer.apple.com/forums/thread/748791)
- [Apple Community — macOS 26: Control+Space input switch flaky](https://discussions.apple.com/thread/256254361)
- [MacRumors — Is there a bug with language switching in Sierra?](https://forums.macrumors.com/threads/is-there-a-bug-with-language-switching-in-sierra.2020165/)
- [Auto Switch Input Source on macOS — TISEnableInputSource workaround](https://inputswitcher.com/blog/complete-guide-auto-input-switching/)
- [dev.to — command line instructions to uncheck "select the previous input source"](https://dev.to/dirtyhenry/command-line-instructions-to-uncheck-select-the-previous-input-source-on-macos-254g)
- [Apple Community — keyboard mismatch using Remote Desktop](https://discussions.apple.com/thread/251774547)
- [Apple Community — VNC/Apple Remote Desktop control not working](https://discussions.apple.com/thread/8604613)
- [Microsoft Q&A — Remote Desktop Connection from macOS, keyboard layout issue](https://learn.microsoft.com/en-us/answers/questions/89547/remote-desktop-connection-from-macos-keyboard-layo)
- [Apple Community — keyboard input source issues](https://discussions.apple.com/thread/253701611)
- [autokbisw — remember last input source per physical keyboard](https://github.com/ohueter/autokbisw)
- [kawa — per-app input source switcher](https://github.com/naffiq/kawa)
- [InputSourceSwitcher — menu bar shortcut app (unmaintained)](https://github.com/Yang-Xijie/InputSourceSwitcher)
- [Hammerspoon#1429 — hs.keycodes.currentSourceID() sometimes doesn't work](https://github.com/Hammerspoon/hammerspoon/issues/1429)
- [Hammerspoon#1499 — hs.keycodes.inputSourceChanged firing delayed in other apps](https://github.com/Hammerspoon/hammerspoon/issues/1499)

## 빌드

```bash
./build.sh
```

스크립트가 수행하는 작업:

1. `swift test` (18/18 코어 유닛 테스트)
2. `swift build -c release`
3. `Remote-bug.app` 번들 조립 — 실행 파일, `IME*.wav` 알림음, `Info.plist` 복사

완성된 번들:

```text
Remote-bug.app
```

## 실행

```bash
open Remote-bug.app
```

- Dock 아이콘은 표시되지 않습니다(`LSUIElement=true`). 메뉴바에만 상주합니다.
- 메뉴바 아이콘은 현재 입력 언어를 표시합니다(예: `A`, `가`).
- 두 번째 인스턴스를 실행하면 즉시 종료됩니다(`Application Support/Remote-bug/single.lock` flock).
- 최초 실행 시 System Events를 제어할 수 있도록 **Automation 권한**(시스템 설정 → 개인정보 보호 및 보안 → 자동화) 승인이 필요합니다.

## 단축키와 배지

- `⌃⌥K` (Control+Option+K): 배지 표시/숨기기 토글.
- 배지는 마우스 포인터 근처에 떠 있으며(I-Beam 여부와 무관하게 항상 표시), 다중 모니터를 따라 화면 경계로 클램핑됩니다.
- **배지 클릭 = 한영전환**. `InputSourceSwitcher`가 메뉴바의 입력 소스 아이콘 클릭을 System Events로 재현해 KO↔EN을 전환합니다. 메뉴가 열렸다 닫히는 OS 쪽 고정 비용 때문에 실제 전환까지 약 1.5~2초 걸리며, 그동안 앱이 멈추지 않도록 백그라운드에서 비동기로 처리합니다. 배지 표시 자체는 `TISNotifySelectedKeyboardInputSourceChanged` 알림을 구독해 실제 전환이 끝나는 시점에 갱신됩니다.

## 메뉴바 메뉴

메뉴바 아이콘 클릭 시:

- 배지 보이기/숨기기 — `⌃⌥K`와 동일
- 한영전환 — 배지 클릭과 동일
- 소리 재생 — 전체 알림음 켜기/끄기
- 설정 — 설정 창
- 정보 — 앱 정보
- 종료 (⌘Q)

두 번 클릭(더블 클릭)하면 소리를 빠르게 켜거나 끌 수 있습니다.

## 설정

설정 창에서 토글할 수 있는 항목: 배지 표시, 언어별(영문/한글/일본어) 표시, 전체 소리, 언어별 전환음, 메뉴바 언어 표시, 로그인 시 실행. 확인을 누르면 즉시 `UserDefaults`에 저장되고, 실행 중인 배지/사운드/로그인 항목에도 반영됩니다.

## 한국어 감지

Gureum, Apple 내장 한국어 입력기 모두에서 동작합니다. 언어는 입력 소스의 `kTISPropertyInputSourceLanguages`로 판별하며, 특정 입력기 ID가 아닌 `ko`/`en`/`ja` 언어 태그를 기준으로 합니다. `TISCopyCurrentKeyboardLayoutInputSource()`는 Gureum처럼 TISTypeKeyboardInputMode 위에 올라간 입력기를 반영하지 않으므로, 대신 활성화된 소스 목록에서 `IsSelected == true`인 소스를 찾아 사용합니다.

## 로그인 시 실행

`SMAppService.mainApp`으로 등록합니다. **서명되지 않은 dev 빌드**에서는 `SMAppService` 등록이 거부되며 로그에 오류가 남을 수 있습니다. 이 기능을 사용하려면 앱에 코드 서명을 하거나 Notarize해야 합니다.

## 단축키 변경 (고급)

UI에서 단축키를 편집할 수는 없습니다. 대신 `defaults` 명령 또는 `~/Library/Preferences/com.acc0mplish.Remote-bug.plist`에서 `UserDefaults` 키를 직접 편집합니다:

```bash
defaults write com.acc0mplish.Remote-bug imecursor.hotKeyCode -int 40
defaults write com.acc0mplish.Remote-bug imecursor.hotKeyModifiers -int 6144
```

- `imecursor.hotKeyCode`: Carbon virtual keycode. `40` = `kVK_ANSI_K`.
- `imecursor.hotKeyModifiers`: Carbon modifier bitmask. `4096|2048` = `controlKey|optionKey` (⌃⌥). Shift=512, Cmd=256.

변경 후 앱을 재시작하면 다음 등록 시 반영됩니다.

## 프로젝트 구조

```text
Remote-bug/
├─ Package.swift
├─ build.sh
├─ assets/
│  ├─ IMEE.wav
│  ├─ IMEJ.wav
│  └─ IMEK.wav
├─ Sources/
│  ├─ IMECursorCore/   순수 로직 (테스트 대상): ImeKind, InputSourcePolicy, ScreenClamp, AppConfig
│  └─ IMECursor/       AppKit 앱 본체: AppDelegate, InputSourceSwitcher, BadgePanel, StatusItemController 등
└─ Tests/
   └─ IMECursorCoreTests/
```

## 알려진 제한

- macOS 13(Ventura) 이상에서만 빌드/실행됩니다(`SMAppService`, 최신 AppKit API 사용).
- 서명되지 않은 빌드에서는 로그인 시 실행이 `SMAppService` 오류와 함께 실패할 수 있습니다.
- 배지 위치는 30Hz 타이머로 갱신되며, 마우스가 I-Beam이 아닌 영역에 있어도 표시됩니다.
- 실제 전환까지 약 1.5~2초 걸립니다(메뉴바 클릭을 재현하는 OS 쪽 고정 비용). 더 빠른 방법은 확인되지 않았습니다.
- 메뉴바에서 System Events의 Automation 권한이 거부되면 전환이 동작하지 않습니다 — 시스템 설정에서 권한을 다시 확인하세요.

## 라이선스

MIT License. 자세한 내용은 `LICENSE`를 참조하세요.
