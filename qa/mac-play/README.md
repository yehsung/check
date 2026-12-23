# 맥 게임 '실제 조작 한 판' — 클라우드 맥 시험

대표 결정 #d_zOfZdIJc7LQD, 상시 규칙 r_aApYP6hSxReM에 따른 시험이다. 맥 게임은 대표 손이나 대표 맥 화면에 기대지 않고, 직원이 GitHub 클라우드 맥에서 진짜 키보드와 마우스로 한 판을 끝까지 둔다. 영상 판정도 직원(AI)이 한다.

| 무엇 | 어디 |
|---|---|
| 앱 쪽 시험 문(인자가 없으면 아무것도 안 함, 맥 앱스토어 판엔 없음) | `Sources/check/CheckPlayProbe.swift` |
| ① 한 판 순서(XCUITest) | `qa/mac-play/CheckPlayUITests/TankPlayUITests.swift` |
| ③ 화면 찍기 → 판단 → 입력 고리 도구 | `qa/mac-play/player/MacPlayer.swift` |
| 클라우드 실행 | `.github/workflows/mac-play-qa.yml` |

**대표 맥에서 돌리지 않는다.** XCUITest, CGEvent, cliclick은 진짜 커서와 키보드를 잡는다. 로컬에서는 빌드(`xcodebuild build-for-testing`, `swiftc`)까지만 한다.

## 돌리기
- 실험 가지 `qa/mac-play-*`에 올리면 돈다. 손으로 돌릴 때는 `gh workflow run mac-play-qa.yml --ref <가지>`를 쓴다(공개 저장소에 올리는 일은 대표 카드를 먼저 받는다).
- 걸리는 시간은 앱 빌드(유니버설) 약 20~30분과 한 판 최대 8분, 고리 2.5분이다.

## ② 판정 순서(직원이 한다)
1. 받기: `gh run download <run id> -n mac-play-<run id> -D <작업 폴더 안 새 폴더>`
2. 먼저 볼 것
   - `attachments/`: `play-report`(조작별 확인표와 순서 기록)와 걸음마다 찍은 화면 `NNN-이름.png`. 이름 대조는 `manifest.json`으로 한다.
   - `play-state.jsonl`: 앱이 0.2초마다 남긴 엔진 상태(단계, 판, 목숨, 내 자리, 포탄, 지뢰)와 판 상자 화면 자리.
   - `perm.txt`: 이 러너에서 손쉬운 사용, 이벤트 보내기, 화면 기록 권한이 있었는지.
3. 영상
   - `play-screen.mov`가 있으면 장면을 뽑는다: `ffmpeg -i play-screen.mov -vf fps=2 frames/%04d.png`
   - 없거나 비었으면(화면 기록 권한 막힘) 걸음 화면을 이어 붙인다: `ffmpeg -framerate 2 -pattern_type glob -i 'attachments/*.png' -pix_fmt yuv420p play.mp4`
4. 묻는 셋, 하나씩 화면을 보고 적는다(확인표 숫자만 믿지 않는다)
   - **누르면 움직였나**: `move-d/a/s/w` 화면에서 내 탱크가 그 방향으로 옮겨 갔는지 본다. 확인표의 이동 거리(누름 15번 · 누르고 있기)와 맞는지도 본다.
   - **쏘면 나갔나**: `fire-N` 화면에 내 탱크에서 나간 포탄이 보이고 포탑이 과녁 쪽을 보는지 본다. `mine` 화면에 지뢰가 놓였는지 본다.
   - **판이 끝났나**: 마지막 `result` 화면에 결과 카드(점수, 다시)가 떴는지 본다. `timeout`이면 실패다.
   - 그 밖에 판이 굳은 장면, 그림 겹침, 커서와 겨눔 어긋남, 글 잘림처럼 사람이 보면 이상한 것도 적는다.
5. 출시 결재 카드 확인표에 맥 줄을 채운다: 했음/안 했음, 무엇으로(클라우드 맥 XCUITest와 run 주소), 영상(자료 id), 안 됨인 조작. 안 해 본 것은 맨 위에 둔다.

## ③ 새 게임 탐색 플레이
`macplayer loop`는 한 걸음마다 판 화면을 찍고(`loop/frame-NNN.png`), 상태로 다음 수를 정하고, 진짜 마우스와 키 이벤트를 넣는다. 그 뒤 상태가 바뀌었는지 `loop/loop.jsonl`에 남긴다. 지금 '판단'은 정해진 규칙이다. 그 자리에 AI가 찍은 화면을 보고 고르는 수를 넣으면 새 게임 탐색 플레이가 된다.

## 산타 보스전(12-22 · 대표 #d_h7ztTnuhci5N — 공개 저장소 실험 가지 `qa/mac-play-santa-1222`)
- 앱 문: `--check-play-probe santa [--check-play-log 경로] [--check-play-god]` → `Sources/check/CheckPlaySanta.swift`.
  로그인 없이 게임 창을 열고, 시작 · 잡기는 서버 대신 이 문이 답한다(운영 서버 0건). 판 상태는 웹 `__xg` 를 읽기만 해
  숨은 칸 `santa-state`(손쉬운 사용) · 기록 파일로 낸다. 창을 닫으면 1.5초 뒤 다시 연다(닫는 길 셋을 다 눌러 보게).
- ① XCUITest `SantaPlayUITests`: 스페이스 시작 → ← → 짧게 누름(참고) → 마우스 따라오기 → 판 클릭 던지기 → [던지기] 단추
  → 다른 앱으로 가서 멈춤 · 돌아와 스페이스 → 판 끝까지(피하지 않음) → [다시 도전] → 닫기 단추 → [시작] 단추 → Esc.
- ④ 들어가기 `entryplayer`(0.4.12부터): 앱을 `--check-play-entry` 로 띄우면 창을 스스로 열지 않는다. 메뉴 막대 아이콘 → 오른쪽 줄 [산타], 메뉴 막대 아이콘 → [상점] → 산타 칸 → [도전] 을 진짜 마우스로 누르고, 뜬 창에서 `macplayer santa` 가 한 판씩 둔다. 결과 = `entry-rail` · `entry-shop` 폴더(entry.jsonl · 화면 · screen.mov)와 `entry-result.txt`.
- ③ 고리 `macplayer santa`: `--check-play-god`(맞아도 하트 안 줆)로 띄워 ← → **누르고 있기** · 스페이스로 산타를 잡고
  잡은 화면(가짜 서버 인정 ok)에서 [나가기]. 판정 기준: 좌우 누르고 있기 각 20pt 넘게 · 던짐 1번 넘게 · 잡음 · [나가기]로 닫힘.
- 판정(②): play-screen.mov(①) · loop-screen.mov(③) · 첨부 화면 · play-report · loop/loop.jsonl.

## 아잉 윷놀이(가지 이름에 yut)
- 앱 문: `--check-play-probe yut --check-play-seed 1928` → `Sources/check/CheckPlayYut.swift`. 윷 결과만 정해 두고, 규칙 · 화면 · 누름 길은 앱 그대로다.
- `YutPlayUITests`: 로비 [컴퓨터와 1:1] → 던지기 → 말 고르기 · 바꾸기 · 취소 → 갈 곳 누르기(잡기 · 업기 · 나가기) → 결과 → [한 판 더] → [나가기]. 결과는 `yut/` 폴더(screen.mov · play-state.jsonl · attachments).
- 가지 이름에 santa 와 yut 가 함께 있으면 윷 한 판을 먼저 두고 산타 순서를 그대로 돈다.
