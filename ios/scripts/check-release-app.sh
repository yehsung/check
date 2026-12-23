#!/usr/bin/env bash
# Release 앱 번들 계약 검사(dbase-fix). TestFlight 에 올릴 .app 을 이걸로 먼저 잰다 — 0 이 아니면 올리지 않는다.
#
# 사용: ios/scripts/check-release-app.sh <AingCheck.app 경로>
#   예: xcodebuild -project ios/AingCheck.xcodeproj -scheme AingCheck -configuration Release \
#         -destination 'generic/platform=iOS' -derivedDataPath <dd> CODE_SIGNING_ALLOWED=NO build
#       ios/scripts/check-release-app.sh <dd>/Build/Products/Release-iphoneos/AingCheck.app
#
# 보는 것
#  1. 데모 픽스처 폴더(Fixtures)가 번들 어디에도 없다 — SwiftPM 리소스는 구성과 무관하게 복사되므로 앱 타깃의 Release 빌드 단계가 지운다.
#  2. 앱·위젯 바이너리 strings 에 맥 전용 쓰기 경로·데모 흔적이 0건이다(SPEC-ios §0-2 — 컴파일에서 사라졌다는 증거).
#     읽기 경로(work_status_devices GET · focus_mode 조회 칸)와 실시간 소켓 keepalive(heartbeat · heartbeatAck — 근무 하트비트가 아니다)는
#     폰도 쓰므로 여기서 보지 않는다. 근무 하트비트(맥 heartbeat(…) 메서드)는 아래 심볼 검사와 소스 계약 테스트가 본다.
#  3. nm 심볼에 데모·스텁·맥 전용 메서드 이름이 0건이다.
#     ★ 2026-10-19: 이 검사 하나만 믿지 마라. Swift 는 **낱말 치환**으로 망글링해서 `MobileDemoMissionsRoute` 가
#       `0B17DemoMissionsRoute` 로 적힌다 — `MobileDemo` 라는 글자가 심볼에 아예 없다. 그래서 2번(strings · 리플렉션
#       메타데이터)이 데모 격리의 **주된 증거**이고, 3번은 보조다. 치환된 꼴(`<길이>Demo…` · `<길이>Stub…`)도
#       같이 센다 — 길이 숫자가 앞에 붙는 모양이라 평범한 영어 심볼과는 겹치지 않는다.
#
# ★ 2026-09-18: `join_team` · `create_team` · `/auth/v1/signup` 을 금지 목록에서 **뺐다**. 폰이 가입을 받게 됐기 때문이다
#   (앱스토어 정식 출시 준비 — 폰에서 가입을 못 하면 스토어에서 받은 사람은 로그인 벽만 본다). 이 셋은 본인 계정에만 작용하고
#   남의 세션·근무 시간·찌르기를 건드리지 않는다 — 원래 금지의 이유(R1~R4)에 해당하지 않았고, '폰 범위 밖'이라는 범위 결정이었다.
#   나머지 목록은 그대로다: 그것들은 부르는 순간 남의 데이터가 틀어진다.
#  4. 앱을 열지 않고 도는 알림 액션(w10 에서 걷어냄 — MESSAGE 답장 · 읽음, GOMOKU_INVITE 거절)의 식별자 · 답장 실패 안내 알림 ·
#     텍스트 입력 액션 클래스 참조가 0건이다(strings · nm). 이전 Release 바이너리(w4/int)에는 모두 있었다 — 되살아나면 여기서 잡힌다.
#  5. **그 버전의 기능 문구가 앱 바이너리에 실제로 있다**(1.0.30 — 1.0.29 줄 그대로 · 산타 보스전 + 1.0.28 언덕 묘기 코스 + 1.0.27 답장 · 지우기 · 집중 예약 · 제보 알림 · 이의 신청 · 날짜 넘김 점수 · 1:1 나가기 확인 · 로그아웃 확인 · 맥 전용 미션 · 눈사람 잠긴 칸 · 첫 안내 콕 · 탱크 1:1 + 1.0.26 게임 쉬는 중 안내 + 1.0.25 그룹 사진 필수 · 끊김 한 줄 · 부르기 · 반응 · 로그인한 기기 · 내 주간 목표 · 제보 이어 쓰기 · 눈사람 · 첫 안내 · 집중 모드 · 운영자 공지 · 같은 그룹 게임 막기 + 1.0.24 대화방 글 가리기 · 1:1 알림 끄기 · 사진 저장 · 크리스마스 미션 · 내보내짐/해산 한 줄 · 제보 진단 줄 · 얼굴 규칙 · 이름 가림 안내 · 그룹 사진 바꾸기 · 루비 내역 + 1.0.23 사람 프로필 두 줄 · 그룹 사진 공개 주소 머리 + 1.0.22 세 줄 + 1.0.20 줄 그대로: 그룹 화면 · 그룹 대화방 · 그룹 확성기 · 로그인 전 초대 띠 · 소셜 가입 문 · 첫 소셜 로그인 만 14세 · 계정 삭제 다른 계정 · 그룹 별명 설명 · 1.0.19 바닥 한 줄).
#  4.5 **길건너 아잉이 모델이 번들에 있다**(없으면 게임이 보라색 공으로 조용히 접힌다).
#  4.6 **산타 보스전 게임 파일이 번들에 있다**(1.0.29 — 없으면 [도전]을 눌러도 판 화면이 빈다).
#     ★ 이 표는 **릴리스마다 그 버전 것으로 옮긴다**(맥의 버전 고정 시험과 같은 관행). 안 옮기면
#       게이트가 옛 기능만 재서, 새 기능이 문구 없이 나가도 초록이다. 1~4 가 "없어야 할 것이 없다" 를 재는 데 비해
#     이것은 "있어야 할 것이 있다" 를 잰다. 왜 필요한가: 폰 뷰는 전부 `#if os(iOS)` 안이라 맥 `swift test` 가 한 줄도 보지 못하므로
#     (저장소 메모 '폰 뷰는 맥 스위트가 못 본다') 문구 표(`TetrisPhoneText`)가 **아무 화면에도 안 붙은 채로** 초록일 수 있다.
#     그러면 Swift 가 그 리터럴을 Release 에서 걷어 가고 기능이 글자 없이 나간다 — 이 검사가 그 구멍이다.
set -euo pipefail

APP="${1:?AingCheck.app 경로를 주세요}"
[[ -d "$APP" ]] || { echo "error: $APP 이 없다" >&2; exit 2; }

fail=0
report() { echo "FAIL: $*"; fail=1; }

fixtures="$(find "$APP" -type d -name Fixtures 2>/dev/null || true)"
[[ -z "$fixtures" ]] || report "데모 픽스처 폴더가 번들에 있다: $fixtures"
demo_json="$(find "$APP" -type f \( -name 'rpc.*.json' -o -name 'rest.*.json' -o -name 'auth.*.json' \) 2>/dev/null || true)"
[[ -z "$demo_json" ]] || report "픽스처 모양의 JSON 이 번들에 있다: $demo_json"

STRINGS_PATTERN='take_pokes|work_tick|close_abandoned|ultra_wallet_sync|buy_ultra|poke_user|ultra_poke|away_sync|token_usage_device_monthly|token_usage_monthly|app_build|app_version|AingCheckDemo|demo\.aingcheck|forbidden on phone|MobileStub|MobileDemo|MESSAGE_REPLY|MESSAGE_READ|GOMOKU_DECLINE|aingcheck\.local\.|aingcheck_local'
SYMBOL_PATTERN='MobileDemo|[0-9]Demo[A-Z0-9]|[0-9]Stub[A-Z0-9]|MobileStubURLProtocol|MobileForbiddenCalls|MobileKeychainProbe|takePokes|workTick|WorkTickGate|syncUltraWallet|updateAppVersion|closeAbandonedSessions|upsertStatusDevice|reportDeviceInput|sendUltraPoke|UNTextInputNotificationAction|postLocalNotice'

binaries=("$APP/AingCheck")
for appex in "$APP"/PlugIns/*.appex; do
  [[ -d "$appex" ]] || continue
  name="$(basename "$appex" .appex)"
  binaries+=("$appex/$name")
done

for bin in "${binaries[@]}"; do
  [[ -f "$bin" ]] || { report "바이너리가 없다: $bin"; continue; }
  hits="$(strings -a "$bin" | grep -E "$STRINGS_PATTERN" | sort | uniq -c || true)"
  [[ -z "$hits" ]] || report "$(basename "$bin") strings:"$'\n'"$hits"
  symbols="$(nm "$bin" 2>/dev/null | grep -E "$SYMBOL_PATTERN" | head -5 || true)"
  [[ -z "$symbols" ]] || report "$(basename "$bin") 심볼:"$'\n'"$symbols"
  echo "checked $(basename "$bin") ($(stat -f %z "$bin") bytes)"
done

# ⚠️ **Debug 산출물에 돌리지 마라 — 전부 0회로 나온다.** Debug 에서는 앱 본체(`AingCheck`)가 89KB 짜리 껍데기이고
#   코드가 전부 `AingCheck.debug.dylib`(114MB)에 있다(Xcode 의 Debug Dylib · 프리뷰 지원). 2026-10-30 에 실측했다:
#   세 줄을 재서 전부 0회였다. 0 은 **막는** 쪽이라 거짓 초록은 아니지만, 모르고 돌리면 "기능이 통째로 빠졌다"는
#   틀린 결론으로 시간을 버린다. **Release 아카이브로 돌려라**(기대 횟수도 아카이브로 재서 박는다).
#
# ── 5. 기능 문구 (1.0.30 — 1.0.29 줄 그대로(그룹 사진 자르기 고침은 새 글이 없다) · 산타 보스전 + 1.0.28 언덕 묘기 코스 + 1.0.27 답장 · 지우기 · 집중 예약 · 제보 알림 · 이의 · 날짜 넘김 · 나가기 확인 · 로그아웃 · 맥 전용 미션 · 눈사람 · 첫 안내 콕 · 탱크 + 1.0.26 게임 쉬는 중 + 1.0.25 사진 필수 · 끊김 · 부르기 · 반응 · 기기 · 주간 목표 · 제보 이어 쓰기 · 눈사람 · 첫 안내 · 집중 · 공지 · 게임 막기 + 1.0.24 가리기 · 알림 끄기 · 사진 저장 · 크리스마스 · 해산 · 진단 줄 · 얼굴 규칙 · 이름 가림 · 그룹 사진 바꾸기 · 루비 내역 + 1.0.23 사람 프로필 · 그룹 사진 주소 머리 + 1.0.22 세 줄 · 1.0.20 줄 그대로: 그룹 · 대화방 · 그룹 확성기 · 초대 띠 · 소셜 가입 문 · 만 14세 · 삭제 다른 계정 · 그룹 별명 · 1.0.19 바닥 한 줄) ───
#
# ★ **1.0.22(build 39) 새 글자는 셋이다** — "그룹 바꾸기"(16B · `GroupsText.pickerHint` · 지금 탭 그룹 카드 이름 단추의 보이스오버 힌트),
#   1:1 보내기 거절 까닭 둘(코어 `MessageNoticeText.forbiddenWord` · `.suspended` — 버그 개선 19d489cf, 대표 #d_cheSRWSmuVmk).
#   build 38 은 첫 줄만 있었다(꺼짐 고침 · 거절 까닭을 담아 39 로 다시 올림). 꺼짐 고침(a98cd718 · 방향 전환 실패 콜백 @Sendable)은 글자가 없다 — `V1021OrientationIsolationTests`.
#   1.0.21 소스(22c8a0f3)에 0회이고 다른 리터럴 안에 없다. 나머지 1.0.22 손질은 글자가 아니라 흐름 · 그림이라 시험이 잰다:
#   · 대화방 보내는 사람 사진 · 묶음(공용 `GroupChatRuns`) · 사진 캐시 · 아잉이 이모티콘(1:1 과 같은 글자) — `V1022GroupChatTests`.
#   · 지금 탭 칩 줄 없앰 · 이름 팝업(`GroupsRules.pickerEntries`) · [모두 읽음] 그룹 대화방 서버 읽음 — `V1022GroupChatTests`.
#
# ★ **1.0.21(build 37)은 새 글자가 없다** — group 모드 지금 탭 고침(옛 팀 읽기 대신 내 그룹 · 그룹 현황, 대표 #d_U4qvvMmor01y)뿐이라
#   1.0.20 줄을 그대로 바닥으로 잰다. 고침은 흐름이라 여기서 못 잰다 — `V1021GroupNowTests`(memberships 403 에서도 근무 버튼).
#
# ★ **1.0.20 에서 이 게이트가 못 재는 것** — 숨기지 말고 적어 둔다(그룹 개편 판 · 대표 #d_B5O4wZWn0tLx 11-29 제출):
#   · **'팀→그룹' 글자**: 옛 글자를 실행 중에 바꿔 읽어(`MobileGroupWording.apply`) 새 글자가 바이너리에 없다 — `V1020GroupWordingTests`.
#   · **그룹 없이 혼자 근무 · 상태 카드 그룹 목표**: 판정 고침이라 새 글자가 없다 — `V1020PersonalWorkTests`.
#   · **대화방 글 신고 "이 글 신고하기"**: 맥 · 코어와 같은 글자라 횟수가 판을 증명하지 못한다 — `V1020GroupsSyncTests`(길게 누르기 배선).
#   · **계정 삭제 다시 확인(매번 새로 로그인 · 빈 계정 정리 · 그만두기) · 애플 철회**: 흐름이다 — `V1020DeletionReauthTests` ·
#     `V1020SocialAccountDeletionTests` · 11-27 실기기 한 바퀴(애플 로그인 → 삭제 → 철회 → 서버 0).
#   · 그룹 화면 · 구글 · 애플 단추는 켜는 날 전엔 숨어 있다(서버 문) — 글자는 바이너리에 있으므로 여기서 잰다.
#
# 왜 `strings | grep` 이 아니라 python 바이트인가: `strings` 는 C 로케일의 '출력 가능한 글자' 만 잇는다 — 한글 바이트는
# 그 집합에 없어서 잘려 나가고, `grep -a` 로도 안 잡힌다(저장소 메모 '산출물 검증엔 빌드 시각이 필요하다' 의 그 자리).
# 그래서 UTF-8 바이트를 **그대로 세는** 길 하나만 믿는다.
#
# ★ **UTF-8 15바이트 이하 리터럴은 여기서 잴 수 없다**(2026-10-22 실측 — 이 게이트가 1.0.12 에서 거짓 빨강을 냈다).
# Swift 의 작은 문자열 최적화는 15바이트까지를 `String` 안에 **즉치값으로** 접어 넣는다 — 그러면 최적화 빌드에
# 그 바이트열이 **아예 없다**. 경계는 15/16 에서 깨끗하게 떨어진다(서로 접두사가 아닌 문자열로 재서 확인:
# 6·12·14·15바이트 0회, 16·17바이트 1회). **언어 문제가 아니다** — ASCII `sticker-joy`(11바이트)도 0회다.
# 이모티콘 전선 토큰 `[아잉:기쁨]` 이 정확히 15바이트여서 Release 0회 · Debug 2회가 나왔다.
#
# ⚠️ **경계를 잴 때 서로 포함되는 문자열을 쓰지 마라.** 처음엔 `0123456789abcde`(15)를 `0123456789abcdef`(16)과
#    같이 넣었다가 "15바이트가 살아남았다" 는 **거짓 반례**를 얻었다 — 긴 쪽 하나가 짧은 쪽까지 '있다' 고 말한
#    것이다. 아래 '짧은 낱말을 쓰지 않는 까닭' 과 **같은 함정**인데 그걸 재는 프로브에서 다시 밟았다.
# 그 여섯 토큰은 대신 `Tests/CheckMobileKitTests/V1012StickerMobileTests.swift` 가 **값으로** 못 박는다 —
# 바이트를 세는 것보다 그쪽이 본디 더 강한 검사다. 여기에는 **16바이트 이상**인 문구만 적어라.
#
# 왜 `판돈` · `기권` 같은 **짧은 낱말을 쓰지 않는가**: 바이너리에서 못 찾기 때문이 아니다(2026-10-21 실측 — 6바이트
# `기권` 도 1회 잡힌다). 부분 글자라서 그 낱말을 품은 **모든 리터럴**이 함께 세어지고(`판돈을 고르세요` ·
# `기권하면 판돈을 잃어요` · 규칙 본문 …) 화면이 문장 하나를 늘릴 때마다 수가 흔들린다. 그래서 **문구 표의 리터럴을
# 통째로** 쓴다 — 아래 표의 글자는 전부 폰 문구 표(`GamesRummyText` · `GamesMiniGameText` · `NowText` · `MeText` · `RankingsText`)와 코어 `AvatarRemovalText` 의 값과 한 글자까지 같다.
#
# ★ **1.0.17 — 아홉 줄을 잰다. 기대 횟수는 build 29 아카이브(디바이스 · Release, 2026-11-04 01:17 KST)로 잰 값 — 아홉 줄 모두 1회**(바이트는 2026-11-04 계산).
#   제출판 build 30(맥 0.3.76 main 병합 뒤, 2026-11-04 13:25 KST 아카이브)도 아홉 줄 모두 1회 · 금지 0 으로 같았다.
#   후보는 전부 **1.0.16 소스(e78bb293)에 0회**이고, 지금 소스에서 **다른 리터럴 안에 들어 있지 않다**(주석 · 데모 픽스처 JSON 은 바이너리에 없다)를 확인했다.
#   사람을 골라 신청하거나 로봇과 연습해 보세요              62B  ReversiPhoneText.idleLine — 게임 탭 다섯째 카드 · 로비
#   리버시 규칙 · 흑 선공 · 한 수 30초                      47B  ReversiPhoneText.subtitle — 카드 부제
#   로봇과 연습하기                                        22B  ReversiPhoneText.aiButton — 로봇 연습 입구
#   한 번 더 시간이 지나면 져요                              38B  ReversiPhoneText.autoStreakWarning — 판 화면(자동 착수 두 번째)
#   판만 보여 줘요 · 관전자는 둘 수 없어요                   54B  ReversiPhoneText.watchCaption — 관전 판
#   끝난 판은 3분 동안만 볼 수 있어요                        46B  ReversiPhoneText.watchTailCaption — 관전 판
#   술 한잔 선물 전용                                       24B  DrinkGiftText.lockedCaption(코어) — 상점 · 고르기 이슬 잠긴 칸
#   집중 모드에서는 메시지를 보낼 수 없어요. 맥에서 …        105B MessageNoticeText.senderFocused(코어) — 입력줄 · 목록 위 한 줄(내 집중)
#   2~4명이 숫자 타일로 묶음을 만들어 랙을 먼저 비우는 게임   77B  **1.0.16 바닥 한 줄**(GamesRummyText.subtitle). 병합이 앞 판 기능을 떨어뜨리면 여기서 잡힌다.
#   ⚠️ 1.0.16 의 나머지 열두 줄은 **뺐다.** 이 판을 증명하지 못한다.
#   ⚠️ **넣지 마라 — 판을 증명하지 못하는 후보 일곱**(1.0.17 검토 지적):
#     · 1.0.16 바이너리에 이미 있다: "지금 대결 중인 판이 없어요"(GamesChessText) · "순위를 불러오고 있어요"(GamesTetrisDuelText) ·
#       "보낸 신청의 답을 기다리고 있어요"(GamesTetrisDuelText) — 리버시 화면이 같은 글자를 써도 옛 화면이 이미 싣고 있었다.
#     · 다른 리터럴 안에 그대로 들어 있다(두 번 세어진다): "시간이 지나 자동으로 놓이는 중이에요"(⊂ "상대 시간이 지나 …") ·
#       "로봇과 둔 판은 루비·전적·순위에 남지 않아요"(⊂ 규칙 줄) · "여러 줄이 한 번에"(⊂ 규칙 줄) · "이슬 아잉이"(⊂ DrinkGiftText.body ·
#       CharacterCatalog · MeCharacterCardData 셋에 있다).
#     아래 표 안의 쌍끼리만 포함 관계를 막으므로(아래 python) 표 밖 리터럴과의 겹침은 사람이 거른다.
#
# ★ **1.0.17 에서 이 게이트가 못 재는 것** — 숨기지 말고 적어 둔다:
#   · **메시지 서식 · 골라 복사**: 새 화면 글자가 없다(편집 메뉴는 iOS 것 · [신고]는 앞 판 글자). `V1017ChatMarkdownMobileTests` ·
#     `V1017BubbleSelectionMobileTests` 가 규칙 · 배선을 잰다.
#   · **집중 칩**: "집중"(6B) · "집중 중"(10B)은 15바이트 이하라 못 잰다 — 긴 문장(senderFocused)을 대신 잰다. `V1017FocusRowsMobileTests`.
#   · **이슬 그림**: 번들 PNG 두 장 · 카드 HEIC 다. `BaseComponentTests`(맥 원본과 픽셀) · `IsulAltKitTests`(대체 꾸러미)가 잰다.
#   · **처리방침 개정**: 앱 바이너리가 아니라 GitHub Pages(main 푸시)다. `V1017PrivacyPolicyFactsTests`.
#   게이트에 억지로 짧은 글자를 넣지 마라.
#
# ※ 기대값은 **아카이브(디바이스 · Release)로 재서** 박는다. **시뮬레이터 Release 는
#   같은 글자를 2회로 센다**(구성이 다르다 — 실측) → 기대값은 반드시 아카이브로 재라. 아직 안 쟨 줄은 `None` 으로 두면
#   된다(`None` = "0 이면 막고, 수는 알리기만 한다").
# **0 이면 막고, 기대와 다르면 알리기만 한다.** 화면이 문장을 하나 늘리는 것은 정상이고(수가 오른다), 쓰이지 않는
# 리터럴이 Release 에서 걷히는 것도 정상이다(수가 내린다). 막아야 하는 것은 **그 글자가 아예 없는** 바이너리다 —
# 그건 문구 표가 화면에 안 붙었다는 뜻이고, 글자 없이 나간 기능은 사용자가 쓸 수 없다.
# ── 4.5 자산 존재: 길건너 아잉이 모델 ────────────────────────────────────────────────────────────
# `aing.scn` 이 번들에 없으면 길건너는 **보라색 공**으로 조용히 접힌다(`CrossyPalette.fallbackAing`). 로그 한 줄만
# 남고 빌드는 초록이다. 커밋에서 4.7MB 바이너리가 빠지거나 `.copy` 가 번들에 안 남기면 그대로 출시된다.
# 경로는 2026-10-30 에 실제 산출물에서 확인했다(`.copy("Resources/Art")` 가 폴더째 남긴다).
crossy_model="$APP/check_CheckMobileKit.bundle/Art/aing.scn"
if [[ ! -f "$crossy_model" ]]; then
  report "길건너 아잉이 모델이 번들에 없다 — 게임이 보라색 공으로 접힌다: $crossy_model"
else
  model_size="$(stat -f%z "$crossy_model")"
  if (( model_size < 1000000 )); then
    report "길건너 모델이 너무 작다(${model_size}바이트) — 빈 파일이나 LFS 포인터일 수 있다"
  else
    echo "OK: 길건너 모델 ${model_size}바이트"
  fi
fi

# ── 4.6 자산 존재: 산타 보스전 게임 파일(1.0.29) ─────────────────────────────────────────────────
# 판 화면은 번들 `Web/santa-boss.html` 한 장이다(`.copy("Resources/Web")`). 없거나 비면 [도전]을 눌러도 판이 빈 채로 뜬다.
# 자체 완결이어야 한다(외부 주소 0 · 다리 이름 SantaBoss).
santa_html="$APP/check_CheckMobileKit.bundle/Web/santa-boss.html"
if [[ ! -f "$santa_html" ]]; then
  report "산타 보스전 게임 파일이 번들에 없다 — 판 화면이 빈다: $santa_html"
else
  santa_size="$(stat -f%z "$santa_html")"
  if (( santa_size < 100000 )); then
    report "산타 보스전 게임 파일이 너무 작다(${santa_size}바이트)"
  elif ! grep -q "SantaBoss" "$santa_html" || grep -q "https\?://" "$santa_html"; then
    report "산타 보스전 게임 파일이 다리 이름이 없거나 외부 주소를 부른다"
  else
    echo "OK: 산타 보스전 게임 파일 ${santa_size}바이트 · sha256 $(shasum -a 256 "$santa_html" | cut -c1-16)"
  fi
fi

app_bin="${binaries[0]}"
if [[ -f "$app_bin" ]]; then
  feature_report="$(python3 - "$app_bin" <<'PY'
import sys

# 횟수 `None` = **아직 안 쟀다**(아카이브로 확정한다). 0 이면 막고, 수는 알리기만 한다. 1.0.20 여덟 줄은 11-27 빌드 36 아카이브로 재서 확정.
want = [
    # 1.0.29 — 산타 보스전(#d_QmJ1jLpaIHAt · 스위치 santa_boss). 횟수는 12-22 build 46 아카이브 실측(게이트 59/59). 탱크 1:1 이동 · 윷 도착 고리 고침은 새 글이 없다. 판 화면 글은 번들 HTML(4.6)이라 여기서 안 센다.
    ("잡으면 내 캐릭터가 돼요", 1),                                     # 미션 산타 줄 부제(`SantaBossCopy.subtitle`)
    ("산타 보스를 잡으면 받아요", 1),                                   # 상점 산타 잠긴 칸 안내(`SantaBossCopy.lockedHint`)
    # 1.0.28 — 언덕 묘기 코스(#d_I46mw2DgbD4Q · 혼자 스위치 hill_stunt). 횟수는 12-20 build 45 아카이브 실측(게이트 57/57). 맑은 유리(#d_iObO6Siq1q2L)는 새 긴 글이 없다('더 보기' 10B — 못 잰다).
    ("공중에서 한 바퀴 돌면 커피 +20%", 1),                              # 묘기 코스 하는 법 줄
    ("고리에서 떨어졌어요", 1),                                       # 묘기 코스 고리 넘어짐 한 줄
    # 1.0.27 — 새 기능마다 16B 넘는 글 하나(스위치가 꺼져도 글자는 있다). 잠금 화면·홈 위젯 글은 위젯 확장 바이너리라 여기서 안 센다. 횟수는 12-19 build 44 아카이브 실측.
    ("나에게 답장", 1),                                               # 답장하기(`ChatReplyText.toMe`)
    ("상대 화면에도 ‘지운 글이에요’로 바뀌어요. 이미 간 알림은 남아요.", 1),     # A06 보낸 글 지우기(`ChatUnsend.confirmBodyDirect`)
    ("정한 시간이 되면 집중 모드가 저절로 켜지고, 끝나면 꺼져요. 한국 시각 기준이에요.", 1),  # A11 집중 모드 예약(`FocusScheduleText.description`)
    ("보낸 제보에 답장이 오거나 신고 검토가 끝나면 알려 줘요.", 1),           # A09 알림 줄(`MeText`)
    ("이용 정지 이의: ", 1),                                          # A15 이의 신청(`SuspensionAppeal.draftPrefix`)
    ("점수를 못 올렸어요 — 그사이 날짜가 바뀌었어요", 1),                     # 끊긴 동안 점수 자정까지(`MiniGamePendingSubmit.dayPassed`)
    ("지금 나가면 이 판은 져요.", 1),                                   # 3번 1:1 나가기 확인(`GamesDuelLeave`)
    ("근무도 끝내고 로그아웃", 1),                                       # 9번 근무 중 로그아웃(`MeText.signOutEndingWork`)
    ("맥에서 할 수 있어요", 1),                                         # F12 맥 전용 미션 줄(`MeText.macOnlyMissionCaption`)
    ("얻는 방법은 1월에 공개돼요", 1),                                    # 눈사람 잠긴 칸(`SnowmanAingShowcase.lockedHint`)
    ("1:1 대화와 그룹 대화방에서 이야기하고, 맥 앱에서는 콕 찔러 가볍게 인사할 수 있어요.", 1),  # 11번 첫 안내(`MobileFirstRunGuide`)
    ("탄은 벽에 세 번까지 튕기고, 1초에 한 발 나가요", 1),                     # 탱크 1:1 하는 법(`GamesTankDuelLobbyLines`)
    # 1.0.26 — 서버 게임 스위치 안내 한 줄(16B 넘음 · CheckCore `GameSwitches.off`). 확성기 ··· 신고·차단은 1.0.24 신고/차단 글을 그대로 쓴다. 횟수는 12-17 build 43 아카이브 실측(d91391ffa).
    ("지금은 쉬는 중인 게임이에요", 1),                                   # 게임 끄고 켜기(`GameSwitches`)
    # 1.0.25 — 기능마다 한 줄(모두 16B 를 넘는다 · 폰이 부르는 자리). 횟수는 12-12 build 42 아카이브 실측(a0dcb54e3) — '나를 불렀어요' 2회 = 배지 글 + 알림 글.
    ("그룹 사진을 올려 주세요", 1),                                     # 그룹 만들 때 사진 필수(`GroupsText`)
    ("인터넷 연결이 끊겼어요", 1),                                      # B44 끊김 한 줄(`MobileConnectivity`)
    ("나를 불렀어요", 3),  # 1.0.27 윷 로비 초대 줄(`YutTugLobbyText.yutInviteLine`)이 하나 더 · '@이름' 부르기(`GroupChatMentions`)
    ("반응을 너무 자주 눌렀어요 · 잠시 뒤 다시 해 주세요", 1),                # 이모지 반응(`ChatReactions`)
    ("이 기기를 뺄까요?", 1),                                           # A45 로그인한 기기(`SignedInDeviceWire`)
    ("1시간에서 168시간 사이로 정해 주세요.", 1),                           # A48 내 주간 목표(`WeeklyGoalWire` — 스위치 꺼져도 글자는 있다)
    ("이어 쓰면 제보가 다시 열려요", 1),                                   # B15 제보 답장 이어 쓰기(`FeedbackThreadWire`)
    ("눈사람 아잉이", 1),                                               # A13 눈사람 아잉이(`RemoteArtCharacters`)
    ("알림을 켜 두세요", 1),                                            # A04 첫 안내 네 장(`MobileFirstRunGuide`)
    ("지금은 집중 모드를 켤 수 없어요", 1),                                 # A03 집중 모드(`MessagesRules`)
    ("운영자 공지", 1),                                                 # F05 운영자 공지(`AppNoticeStore`)
    ("같은 그룹 사람끼리는 할 수 없는 게임이에요", 1),                         # 그룹 게임 잠그기(`GroupGameBlocks`)
    # 1.0.24 — 나머지 기능마다 한 줄(모두 16B 를 넘는다). 횟수는 12-07 build 41 아카이브 실측(908f6b6e) — '해산' 2회 = 이름 없는 꼴 + 이름 있는 꼴 꼬리.
    ("이 글을 가릴까요?", 1),                                            # A46 그룹장 가리기 확인 제목(`GroupsText.hideConfirmTitle`)
    ("이 대화 알림을 껐어요", 1),                                         # A05 1:1 알림 끄기 안내(`MessageMuteStore.mutedText`)
    ("사진을 저장했어요", 1),                                             # B03 받은 사진 저장(`MessagePhotoViewerText.saved`)
    ("12/14~12/25 근무 20시간이면 받아요", 1),                              # A01 순록 아잉이 잠긴 칸(`ReindeerAingEvent.lockedHintDuring`)
    ("그룹이 해산됐어요", 2),                                              # B43 해산 한 줄(이름 없는 꼴 · 이름 있는 꼴 꼬리)
    ("— 자동 첨부(연결 상태) —", 1),                                       # B49 제보 진단 줄 표식(`MeFeedbackDiagnostics.marker`)
    ("크게 보이는 자리에는 캐릭터가 나와요", 1),                                # 얼굴 규칙 설정 안내(#d_ZyQZSTg31DEm)
    ("운영자가 이 그룹 이름을 가렸어요 · 그룹 밖에서는 이름이 보이지 않아요", 1),      # F25 이름 가린 그룹 안내(`GroupsText.nameHiddenNote`)
    # 1.0.24 — 그룹 사진 바꾸기(결재 #d_Wdx0CTVbxgkL · 스위치는 새 웹 관리 뒤 #d_7oTkpPLM8cQ6 — 꺼져 있어도 글자는 바이너리에 있다).
    # 모두 16B 를 넘는다. 횟수는 12-07 build 41 아카이브 실측. '사진 바꾸기'는 '그룹 사진 바꾸기'(보이스오버) · 잠금 안내에 들어 있어 뺐다.
    ("그룹 사진을 바꿨어요", 1),                                          # 바꾸기 성공 한 줄(`GroupsText.photoChanged`)
    ("그룹장·부그룹장만 바꿀 수 있어요", 1),                                # 역할 거절(`GroupsText.photoForbidden`)
    ("오늘은 그룹 사진을 더 바꿀 수 없어요", 1),                              # 하루 한도(`GroupsText.photoRateLimited`)
    ("끌어서 옮기고, 두 손가락으로 크기를 맞춰요", 1),                          # 자르기 화면 안내(`GroupsText.photoCropHint`)
    ("그룹 사진을 신고할까요?", 1),                                        # 사진 신고 시트 제목(`GroupsText.reportPhotoTitle`)
    # 1.0.24 — A02 루비 내역(코어 `RubyLedgerText` — 폰이 1.0.24 에서 처음 부른다). 횟수는 build 41 아카이브 실측.
    ("아직 루비가 들어오거나 나간 적이 없어요", 1),                            # 내역 빈 화면(`RubyLedgerText.empty`)
    ("처음 내역까지 다 봤어요", 1),                                          # 내역 끝 꼬리(`RubyLedgerText.reachedEnd`)
    # 1.0.23 — 사람 프로필(대표 #d_8dQ72Rrka7eq "대결 신청은 빼고 시안대로") · 그룹 사진 보기. 셋 다 16B 를 넘는다. 횟수는 12-06 Release 빌드 실측 1회 — build 40 아카이브로 다시 확인.
    ("같이 있는 그룹", 1),                                                 # 프로필 같이 있는 그룹 줄(`GroupsText.profileSharedGroups`)
    ("내 프로필 고치기", 1),                                               # 내 줄 프로필 아래 단추(`GroupsText.profileEditMine`)
    ("/storage/v1/object/public/team-photos/", 1),                        # 그룹 사진 공개 주소 머리(`GroupPhoto.publicPathPrefix` — 1.0.23 보기)
    # 1.0.22 — 지금 탭 그룹 카드 이름(▾) 팝업의 보이스오버 힌트(`GroupsText.pickerHint`). 16B 라 작은 문자열 접기(15B 이하)를 넘는다. build 38 아카이브 실측 1회(12-01 18:5x).
    ("그룹 바꾸기", 1),
    # 1.0.22(build 39) — 1:1 보내기 거절 까닭(코어 `MessageNoticeText`). 폰 바이너리에는 `MessagesSendRules.notice` 가 처음 싣는다. build 39 아카이브 실측 각 1회(12-02 04:3x).
    ("쓸 수 없는 낱말이 들어 있어요", 1),
    ("이용이 잠시 멈춘 계정이에요", 1),
    # 1.0.20 — 그룹 개편 판(팀 → 그룹 · 구글 · 애플 로그인). 폰에서 새로 쓴 글자(CheckMobileKit)만 골랐다 — 맥 · 코어 글자는 판을 증명하지 못한다.
    # 기대 횟수는 build 36 아카이브 실측(11-27 05:27 — '근태' 3회는 이 글자 하나 + 이 글자로 시작하는 GroupsText 긴 안내 둘(89 · 247줄), 나머지 1회).
    ("그룹은 근태 관리용이 아니에요", 2),  # 12-19 build 44 실측(소스 두 곳 그대로 · 컴파일러가 하나로 묶음) · 그룹 화면 문 안내(`GroupsText.notAttendance`)
    ("이 방 알림을 껐어요 · 안 읽은 수만 쌓여요", 1),                            # 그룹 대화방 알림 끄기(`GroupsText.roomMuted`)
    ("그룹 사람 모두의 지난 확성기에서 사라져요", 1),                            # 지난 확성기 내리기(`MessagesGroupMegaphoneText.hideConfirmBody`)
    ("그룹 초대를 받았어요 · 로그인하거나 가입하면 이어서 볼 수 있어요", 1),          # 로그인 전 초대 띠(`MobileInviteBannerText.generic`)
    ("이메일 가입은 더 받지 않아요 · 구글이나 애플로 가입해 주세요", 1),              # 켜는 날 뒤 소셜 가입 문(`MobileSignUpText.emailSignUpClosed`)
    ("만 14세 이상만 가입할 수 있어요", 1),                                     # 첫 소셜 로그인 별명 화면(`MobileProfileCompletionText.ageRequired`)
    ("지금 로그인한 계정과 다른 계정이에요 — 로그아웃한 뒤 다시 시도해 주세요", 1),    # 계정 삭제 다른 계정(`MeText.deleteAccountMismatch` → 9물결부터 코어 `AccountDeletionCommonText.accountMismatch` 한 벌 · 폰이 1.0.20 에서 처음 링크 · build 36 은 MeText 글자)
    ("그룹 현황과 순위판에 보이는 이름이에요. 한 번 바꾸면 일주일 동안 다시 못 바꿔요.", 1),  # 그룹 모드 별명 설명(`MeText.displayNameHelpGroup`)
    # 1.0.19 — 앞 버전 것을 **한 줄만** 바닥으로 남긴다(기능이 통째로 빠진 바이너리를 막는 그물). build 35 아카이브 실측 1회.
    ("기다리는 방이 없어요 · 방을 만들어 두고 일하세요", 1),
]
# ⚠️ **길건너의 `MiniGameKind.crossy.howToPlay`("한 칸씩 뛰어 앞으로 · …")를 여기 넣지 마라.**
# 그 글자는 CheckCore 에 있고 **1.0.14 바이너리에 이미 들어 있다**(폰이 `GamesMiniGameText.howToPlay(.crossy)` 를
# 전부터 불렀다 — 1.0.14 게이트 당시의 V0367 시험이 그 자리를 쟀다). 있다고 해도 무엇도 증명하지 못한다.
# 1.0.15 의 증명은 **폰에서 새로 쓴 둘째 줄**("쓸어서 …")이었고, 지금은 앞 판 바닥 한 줄로 남아 있다.

# 서로 포함되는 쌍이 있으면 **긴 쪽 하나가 짧은 쪽까지 "있다"고 말한다**(2026-10-22 에 실제로 데였다).
# 표를 고칠 때마다 여기서 막는다 — 사람이 눈으로 거르지 못한다.
for _i, (_a, _) in enumerate(want):
    for _j, (_b, _) in enumerate(want):
        if _i != _j and _a in _b:
            sys.exit(f"FAIL: 기능 문구가 서로 포함된다 — {_a!r} ⊂ {_b!r} (겹치지 않는 글자로 바꿔라)")

data = open(sys.argv[1], "rb").read()
missing = []
lines = []
for text, expected in want:
    found = data.count(text.encode("utf-8"))
    if expected is None:
        mark = "  ← 기대 미측정(아카이브로 재서 확정한다)"
    else:
        mark = "" if found == expected else "  ← 기대 %d" % expected
    lines.append("  %-36s %d회%s" % (text, found, mark))
    if found == 0:
        missing.append(text)
print("\n".join(lines))
if missing:
    print("MISSING:" + " · ".join(missing))
PY
)"
  echo "1.0.30 기능 문구(1.0.29 줄 그대로 — 그룹 사진 자르기 고침은 새 글이 없다 · 산타 보스전 + 1.0.28 언덕 묘기 코스 + 1.0.27 답장 · 지우기 · 집중 예약 · 제보 알림 · 이의 · 날짜 넘김 · 나가기 확인 · 로그아웃 · 맥 전용 미션 · 눈사람 · 첫 안내 콕 · 탱크 + 1.0.26 게임 쉬는 중 + 1.0.25 사진 필수 · 끊김 · 부르기 · 반응 · 기기 · 주간 목표 · 제보 이어 쓰기 · 눈사람 · 첫 안내 · 집중 · 공지 · 게임 막기 + 1.0.24 가리기 · 알림 끄기 · 사진 저장 · 크리스마스 · 해산 · 진단 줄 · 얼굴 규칙 · 이름 가림 · 그룹 사진 바꾸기 · 루비 내역 + 1.0.23 사람 프로필 · 그룹 사진 주소 + 1.0.22 · 1.0.20 줄 그대로: 그룹 · 대화방 · 그룹 확성기 · 초대 띠 · 소셜 가입 문 · 만 14세 · 삭제 다른 계정 · 그룹 별명 · 1.0.19 바닥):"
  echo "${feature_report%$'\n'MISSING:*}"
  feature_found="$(printf '%s\n' "${feature_report%$'\n'MISSING:*}" | grep -c '회' || true)"
  if [[ "$feature_report" == *$'\n'MISSING:* ]]; then
    report "기능 문구가 앱 바이너리에 없다: ${feature_report##*$'\n'MISSING:}"
  fi
else
  report "앱 바이너리가 없어 기능 문구를 세지 못했다: $app_bin"
fi

if [[ "$fail" -ne 0 ]]; then
  echo "Release 번들 계약 위반"
  exit 1
fi
echo "OK: 픽스처 0 · 금지 문자열 0 · 금지 심볼 0(뒤에서 도는 알림 액션 흔적 포함) · 기능 문구 ${feature_found:-0}/${feature_found:-0} 전부 있음 · 길건너 모델 있음"
