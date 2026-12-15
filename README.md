# MiniSaveRest (미니 휴식 경험치)

![MiniSaveRest: XP bar, character list and character details](screenshots/list.png)

**WoW Forever 전용** 경험치 바 애드온입니다. 지금 캐릭터의 경험치와 휴식 경험치를 작은 바로 보여 주고, 계정의 모든 캐릭터의 경험치·휴식 경험치·골드를 한 창에서 볼 수 있습니다. 접속하지 않은 캐릭터의 휴식 경험치는 캐릭터마다 다른 유산 **"충분한 휴식"** 등급까지 반영해 자동으로 계산합니다.

[English below](#english)

## 기능

- **경험치 바**
  - 시전바 크기의 작은 바입니다. 드래그해서 옮기고, 클릭하면 캐릭터 목록이 열립니다.
  - 표시 예: `Lv20 · 18623 / 23200 (80.3%) · 휴식 45%`. 휴식 부분은 휴식 경험치가 있을 때만 붙습니다.
  - 바가 좁으면 덜 중요한 것부터 줄여서, 경험치 %와 휴식 %가 끝까지 남습니다.
    - `18623 / 23200 (80.3%) · 휴식 45%` (레벨 생략)
    - `18.6k / 23.2k (80.3%) · 휴식 45%` (숫자 축약)
    - `80.3% · 휴식 45%` (경험치 숫자 생략)
    - `80.3% (+45%)` (“휴식” 글자 생략)
  - 같은 레벨 안에서는 경험치가 늘거나 휴식 경험치가 생기고 사라져도 표시 형식이 바뀌지 않습니다. 레벨업하거나 바 크기를 바꿀 때만 다시 정해집니다.
  - 휴식 경험치 구간을 옅은 파란색으로 겹쳐 그립니다. 10% 또는 5% 단위로 연한 구분선을 넣을 수 있습니다.
  - 최대 레벨(60)이면 빈 게이지만 보입니다.

  ![경험치 바](screenshots/bar.png)
- **캐릭터 목록**
  - 서버 종류(일반/전쟁/역할/하드코어)별로 묶어 보여 줍니다. 지금 서버가 맨 위입니다.
  - 열: 진영 아이콘(얼라이언스/호드)과 이름(직업 색), 레벨, 상태(휴식/일반/최대 레벨), 경험치 게이지와 값, 휴식 %, 휴식 최대치까지 남은 시간과 날짜(최대면 `Max`), 골드(금·은·동 아이콘)
  - 전문기술 쿨타임이 있는 캐릭터가 목록에 있으면 골드 왼쪽에 전문기술 칸이 생깁니다([아래 설명](#전문기술-쿨타임)).
  - **X** 버튼을 누르면 그 캐릭터를 "숨긴 캐릭터"로 옮깁니다. 숨긴 캐릭터 목록은 열 때마다 접혀 있고, 거기서 X를 누르면 다시 위로 돌아옵니다.
  - 캐릭터 줄에 마우스를 올리면 상세 정보가 나옵니다(휴식 최대치, 로그아웃 장소, 유산 등급, 전문기술 쿨타임, 마지막 접속).

  <img src="screenshots/tooltip.png" alt="캐릭터 상세 정보" width="290">
- **미니맵 버튼**
  - 클릭: 목록 열기/닫기
  - 우클릭: 옵션
  - 드래그: 미니맵 테두리를 따라 이동
  - 미니맵 옆 애드온 모음 버튼에서도 열 수 있습니다.
- **마우스 오버 미리보기** (옵션, 기본 꺼짐)
  - 바나 미니맵 버튼에 마우스를 올리면 간단한 목록이 뜹니다. X 버튼, 숨긴 캐릭터, 남은 시간 열은 빠집니다.
  - 지금 캐릭터가 최대 레벨이 아니면 그 캐릭터의 정보 창이 옆에 같이 뜹니다.
  - 미리보기 중에 클릭하면 전체 목록으로 바뀝니다.

## 휴식 경험치 계산

접속하지 않은 캐릭터는 마지막으로 저장된 값에서 지난 시간만큼 더해서 추정합니다.

| 항목 | 값 |
|------|-----|
| 쌓이는 속도 | 8시간마다 레벨 경험치의 5% |
| 휴식 장소 밖에서 로그아웃 | 속도 1/4 |
| 최대치 | 레벨 경험치의 150% |
| 유산 "충분한 휴식" 1등급마다 | 속도 +4%, 최대치 +4% (5/5면 +20%, 최대 180%) |

- 유산 등급은 캐릭터마다 접속할 때 유산 계통도에서 자동으로 읽습니다. 언어와 상관없이 주문 ID로 찾습니다.
- 접속 중인 캐릭터는 게임이 알려 주는 실제 값을 씁니다.
- 애드온 설치 후 **각 캐릭터로 한 번씩 접속해야** 목록에 나타납니다.

## 전문기술 쿨타임

| 아이콘 | 대상 |
|--------|------|
| 아케이나이트 주괴 | 연금술 변환(아케이나이트, 군단석, 정수). 쿨타임 하나를 공유하므로 아이콘도 하나입니다. |
| 달빛 옷감 | 달빛 옷감 |
| 소금 정제기 | 가방이나 은행에 있는 소금 정제기 |

- 쿨타임 중이면 흐린 아이콘과 남은 시간(`1일 14시간`, `5시간`, 2시간 미만이면 `1시간 20분`, `40분`), 사용할 수 있으면 밝은 아이콘만 보입니다.
- 캐릭터 줄에 마우스를 올리면 정확한 남은 시간과 끝나는 시각이 나옵니다.
- 각 캐릭터로 한 번 접속하면 표시되고, 접속하지 않은 동안에도 남은 시간이 줄어듭니다.
- 쿨타임이 짧은 변환(철→금, 미스릴→진은, 자연의 불꽃)은 표시하지 않습니다.

## 설치

1. [Releases](https://github.com/minidice/wow-addon-forever-MiniSaveRest/releases)에서 `MiniSaveRest-x.y.z.zip`을 받습니다.
2. 압축을 풀어 `MiniSaveRest` 폴더를 `World of Warcraft\_forever_\Interface\AddOns\`에 넣습니다.
3. 게임을 켜거나 `/reload` 합니다.

## 명령어

| 명령어 | 동작 |
|--------|------|
| `/msr` | 옵션 열기 |
| `/msr list` | 캐릭터 목록 열기/닫기 |
| `/msr reset` | 경험치 바 위치 초기화 |
| `/msr legacy` | 유산 계통도 내용을 채팅창에 출력 (문제 확인용) |
| `/msr cd` | 전문기술 쿨타임을 읽은 값을 채팅창에 출력 (문제 확인용) |

## 옵션

설정 > 애드온 > MiniSaveRest, 또는 `/msr`.

- **크기:** 바 가로·세로, 크기 초기화, 위치 초기화
- **목록 배경 불투명도:** 클릭해서 열 때(기본 95%), 마우스 오버 미리보기(기본 85%)를 따로 조절
- **슬라이더를 5 단위로 맞추기:** 크기와 불투명도 슬라이더에 함께 적용 (기본 켜짐)
- **표시:** 경험치 바 표시, 미니맵 버튼 표시 (기본 켜짐), 바/미니맵 버튼에 마우스를 올리면 목록 미리보기 (기본 꺼짐)
- **게이지 구분선:** 10% 단위(기본) / 5% 단위 / 표시 안 함
- **캐릭터 목록 표시 방식:** 팝업 창(기본, 드래그로 이동) / 바에 붙여서

## 지원 언어

한국어, English, Deutsch, Français, Español, Português, Русский, 简体中文, 繁體中文, Italiano.
영어·한국어 외의 번역은 원어민 검수를 거치지 않았습니다.

---

## English

An XP bar addon **for WoW Forever**. It shows your character's experience and rested XP in a small bar and lists experience, rested XP and gold for every character on your account. Rested XP for characters that are offline is estimated, including each character's own **Well Rested** legacy rank.

### Features

- **XP bar:** cast-bar sized, drag to move, click to open the character list. Shows `Lv20 · 18623 / 23200 (80.3%) · Rested 45%` (the rested part only when there is rested XP), a rested overlay, and optional subtle 10% / 5% dividers. Empty at max level (60).
  - On a narrow bar the text shortens in order of importance, so XP % and rested % stay visible the longest: `18623 / 23200 (80.3%) · Rested 45%` (level dropped) → `18.6k / 23.2k (80.3%) · Rested 45%` → `80.3% · Rested 45%` → `80.3% (+45%)`.
  - The form stays the same within a level, so the text does not jump around as XP grows or rested XP comes and goes. It is re-chosen on level-up or when you resize the bar.
- **Character list:** grouped by realm type, current one first. Alliance/Horde icon and name in class colour, level, state, XP gauge and values, rested %, time and date until rested is full (`Max` when full), gold with coin icons. **X** moves a character to the collapsed "Hidden characters" section; X there brings it back. Hover a row for details.
- **Profession cooldowns:** characters with transmutes (Arcanite, Legionite, essences; they share one cooldown), Mooncloth or a Salt Shaker get a small icon left of the gold. Grey with the time left (`1d 14h`, `5h`, below two hours `1h 20m`, `40m`) while cooling down, in colour when ready; hover the row for the exact time. Time keeps running for offline characters. The column only appears when a listed character has one. Transmutes with a short cooldown (gold, truesilver, elemental fire) are left out.
- **Minimap button:** click toggles the list, right-click opens options, drag moves it around the minimap. Also available from the addon compartment.
- **Mouse-over preview** (optional, off by default): hovering the bar or the minimap button shows a compact list (no X buttons, hidden characters or time column) with the current character's details beside it while it is below max level. Click to turn it into the full list.

![XP bar](screenshots/bar.png)

<img src="screenshots/tooltip.png" alt="Character details" width="290">

### Rested XP estimate

5% of the level's XP per 8 hours, a quarter of that when logged out outside a rest area, capped at 150% of the level's XP. Each rank of the **Well Rested** legacy talent adds 4% to both the rate and the cap (+20% and 180% at 5/5). The rank is read from the legacy tree by spell ID whenever a character logs in, so it works in every client language. Log in once on each character after installing so it appears in the list.

### Installation

Download `MiniSaveRest-x.y.z.zip` from [Releases](https://github.com/minidice/wow-addon-forever-MiniSaveRest/releases), extract the `MiniSaveRest` folder into `World of Warcraft\_forever_\Interface\AddOns\`, then start the game or `/reload`.

### Commands

`/msr` options · `/msr list` toggle the list · `/msr reset` reset the bar position · `/msr legacy` print the legacy tree (troubleshooting) · `/msr cd` print the cooldown readings (troubleshooting)

### Options

Bar width and height, reset size and position, list background opacity for click and preview, snap sliders to steps of 5, show the XP bar, show the minimap button, preview on mouse-over (bar / minimap button), gauge dividers (10% / 5% / none), and whether the list opens as a popup window or attached to the bar.
