# IMECursor macOS 포팅 — 커서 옆 한영 토글 배지 설계

날짜: 2026-07-23
상태: 설계 승인 → 구현 계획 대기

## 1. 배경 / 문제

기존 `IMECurRust`는 Windows 전용 Rust 프로그램이다. 포커스 창의 IME 상태를 읽어 시스템 I-Beam 커서에 한글/영문/일본어 표시를 넣고, 커서 교체 실패 시 클릭 통과형 마우스 옆 배지를 보여준다.

Windows에서 Mac으로 원격 접속(예: Screen Sharing / VNC 계열)할 때 macOS의 한영전환이 동작하지 않는 문제가 있다. 메뉴바의 입력소스 아이콘은 변경된 것처럼 표시되지만, 실제 포커스된 텍스트 입력 컨텍스트에는 입력소스가 반영되지 않는다. 메뉴바 아이콘을 마우스로 직접 클릭하면 정상 전환된다.

원인: Caps Lock 기반 입력소스 토글이 리모트 환경에서 하드웨어 키 상태를 제대로 전달하지 못하기 때문이다. 메뉴바 클릭은 macOS 내부적으로 `TISSelectInputSource` API를 호출하므로 키 이벤트 경로를 타지 않아 안정적으로 동작한다.

## 2. 목표 / 비목표

목표:
- macOS용 `IMECursor.app` 구현 (Swift).
- 커서 옆에 떠 있는 작은 배지(토글 버튼) 제공.
- 글로벌 단축키로 배지 show/hide 토글.
- 배지 클릭 한 번으로 한글 ↔ 영문 입력소스 전환 (`TISSelectInputSource` 직접 호출 = 메뉴바 클릭과 동일 경로).
- 전환음, 메뉴바 상태 아이콘, 설정창, 단일 인스턴스, 로그인 자동실행 지원 (Windows판 기능 패리티).

비목표:
- 시스템 I-Beam 커서 이미지 자체 교체 (Windows 기능. macOS에서는 불필요/불가능에 가까움 → 배지로 대체).
- 접근성 권한 요구 (요구하지 않음이 목표).
- INI 파일 호환 (Mac은 `UserDefaults` 사용).
- 일본어 토글 사이클 참여 (일본어는 표시만, 토글은 한영만).
- 접근성 API 기반 캐럿 위치 추적 (향후 확장 후보).

## 3. 핵심 원리

메뉴바 클릭이 작동하는 이유는 macOS가 `TISSelectInputSource`를 호출하기 때문이다. 동일한 공개 API를 직접 호출하면 키 이벤트 파이프라인을 우회하므로 원격 접속 환경과 무관하게 입력소스를 전환할 수 있다. 배지 클릭은 이 API 호출을 트리거한다. 이것이 근본 해결책이다.

## 4. 아키텍처 개요

`LSUIElement` 백그라운드 앱(Dock 아이콘 없음, 메뉴바 상주). 프로그램 생성 UI만 사용(스토리보드/NIB 없음). 외부 패키지 의존성 없음.

주요 흐름:
1. `CursorTracker`가 타이머(약 30~60Hz)로 `NSEvent.mouseLocation`을 폴링해 전체 화면 기준 커서 좌표를 얻는다.
2. `BadgePanel`이 그 좌표 우하단 offset으로 위치를 갱신한다(화면 경계 clamp).
3. 글로벌 단축키 또는 메뉴바 메뉴로 배지 show/hide를 토글한다.
4. 배지 클릭 시 `InputSourceSwitcher`가 `TISSelectInputSource`로 한영을 전환한다.
5. `InputSourceMonitor`가 분산 노티피케이션으로 입력소스 변경을 감지해 배지 표시/메뉴바 아이콘/사운드를 갱신한다.

## 5. 컴포넌트 명세

### InputSourceMonitor
- 현재 입력소스 조회: `TISCopyCurrentKeyboardLayoutInputSource()`.
- 변경 감지: 분산 노티피케이션 `com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged` 를 `CFNotificationCenterGetDistributedCenter`에 구독.
- 입력소스 속성 읽기: `TISGetInputSourceProperty` + `kTISPropertyInputSourceID`, `kTISPropertyInputSourceLanguages`, `kTISPropertyInputSourceIsASCIICapable`.
- 분류 결과(`ImeKind`)를 발행.

### InputSourceSwitcher
- 활성 입력소스 목록: `TISCreateInputSourceList(nil, false)`(설치된 전체가 아닌 활성 소스만).
- 토글 규칙(한영만): 현재 소스가 한글 계열이면 → `ABC`(또는 대표 ASCII 소스) 선택. 그 외(영문/일본어/기타) → 한글 소스 선택.
- 선택 실행: `TISSelectInputSource(source)` 반환 `OSStatus` 검사.
- 한글 소스가 활성화되어 있지 않으면 no-op + 로그.

### BadgePanel
- `NSPanel` subclass. `styleMask = [.borderless, .nonactivatingPanel]`.
- `canBecomeKey → false`, `canBecomeMain → false`, `acceptsFirstMouse → true`(포커스 탈취 방지하면서 클릭 수신).
- `level = .floating`. `collectionBehavior = [.canJoinAllSpaces, .stationary]`. `hidesOnDeactivate = false`.
- 크기 약 26×22pt. 반투명 배경. 중앙에 언어 글자(`한`/`A`/`あ`).
- 내부 뷰의 `mouseDown`/`mouseUp`에서 클릭 감지 → `InputSourceSwitcher.toggle()` 호출. 클릭 후 입력 필드 포커스 유지 보장(non-activating).
- 위치: 커서 좌표 + offset(우하단 18px). 화면 경계 clamp(`NSScreen` 프레임 기준, 다중 모니터/음수 좌표 대응).

### CursorTracker
- `Timer`(또는 `CADisplayLink`)로 `NSEvent.mouseLocation` 폴링.
- 좌표 변화 시 `BadgePanel` 위치 갱신.
- 권한 불필요(폴링 API).

### HotKeyManager
- Carbon `RegisterEventHotKey` + `InstallEventHandler`(`kEventClassKeyboard` / `kEventHotKeyPressed`).
- 기본 단축키 `⌃⌥K`(Control+Option+K). 설정에서 변경 가능.
- 접근성 권한 **불필요**(시스템 핫키 등록 방식).
- 콜백 → 배지 show/hide 토글.

### StatusItem
- `NSStatusItem`. 아이콘 = 현재 `ImeKind`(기본/영문/한글/일본어).
- 메뉴: `배지 보이기/숨기기`(토글), `한영전환`(직접), `소리 재생`(토글), 구분선, `설정`, `정보`, `종료`.
- 더블클릭 = 소리 on/off 토글.
- `배지 보이기/숨기기`는 단축키와 동일 기능이며 원격 접속에서도 클릭으로 동작(폴백).

### SoundPlayer
- `NSSound(contentsOfFile:)` 로 WAV 재생. `IMEE.wav` / `IMEK.wav` / `IMEJ.wav`(기존 assets 재사용, 번들 `Resources/`에 포함).
- 설정 플래그별 재생 제어.

### Config
- `UserDefaults` 저장. 키 체계(Mac은 항상 커서 추종이므로 Windows의 `imeTargetMode`는 사용하지 않음):
  - `showEnglish` / `showKorean` / `showJapanese`(배지/아이콘 표시 대상).
  - `showBadge`(배지 표시 여부 토글 상태).
  - `playSounds` / `playEnglishSound` / `playKoreanSound` / `playJapaneseSound`.
  - `showTrayState`(메뉴바 아이콘에 언어 표시).
  - `hotKey`(단축키 설정, 기본 `⌃⌥K`).
  - `launchAtLogin`.
- 설정창에서 저장 즉시 반영.

### SettingsWindow
- 프로그램 생성 `NSWindow` + 체크박스/콤보. Windows 설정창 항목을 Mac UI로 매핑.
- 단축키 입력 필드, 로그인 자동실행 토글 추가.

## 6. 데이터 흐름

- 입력소스 변경(외부/내부) → 분산 노티 → `InputSourceMonitor` → `ImeKind` 갱신 → `BadgePanel` 표시 + `StatusItem` 아이콘 + (변경 시) `SoundPlayer`.
- 배지 클릭 → `InputSourceSwitcher.toggle()` → `TISSelectInputSource` → (시스템이 노티 발생) → 위와 동일 갱신.
- 단축키 / 메뉴 → 배지 show/hide 토글.

## 7. 한영 토글 규칙

- 현재 소스 ID가 `com.apple.inputmethod.Korean.*` → `ABC` 선택.
- 그 외 → 첫 번째 활성 한글 소스(`com.apple.inputmethod.Korean.2SetHangul` 우선) 선택.
- 한글 소스 미활성 시: no-op, 로그.
- 일본어 소스는 토글 대상에서 제외(표시만).

## 8. 배지 표시 / 숨김

- 배지 기본 상태: 표시(`showBadge` 초기값 = true). 사용자가 단축키/메뉴로 토글.
- 표시 중: 커서 추종.
- 숨김: 패널 `orderOut`.
- 드래그/모달 중 임시 숨김 옵션(향후).

## 9. 메뉴바 / 사운드 / 설정

- 메뉴바: 상태 아이콘 + 메뉴(위 5절 StatusItem 참조).
- 사운드: 언어 전환 시 설정별 WAV 재생.
- 설정: `UserDefaults`. Windows INI 비호환(Mac 전용).

## 10. 단일 인스턴스 / 로그인 / 패키징 / 빌드

- 단일 인스턴스: `~/Library/Application Support/IMECursor/single.lock` 파일 `flock`. 이미 점유 시 기존 인스턴스에 분산 노티 → 설정창 표시 후 종료.
- 로그인 자동실행: `SMAppService`(macOS 13+) login item. 설정 토글.
- 패키징: `IMECursor.app` 번들. `Info.plist`에 `LSUIElement=true`, 번들 WAV는 `Resources/`.
- 빌드: `build.sh` → `swiftc`(코드 생성 UI, 의존성 없음, 링크 `-framework Cocoa -framework Carbon`) → 번들 조립 + Resources 복사. 저장소 기존 `build.cmd`/`build.ps1` 스타일 유지.
- 배포: `.app`(코드 서명/공증은 별도 단계, 범위外).

## 11. 권한

- 접근성 권한: 불필요.
- 화면 녹화 권한: 불필요.
- 입력 모니터링 권한: 불필요.
- TIS API: 공개 Carbon 프레임크, 권한 없음.
- `NSEvent.mouseLocation`: 폴링 API, 권한 없음.
- 단축키: Carbon `RegisterEventHotKey`, 권한 없음.
→ 사용자에게 권한 프롬프트가 뜨지 않는다.

## 12. 에러 처리 / 엣지 케이스

- TIS 조회 실패 / 소스 nil → 배지 숨김, 약 300ms 후 상태 clear(Windows 동일 동작).
- `TISSelectInputSource` 실패(`OSStatus != noErr`) → 배지 점멸 + 로그, 재시도 안 함.
- 다중 모니터 / 음수 좌표 → `NSScreen` 좌표계 clamp.
- 전체화면 앱: `.floating` + `canJoinAllSpaces`로 최대한 유지; 일부 exclusivity 환경에서는 숨김 허용.
- 종료 시: 시스템 커서 복원 불필요(커서 변경 안 함). 단일 인스턴스 락 해제, 메뉴바 아이템 제거만 수행.
- 한글 입력소스 미설치 환경 → 토글 no-op + 정보 메시지.

## 13. 테스트 전략

- 단위:
  - 입력소스 ID → `ImeKind` 분류 매핑(Korean/English/Japanese/기타).
  - 토글 대상 결정 로직(현재 소스 + 활성 목록 → 선택할 소스). 입력소스 모킹.
  - 화면 경계 clamp 계산(다중 모니터/음수 좌표 포함).
- 통합:
  - 앱 실행 → 메뉴바 아이콘 표시.
  - 단축키/메뉴로 배지 show/hide.
  - 배지 클릭 → 입력소스 실제 전환 확인(시스템 설정에서 검증).
  - 전환음 재생.
- 핵심 수용 기준:
  - **원격 접속(Screen Sharing) 환경에서 배지 클릭으로 한영이 전환된다.**
  - 로컬에서 단축키로 배지 show/hide가 동작한다.

## 14. 프로젝트 구조

```
src-mac/
  main.swift                진입, AppDelegate, 런루프, 단일 인스턴스
  InputSourceMonitor.swift  TIS 조회 + 분산 노티 구독
  InputSourceSwitcher.swift 활성 소스 열거 + 한영 토글(TISSelectInputSource)
  BadgePanel.swift          non-activating 플로팅 패널 + 클릭 처리
  CursorTracker.swift       mouseLocation 폴링 + 위치 갱신
  HotKeyManager.swift       Carbon RegisterEventHotKey
  StatusItem.swift          메뉴바 아이콘 + 메뉴
  SoundPlayer.swift         NSSound WAV 재생
  Config.swift              UserDefaults 래퍼
  SettingsWindow.swift      설정 UI
  Resources/
    IMEE.wav, IMEK.wav, IMEJ.wav
build.sh
IMECursor.app.Info.plist    (빌드 시 병합)
```

## 15. 수용 기준

1. macOS에서 `IMECursor.app` 실행 시 메뉴바에 아이콘 표시, Dock 미노출.
2. 단축키(`⌃⌥K`) 또는 메뉴로 배지 show/hide 토글.
3. 배지는 커서를 따라 이동.
4. 배지 클릭 시 한글↔영문 입력소스 전환(시스템 입력소스 실제 변경).
5. 원격 접속(Screen Sharing) 환경에서 4번이 동작한다(핵심).
6. 전환 시 설정에 따라 사운드 재생.
7. 설정창에서 표시 대상/사운드/단축키/로그인 자동실행 제어.
8. 단일 인스턴스 보장.
9. 권한 프롬프트 없이 동작.

## 16. 향후 확장(범위外)

- 접근성 API 기반 캐럿 위치 추적(마우스 아닌 입력 위치에 배지).
- "텍스트 필드(I-Beam)에서만 표시" 모드(`NSCursor.currentSystemCursor` 비교).
- 코드 서명 / 공증 / Homebrew 배포.
- 일본어 토글 사이클, 히라가나/가타카나 구분 표시.
- 배지 모양/투명도/위치 세부 설정.
