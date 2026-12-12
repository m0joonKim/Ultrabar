<p align="center"><img src="docs/icon.png" width="128" alt=""></p>

# Ultrabar

Bose QuietComfort Ultra 헤드폰을 맥 메뉴바에서 제어합니다. 모드, 노이즈 캔슬링,
EQ, 헤드폰 설정을 맥 볼륨, 지금 재생 중인 미디어와 한 패널에서 다룹니다.

[English](README.md)

<table align="center">
  <tr>
    <td valign="top">
      <img src="docs/menubar.png" width="360" alt=""><br>
      <img src="docs/setting.png" width="360" alt="">
    </td>
    <td valign="top"><img src="docs/full.png" width="320" alt=""></td>
  </tr>
</table>

> Ultrabar는 개인 프로젝트이며 Bose가 만들거나 보증·지원하지 않습니다.
> "Bose"와 "QuietComfort"는 Bose Corporation의 상표입니다.

## 기능

### 패널에서

메뉴바의 헤드폰 아이콘을 누르면 열립니다.

**맨 위**: 헤드폰 이름, 지금 모드, 배터리.

**모드**
- 모드마다 버튼이 있습니다. Bose 기본 모드(Quiet, Aware, Immersion)와 직접
  만든 모드가 함께 나옵니다. 누르면 그 모드로 바뀝니다.
- 지금 모드를 한 번 더 누르면 그 모드의 설정이 열리고, 또 누르면 닫힙니다.
- **New**를 누르면 Bose 앱의 이름 목록(Commute, Workout, Focus 등)이
  펼쳐집니다. 이름을 고르면 지금 모드의 설정을 그대로 가져와 새 모드를 만들고,
  그 모드로 바꾼 뒤 설정을 엽니다.

**Mode Settings** (지금 모드의 설정)
- **이름**: Bose 목록에서 고르므로 Bose 앱에도 같은 이름으로 보입니다.
- **노이즈 캔슬링**: 0(바깥 소리 가장 많이)부터 10(가장 많이 차단)까지.
- **Immersive Audio**: 끔, 고정(Still), 움직임(Motion).
- **Wind Block**: 켜면 헤드폰이 노이즈 캔슬링을 최대로 올립니다.
- **헤드폰 버튼으로 전환**: 헤드폰 버튼을 누를 때 이 모드로도 넘어갈지.
- **모드 삭제**: 패널 안에서 한 번 더 확인하고 지웁니다.
- Bose 기본 모드도 같은 화면으로 보이지만 흐리게 잠겨 있어 바꿀 수 없습니다.

**Equalizer**: 저음, 중음, 고음을 −10부터 10까지. 슬라이더를 움직이는 동안 바로 들리고
값도 보입니다. Bose 앱과 같은 프리셋 네 가지(Bass Boost, Bass Reducer, Treble Boost,
Treble Reducer)와 **Reset**도 있습니다.

**Headphone Settings**
- 기기 두 대 동시 연결(멀티포인트)
- 벗으면 일시정지
- 쓰면 전화 받기
- 음성 안내
- 통화 중 내 목소리 듣기: 끔, 낮음, 중간, 높음
- 단축 버튼에 넣을 기능

**Devices**: 헤드폰과 페어링된 기기 목록과 연결 상태, 기기별 연결·해제 버튼.

**Sound**: 맥 출력 볼륨과 지금 소리가 나오는 기기. 기기 이름을 누르면 제어 센터처럼
다른 출력 기기로 바꿀 수 있습니다.

**재생 중인 미디어**
- 재생할 것이 있는 앱마다 카드가 뜹니다. Chrome·Safari의 영상, Spotify 음악
  등이 앨범 아트와 함께 나오고, 카드마다 재생·일시정지·다음·이전 버튼이 있습니다.
- 재생하고 멈춰도 카드 순서는 그대로입니다. 앱을 끄거나, 브라우저라면 그 탭을
  닫으면 카드가 사라집니다.
- 설정에서 고른 음악 앱의 플레이어는 재생 중이 아니어도 항상 보이고, 앱을 열 수
  있습니다.

패널이 열려 있는 동안 휴대폰 Bose 앱에서 바꾼 내용이 반영됩니다. 지금 모드는
1초 안에, 이퀄라이저와 헤드폰 설정은 그 항목을 펼쳐 둔 동안 반영됩니다. 패널을
닫으면 펼친 항목은 모두 접힙니다.

### 설정 창에서

패널 아래 **Settings…**를 누르면 열립니다.

- **로그인 시 열기**
- **메뉴바 배터리 표시**
  - **Percentage**: 헤드폰 아이콘과 배터리 숫자(예: 🎧 80%).
  - **Icon color**: 아이콘만, 49%부터 노랑, 20%부터 빨강.
  - **Off**: 아이콘만. 배터리는 패널에서 봅니다.
- **플레이어로 보여 줄 음악 앱**: 뮤직, Spotify, 없음.
- **헤드폰**: 이름 바꾸기(최대 30바이트), 모델과 펌웨어 보기.

### 명령줄에서

`ultractl`로 터미널에서도 같은 일을 할 수 있습니다. 스크립트나 단축어에
쓸 수 있습니다. [명령줄](#명령줄) 항목을 보세요.

## 지원 헤드폰

| 모델 | |
|---|---|
| QuietComfort Ultra Headphones | 검증됨 |
| QuietComfort Ultra Headphones (2세대) | 될 것으로 예상, 미검증 |
| QuietComfort Ultra Earbuds 1·2세대 | 될 것으로 예상, 미검증 |

미검증 모델로 써 보셨다면 결과를 이슈로 남겨 주세요.

### 테스트 환경

| | |
|---|---|
| 맥 | MacBook Pro 14형 (M3 Pro, 2023) |
| macOS | 26.4.1 Tahoe |
| 헤드폰 | QuietComfort Ultra Headphones 1세대, 제품 번호 `0x4066`, 펌웨어 1.6.7 |
| 휴대폰 | iPhone 17과 Bose 앱 (휴대폰에서 바꾼 내용 반영 확인용) |
| 앱 | Chrome, Safari, Spotify |
| Swift | 6.3 (Command Line Tools 26.4) |

macOS 14 이상과 인텔 맥용으로도 빌드되지만, 아직 실제로 써 보지는 못했습니다.

## 설치

macOS 14 Sonoma 이상, Apple Silicon과 Intel 모두 지원합니다.

### 내려받기

1. [Releases](../../releases)에서 `Ultrabar-<버전>.zip`을 받아
   `Ultrabar.app`을 응용 프로그램 폴더로 옮깁니다.
2. 실행합니다. 아직 Apple 공증을 받지 않아 처음에는 macOS가 막고 휴지통으로
   옮기겠냐고 묻습니다. **완료**를 누른 뒤 **시스템 설정 › 개인정보 보호 및
   보안**에서 **그래도 열기**를 누르세요.

   **그래도 열기**가 없거나 앱이 손상됐다고 나오면, macOS가 내려받은 파일에
   붙이는 표시를 지운 뒤 다시 실행하세요.

   ```sh
   xattr -dr com.apple.quarantine /Applications/Ultrabar.app
   ```
3. 블루투스 권한을 허용합니다. 헤드폰이 맥에 연결돼 있어야 합니다.

### 직접 빌드하기

내 맥에서 직접 빌드한 앱은 위의 경고 없이 바로 열립니다. Command Line Tools
(`xcode-select --install`)나 Xcode가 필요하고, Swift 6 이상이어야 합니다.

```sh
git clone https://github.com/m0joonKim/Ultrabar.git
cd Ultrabar
UNIVERSAL=0 scripts/build-app.sh
rm -rf /Applications/Ultrabar.app   # 예전 버전이 있으면 지움
mv dist/Ultrabar.app /Applications/
open /Applications/Ultrabar.app
```

업데이트할 때는 `git pull` 후 같은 명령을 다시 실행하면 됩니다.

음악 앱이나 브라우저를 처음 제어할 때 macOS가 한 번 더 허용을 묻습니다.
Developer ID 서명이 없어서 업데이트 후 블루투스 권한을 다시 물을 수 있습니다.

### 브라우저 영상 제어

macOS는 재생·일시정지 명령을 가장 최근에 재생한 앱에만 보냅니다. 다른 앱이
나중에 재생됐을 때도 Chrome·Safari 영상을 제어하려면, Ultrabar가 AppleScript로
브라우저에 직접 요청해야 하고 브라우저 설정 하나가 필요합니다.

- **Chrome**(Edge, Brave, Vivaldi 포함): 보기 › 개발자 정보 › Apple 이벤트의
  JavaScript 허용
- **Safari**: 설정 › 고급 › 웹 개발자용 기능 보기를 켠 뒤, 설정 › 개발자 ›
  Apple 이벤트의 JavaScript 허용

이 설정이 없으면 카드에 **Show** 버튼이 떠서 누르면 브라우저를 앞으로 가져옵니다.

### 삭제

1. 패널에서 Ultrabar를 종료하고, 응용 프로그램 폴더에서 휴지통으로 옮깁니다.
2. 원하면 설정 파일과, 연결해 둔 명령줄 도구도 지웁니다.

   ```sh
   defaults delete io.github.ultrabar.Ultrabar
   sudo rm /usr/local/bin/ultractl
   ```

3. **로그인 시 열기**를 켰었다면 **시스템 설정 › 일반 › 로그인 항목**에서
   Ultrabar를 뺍니다. **개인정보 보호 및 보안**의 블루투스와 자동화 항목에서도
   뺄 수 있습니다.

모드, 이퀄라이저처럼 헤드폰에 바꿔 둔 설정은 헤드폰 안에 저장돼 있어서
앱을 지워도 그대로 남습니다.

## 명령줄

`ultractl`은 앱 안에 들어 있습니다. 터미널에서 쓰려면:

```sh
sudo mkdir -p /usr/local/bin   # 새 애플 실리콘 맥에는 이 폴더가 없음
sudo ln -s /Applications/Ultrabar.app/Contents/MacOS/ultractl /usr/local/bin/ultractl
ultractl status
ultractl mode next
ultractl eq 2 0 -1
ultractl eq bass-boost
ultractl help
```

헤드폰은 제어 연결을 한 번에 하나만 받습니다. `ultractl`을 쓰기 전에 Ultrabar 앱을
종료하세요.

## 빌드

Xcode나 Command Line Tools가 있으면:

```sh
swift build
swift test
scripts/build-app.sh 1.0.0   # dist/Ultrabar.app과 zip
```

Command Line Tools만 있으면 `swift test`에 Swift Testing 위치를 알려 줘야 합니다.

```sh
F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
L=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
swift test -Xswiftc -F -Xswiftc $F -Xlinker -F -Xlinker $F \
  -Xlinker -rpath -Xlinker $F -Xlinker -rpath -Xlinker $L
```

`scripts/build-app.sh`는 Apple Silicon과 Intel용으로 함께 빌드합니다
(`UNIVERSAL=0`이면 이 맥 것만). `SIGN_IDENTITY`가 있으면 서명하고,
`NOTARY_PROFILE`이 있으면 공증합니다. 아이콘은 `swift scripts/make-icon.swift`로
다시 그립니다.

## 동작 방식

- 헤드폰은 Bose 앱이 쓰는 프로토콜인 BMAP을 블루투스 RFCOMM으로 주고받습니다.
  알아낸 내용은 [docs/PROTOCOL.md](docs/PROTOCOL.md)에 있습니다. Ultrabar는
  이 맥에 오디오 기기로 연결된 헤드폰에만 접속하므로, 휴대폰에서 듣던 헤드폰을
  빼앗아 오지 않습니다.
- macOS 15.4부터 다른 앱의 재생 정보는 Apple 프로그램만 읽을 수 있습니다.
  Ultrabar는 시스템 `perl`이 앱 안의 작은 라이브러리(`Adapter/MediaRemoteAdapter.m`)를
  불러오게 해서 읽습니다. [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter)가
  찾은 방법입니다. 이후 macOS에서 막힐 수 있습니다.

| 폴더 | |
|---|---|
| `Sources/BMAP` | 프로토콜: 패킷과 값, 블루투스 없음 |
| `Sources/HeadphoneKit` | 헤드폰 찾기와 통신 |
| `Sources/MacAudio` | CoreAudio로 출력 기기와 볼륨 |
| `Sources/Ultrabar` | 메뉴바 앱 |
| `Sources/ultractl` | 명령줄 도구 |
| `Adapter` | `perl`이 불러오는 재생 정보 라이브러리 |

## 자주 묻는 질문

**헤드폰과 얼마나 자주 통신하나요?**
패널이 닫혀 있으면 1분에 한 번 배터리, 현재 모드, 모드 목록을 읽고, 그 밖에는
헤드폰이 스스로 알려 주는 변화만 받습니다. 패널이 열려 있으면 현재 모드는 1초, 모드
목록은 3초마다 읽고, 섹션을 펼친 동안에는 이퀄라이저 0.5초, 헤드폰 설정 1초, 연결 기기
2초마다 읽습니다. 섹션을 접으면 그 섹션의 읽기도 멈춥니다. 휴대폰 Bose 앱에서 바꾼
내용은 헤드폰이 알려 주지 않아서, 읽어 오는 것 말고는 패널을 맞춰 둘 방법이 없습니다.
한 번 읽을 때 오가는 건 몇 바이트이고, 어차피 소리 때문에 열려 있는 블루투스 연결을
씁니다. 헤드폰 배터리에 주는 영향은 측정해 보지 않았습니다.

**맥 자원은 얼마나 쓰나요?**
M3 Pro, macOS 26에서 패널을 닫아 두면 CPU를 1분에 0.04초쯤 쓰고, 메모리는 67MB에
아래 `perl` 보조 프로그램 4MB를 더 씁니다.

**무엇을 수집하고, 어떤 권한이 필요한가요?**
맥 밖으로 나가는 건 없습니다. 네트워크 코드도, 분석 도구도, 계정도 없습니다. 헤드폰과
통신하려고 블루투스 권한을 받고, 음악 앱이나 브라우저 제어를 쓸 때만 자동화 권한을
받습니다. 손쉬운 사용이나 화면 기록 권한은 필요 없습니다. 설정, 내 이퀄라이저 프리셋,
다시 빨리 찾으려고 마지막으로 연결한 헤드폰 주소를 이 맥에만 저장합니다.

**`perl`이 왜 실행 중인가요?**
macOS 15.4부터 지금 재생 중인 정보는 Apple이 만든 프로그램만 읽을 수 있습니다.
Ultrabar는 시스템에 들어 있는 `/usr/bin/perl`을 실행해 앱 안의 작은 라이브러리
(`Adapter/MediaRemoteAdapter.m`)를 불러옵니다. Ultrabar가 켜져 있을 때만 실행됩니다.

**Bose 앱과 같이 써도 되나요?**
됩니다. 휴대폰에서 바꾼 내용이 1초쯤 안에 패널에 반영됩니다. 다만 헤드폰은 제어 연결을
한 번에 하나만 받아서, 앱이 켜져 있는 동안에는 `ultractl`을 쓸 수 없습니다.

**헤드폰에 안전한가요?**
Bose 앱이 보내는 것과 같은 명령만 보내고([docs/PROTOCOL.md](docs/PROTOCOL.md)),
펌웨어는 건드리지 않습니다. 다만 프로토콜을 바깥에서 알아낸 것이라, 펌웨어가 업데이트되면
동작이 달라질 수 있습니다.

## 문의와 제보

버그, 궁금한 점, 기능 제안, 다른 헤드폰에서 써 본 결과 등은
[이슈](https://github.com/m0joonKim/Ultrabar/issues)로 남겨 주세요.

## Claude Code로 만들었습니다

Ultrabar는 [Claude Code](https://claude.com/claude-code)로 Anthropic의
Claude Opus 5.5 모델을 사용해 작성했고, 실제 헤드폰으로 테스트했습니다.

## 고마운 분들

[bosectl](https://github.com/aaronsb/bosectl),
[based-connect](https://github.com/Denton-L/based-connect),
[sound-connect](https://github.com/aecca/sound-connect)의 프로토콜 분석과
[mediaremote-adapter](https://github.com/ungive/mediaremote-adapter)에 기대어
만들었습니다. [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)를 참고하세요.

## 라이선스

[MIT](LICENSE). 사용에 따른 책임은 사용자에게 있습니다. 비공식 프로토콜로
설정을 바꾸기 때문에, 드물게 헤드폰 초기화가 필요한 상태가 될 수도 있습니다.
