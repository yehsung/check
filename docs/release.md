# 배포(release) 운영 가이드 — brew 배포

aing-check 를 사용자에게 배포하는 경로는 세 가지입니다. 셋 다 같은 릴리스·같은 공증 앱입니다.

1. **brew 배포 (기본)** — 공증된 앱을 GitHub Releases 에 올리고, tap 저장소의 Homebrew Cask 로 설치/업데이트하는 방식. **이 문서가 다루는 내용이며, v0.1.0 부터 라이브입니다.** 최초 `brew install` 한 번 이후로 사용자는 `brew upgrade` 만으로 최신 버전을 받습니다.
2. **DMG 내려받기 (brew 없이)** — 같은 GitHub 릴리스에 공증·스테이플된 `aing-check.dmg` 가 함께 올라갑니다(v0.3.47 부터). `https://github.com/yehsung/check/releases/latest/download/aing-check.dmg` 가 늘 최신 DMG 를 가리키므로 이 주소만 주면 됩니다 — 열고 앱을 Applications 로 끌어 놓으면 끝. v0.3.49 부터는 DMG 로 설치한 사람도 앱 안 [지금 업데이트] 한 번으로 올라갑니다 — 앱이 **바로 이 주소에서** 새 DMG 를 받아 공증·서명 신원·build 를 확인한 뒤 자기 번들을 바꾸고 다시 켭니다. 그래서 이 자산이 빠진 릴리스(`SKIP_DMG=1`)는 DMG 설치자의 원클릭을 통째로 멈춘다는 뜻입니다. 0.3.48 이하로 설치한 사람만 한 번 수동으로 받으면 됩니다.
3. **zip 직접 전달 (비상용)** — `package-notarized.sh` 산출물 `dist/aing-check.zip` 을 직접 보내는 방법(공증본이라 그대로 열림). Cask 가 받는 것도 이 zip 입니다. (`package-local.sh` 의 ad-hoc 서명본은 개발 확인용 — 배포에 쓰지 말 것.)

> 이 셋과 **별개 앱**으로 맥 앱스토어 판(`com.yehsung.aingcheck` · `scripts/package-mas.sh`)을 준비했었습니다(맥 앱스토어 판은 2026-10-18 출시를 접었습니다 — 맨 아래 [맥 앱스토어(MAS) 판](#맥-앱스토어mas-판-접음--기록) 절은 기록용).

> 이 저장소의 owner 는 `yehsung` 으로 확정되어 있습니다. `release-brew.sh` 는 릴리즈·태그·tap 대상을 `GH_OWNER` 환경변수(또는 `.env.local` 의 `CHECK_GH_OWNER`)로 정하므로, 아래 실행 전에 `GH_OWNER=yehsung` 을 설정하면 됩니다.
>
> Cask 템플릿 `packaging/homebrew/aing-check.rb` 의 `url` 은 `__GH_OWNER__` 자리표시자를 쓰고(`homepage` 는 공식 페이지 `https://aing-check.com`(2026-12-17 부터 · 옛 주소는 새 주소로 넘어간다)), `release-brew.sh` 가 `__VERSION__`·`__SHA256__` 과 함께 치환합니다. 공증·brew 배포는 활성 상태입니다 — Developer ID 서명 + 공증 프로파일은 키체인 `check-notary`, 산출 앱은 유니버설(arm64+x86_64)입니다.

## 공개될 글 훑기

공개 저장소로 미는 커밋은 푸시 훅이 훑는다. 릴리스 노트, 홈브루 저장소, 실행 기록에 올리는 파일은 훅을 거치지 않으므로 올리기 전에 같은 도구로 따로 훑는다.

- `release-brew.sh` 는 사전점검에서 노트와 Cask 를, tap 을 밀기 직전에 바뀐 내용과 커밋 글을 훑는다. 걸리거나 훑지 못하면 멈춘다.
- 손으로 올리는 파일(실행 기록, 릴리스 글 고치기)은 `/usr/bin/python3 -I "$(git rev-parse --path-format=absolute --git-common-dir)/push-guard/scan-text.py" <파일>` 이 0 으로 끝날 때만 올린다.
- 그림 속 글자는 훑지 못한다. 사람이 본다. 시험 자료에 쓰는 이름과 번호는 [test-data.md](test-data.md)를 따른다.

## 구성 요소

| 이름 | 역할 |
| --- | --- |
| `yehsung/check` | 앱 소스 저장소 + GitHub Releases (공증된 `aing-check.zip` · `aing-check.dmg` 가 릴리즈 자산으로 올라감 — Cask 는 zip 을 받는다) |
| `yehsung/homebrew-check` | Homebrew **tap** 저장소. `Casks/aing-check.rb` 하나가 들어 있고, 릴리즈마다 version/sha256 이 갱신됨 |
| `packaging/homebrew/aing-check.rb` | Cask **템플릿**(`__VERSION__`, `__SHA256__` 자리표시자). 릴리즈 스크립트가 이 템플릿을 치환해 tap 저장소로 복사 |
| `scripts/package-notarized.sh` | 빌드 → Developer ID 서명 → 공증 → 스테이플 → `dist/aing-check.zip`, 이어서 `package-dmg.sh` 로 `dist/aing-check.dmg` |
| `scripts/package-dmg.sh` | 스테이플된 앱 → DMG(dmgbuild) → 서명 → 공증 → 스테이플 → 검증. 하나라도 어긋나면 DMG 를 남기지 않는다 — 아래 [DMG](#dmg) |
| `packaging/dmg/` | DMG 창 설정(`settings.py`)과 배경(`background.html` → `render-background.mjs` → `background.png` · `background@2x.png`) |
| `scripts/release-brew.sh` | 위 전 과정을 한 번에 처리하는 릴리즈 자동화 스크립트 |
| Supabase `app_release` · `app_latest_release()` · `app_publish_release()` | **서버 릴리스 알림.** 스크립트가 tap 반영을 원격에서 확인한 뒤 맨 마지막에 게시하고, 실행 중인 앱(build 72 이상)이 5분마다 읽어 새 버전을 곧바로 안다 — 아래 [서버 릴리스 알림](#서버-릴리스-알림) |

`brew tap yehsung/check` 은 GitHub 저장소 `yehsung/homebrew-check` 로 해석됩니다(tap 이름 규칙: `homebrew-` 접두사 생략). Cask 파일명이 `aing-check.rb` 이므로 설치 명령은 `brew install --cask aing-check`(또는 tap 까지 한 번에 `brew install yehsung/check/aing-check`)입니다.

## 최초 1회 세팅

아래는 배포 담당자가 처음 한 번만 하면 됩니다.

1. **gh CLI 로그인**
   ```sh
   brew install gh        # 이미 있으면 생략
   gh auth login          # GitHub 계정으로 로그인 (repo 권한 필요)
   ```
2. **GitHub 저장소 2개 준비**
   ```sh
   # 앱 소스 저장소 (이미 push 되어 있다면 생략)
   gh repo create yehsung/check --public --source=. --remote=origin --push

   # tap 저장소 (../homebrew-check 로 클론)
   gh repo create yehsung/homebrew-check --public --clone
   mv homebrew-check ../homebrew-check   # 저장소 루트 옆(../)에 두는 것이 기본 경로
   ```
   tap 저장소를 `../homebrew-check` 가 아닌 다른 경로에 두려면 `GH_TAP_DIR` 환경변수로 지정하세요.
3. **GH_OWNER 설정 (`yehsung`)** — `release-brew.sh` 가 읽는 값입니다. 매번 export 하기 번거로우면 `.env.local` 에 넣어 둡니다(이 파일은 git 에서 제외됨).
   ```sh
   # 둘 중 하나
   export GH_OWNER=yehsung
   # 또는 .env.local 에 아래 줄 추가
   # CHECK_GH_OWNER=yehsung
   ```

## 릴리즈 1회 순서 (파이프라인)

버전을 올릴 때마다 아래 순서를 따릅니다. 예시 버전은 `0.2.0`.

```sh
# 0) CHANGELOG.md 에 이번 버전 항목을 먼저 쓴다 (없으면 릴리즈가 실패한다)
#    "## 0.2.0" 섹션에 사용자 문장으로 "- " 한 줄씩. 이 섹션이 그대로 GitHub 릴리즈 노트가 되고
#    앱의 "새 버전이 나왔어요" 배너에 앞의 4줄까지 표시된다. 항목 줄은 서버 릴리스 알림에도 그대로 게시되므로
#    8줄 이하 · 한 줄 200자 이하여야 한다(어긋나면 태그를 만들기 전에 멈춘다).

# 1) 코드 수정 후 테스트 (반드시 통과 확인)
export CHECK_SUPABASE_ANON_KEY="<Supabase anon key>"   # 또는 .env.local
swift test

# 1-1) 이번 릴리즈에 새 마이그레이션이 있으면 **앱보다 먼저** 적용한다 (아래 "스키마 적용" 참고)
git status --short supabase/migrations   # 이번 diff 에 새 SQL 파일이 있는지
supabase db push                         # 있으면 배포 전에 적용

# 1-2) db push 를 했다면 **반드시** 기존 조회가 아직 살아 있는지 확인한다. 건너뛰지 말 것.
#      표를 더하기만 해도 기존 조회가 깨진다 — PostgREST 는 두 표를 각각 가리키는 FK 를 가진 새 표를
#      다대다 연결 표로 자동 해석해, 이미 있던 임베드에 경로를 하나 더 만들고 PGRST201 로 요청 전체를
#      400 으로 거절한다. 이건 **서버만의 변경이라 앱 버전과 무관**해 구버전 사용자까지 동시에 죽는다.
#      (2026-08-02 v0.2.15 실사고: work_status_devices 가 work_statuses→profiles 임베드를 깨뜨려
#       팀 목록·세션 복구·원격 종료 반영이 전원 다운. 단위 테스트는 원리적으로 못 잡는다 —
#       URLProtocolStub 은 보낸 select 를 해석하지 않고, 스토어 경로는 실패를 syncMessage 로 삼킨다.)
CHECK_E2E=1 CHECK_E2E_SR_KEY_FILE=<apikeys.json> swift test --filter LiveE2E   # s09i 가 임베드를 실제로 검증
#   e2e 키가 없으면 최소한 아래 두 줄이라도 실서버에 쏴 200 인지 확인한다(읽기 전용):
#   curl -s -o /dev/null -w '%{http_code}\n' "$URL/rest/v1/work_statuses?select=user_id,profiles(display_name)&limit=1" \
#        -H "apikey: $ANON" -H "Authorization: Bearer $TOKEN"
#   curl -s -o /dev/null -w '%{http_code}\n' "$URL/rest/v1/memberships?select=team_id,teams(name)&limit=1" \
#        -H "apikey: $ANON" -H "Authorization: Bearer $TOKEN"
#   (e) 울트라 RPC 가 실제로 살아 있고 남은 횟수를 싣는지(근무중이 아니면 not_working 이 정상).
#       404/PGRST202 면 push 가 안 된 것이다.
#   curl -s -X POST "$URL/rest/v1/rpc/ultra_poke_user" -H "apikey: $ANON" \
#        -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' -d '{"p_to":"<상대uid>"}'
#
# 1-2b) 이번 마이그레이션이 함수를 **drop + create** 했다면, 인자 default 가 살아 있는지 되묻는다.
#       drop 은 인자의 default 를 같이 버리고, PostgREST 는 **보낸 키의 집합으로 함수를 고른다** —
#       그 키를 생략하는 앱 요청이 PGRST202(404) 로 죽는다. 앱은 안 바뀌었는데 화면만 빈다.
#       (2026-09-12 v0.3.13 실사고. 자세한 내용과 대조법은 아래 "스키마 적용" → "함수를 drop+create 할 때".)
#   select p.proname, pg_get_function_arguments(p.oid)   -- identity_arguments 는 default 를 안 보여 준다
#     from pg_proc p where p.pronamespace='public'::regnamespace
#      and p.proname in ('<이번에 바꾼 함수들>') order by 1;
#
# 1-3) **RPC 실행권 유출 점검** (grant 변경 마이그레이션을 push 했거나, 새 RPC 를 추가했으면 반드시).
#      Supabase 는 새 함수의 EXECUTE 를 anon/PUBLIC 에 자동 부여한다 — 앱 RPC 가 auth.uid() 가드 없이
#      로그인 없이 데이터를 반환하면 공개 cask 의 anon 키만으로 전량 유출된다(2026-08-09 token_usage_board 실사고).
#      (A) anon 이 실행 가능한 함수 목록을 뽑아, lookup_team_by_code·is_team_member 등 RLS/미리보기 헬퍼
#          외에 **데이터 RPC 가 끼어 있으면 유출이다**(관리자 SQL — Supabase SQL editor):
#      select p.proname from pg_proc p
#        join aclexplode(coalesce(p.proacl, acldefault('f',p.proowner))) x on true
#        join pg_roles r on r.oid=x.grantee
#        where p.pronamespace='public'::regnamespace and r.rolname='anon' and x.privilege_type='EXECUTE'
#        order by 1;
#      (B) 익명 호출로 직접 확인 — 401/403 이어야 정상(200 에 행이 나오면 유출):
#   curl -s -o /dev/null -w '%{http_code}\n' -X POST "$URL/rest/v1/rpc/token_usage_board" \
#        -H "apikey: $ANON" -H 'Content-Type: application/json' -d '{"p_month":"2026-08"}'
#      (s08b_anonRpcExposureIsLocked e2e 가 (B) 를 자동으로 검증한다.)

# 2) Developer ID 서명 + 공증 + 스테이플된 배포 zip 과 DMG 생성 → dist/aing-check.zip, dist/aing-check.dmg
#    DMG 는 따로 한 번 더 공증한다(2~10분 추가). DMG 만 다시 만들려면: ./scripts/package-dmg.sh dist/aing-check.app
#    출처 경로(바이너리 입력: Sources·Package.swift·Package.resolved·Resources·packaging/appicon/AppIcon.icns·패키징 스크립트)에
#    미커밋이 있으면 빌드 전에 멈춘다 — 깨끗한 워크트리에서 돌린다. 끝나면 dist/build-provenance.json 이 생긴다(아래 "소스 출처").
./scripts/package-notarized.sh

# 3) 태그·릴리즈·Cask 반영·서버 릴리스 알림을 한 번에 (먼저 dry-run 으로 확인 권장)
./scripts/release-brew.sh 0.2.0 --dry-run
./scripts/release-brew.sh 0.2.0
#    맨 끝 서버 게시만 실패했다면 brew 쪽(태그·릴리즈·tap)은 이미 끝난 것이다 — 원인을 고치고 게시만 다시:
#    ./scripts/release-brew.sh 0.2.0 --server-only

# 4) 사용자는 최신 버전으로 업그레이드 (켜져 있는 앱은 5분 안에 스스로 알린다 — 아래 "서버 릴리스 알림")
brew update && brew upgrade --cask aing-check
```

`release-brew.sh` 가 순서대로 하는 일:

1. **사전점검(부수효과 전부보다 앞)** — 하나라도 어긋나면 안내 메시지와 함께 아무것도 건드리지 않고 멈춥니다.
   - gh 로그인, `GH_OWNER`(또는 `.env.local` 의 `CHECK_GH_OWNER`).
   - **`CHANGELOG.md` 의 `## <버전>` 패치노트** — 노트를 안 썼으면 즉시 멈춥니다. 항목 줄(`- `·`* `)이 서버 알림 규칙(8줄 이하 · 한 줄 200자 이하)을 지키는지도 여기서 봅니다.
   - `dist/aing-check.zip` 존재, 공증 스테이플(`stapler validate`), zip 안 앱의 **버전**(`CFBundleShortVersionString` == 릴리스 버전)과 **build**(`CFBundleVersion`, 1..1000000 정수). zip 이 없으면 `package-notarized.sh` 를 먼저 돌리라고 안내합니다.
   - **소스 출처** — zip 안 앱의 `AingSourceCommit` 이 이 작업 트리의 `HEAD` 와 같거나 **`HEAD` 의 조상이면서 그 사이 바이너리 입력이 하나도 안 바뀌었고**(패키징 뒤 시험·문서 커밋 · main 머지), 태그 `v<버전>` 이 이미 있으면 그 커밋과 같고, `AingSourceDirty` 가 `false` 이며, zip·DMG 의 sha256 이 `dist/build-provenance.json` 과 같은지. 자세한 것은 아래 [소스 출처](#소스-출처provenance).
   - **이미 있는 릴리즈** — 원격 자산을 받아 sha256 으로 견줍니다. 다른 자산이 있으면 `REPLACE_ASSETS=1` 없이는 멈춥니다([같은 판 자산 교체](#같은-판-자산-교체-예외-절차)).
   - `dist/aing-check.dmg` 존재, 공증 스테이플, 읽기 전용으로 마운트한 안의 앱 **버전**(== 릴리스 버전)과 **build**(== zip 의 build), **소스 커밋**(== zip 의 커밋). `--server-only` 는 자산을 올리지 않아 건너뜁니다. 비상시 `SKIP_DMG=1` 이면 경고만 찍고 DMG 없이 진행합니다 — 그 릴리스엔 DMG 가 없어 `latest/download/aing-check.dmg` 가 404 가 되니, DMG 를 만든 뒤 `gh release upload v<버전> dist/aing-check.dmg --repo yehsung/check` 로 채웁니다.
   - **tap 저장소** — 있는지, upstream 이 걸려 있는지, 원격보다 뒤처지지 않았는지(fetch 로 확인). 예전엔 이 확인이 GitHub 릴리즈가 공개된 **뒤에** 있어, tap 이 없으면 릴리즈만 나간 채 멈췄습니다.
   - **서버의 현재 릴리스 알림** — `app_latest_release()` 를 읽기 전용으로 조회해, 서버 build 가 이번 build 보다 크면(또는 같은 build 에 다른 버전이면) 역행으로 멈춥니다. 버전이 서버 형식(숫자.숫자.숫자, 접미사 없음)이 아니어도 멈춥니다.
2. **git 태그 + 릴리즈** — `v0.2.0` 태그를 **zip 을 만든 커밋에**(`git tag -a v0.2.0 <AingSourceCommit>` — 패키징 뒤 커밋이 더 있어도 `HEAD` 가 아니다) 만들어 푸시한 뒤 `gh release create` 로 릴리즈 생성 + `aing-check.zip` · `aing-check.dmg` · `build-provenance.json` · `SHA256SUMS` 업로드. 릴리즈 노트 본문은 CHANGELOG 의 해당 섹션 + 설치 안내 한 줄입니다. 이미 있는 태그는 (같은 커밋일 때만) 건너뛰고, 이미 있는 릴리즈에는 없는 자산만 올립니다 — 원격과 **다른** 자산은 `REPLACE_ASSETS=1` 일 때만 교체합니다.
3. **Cask 커밋** — zip 의 sha256 을 계산해 `packaging/homebrew/aing-check.rb` 의 version/sha256 을 치환한 뒤 tap 저장소의 `Casks/aing-check.rb` 로 복사·커밋. 변경이 없으면 커밋을 건너뜁니다.
4. **tap 푸시 + 원격 게이트** — tap 로컬이 원격보다 앞서 있으면 푸시합니다(푸시할 HEAD 의 Cask 가 이번 version/sha256 일 때만 — 엉뚱한 커밋은 올리지 않습니다). 그다음 `git fetch` 로 **원격**의 `Casks/aing-check.rb` 를 되읽어 version·sha256 이 이번 zip 과 같은지 확인합니다. 다르면 서버에 게시하지 않고 멈춥니다.
5. **서버 릴리스 알림 게시** — `app_publish_release` 로 버전·build·노트를 올리고, `app_latest_release()` 를 되읽어 build 가 맞는지 확인한 뒤 결과(`published`/`refreshed`/`unchanged`)를 출력합니다.
6. **안내 출력** — 사용자 최초 설치 명령과 업그레이드 명령, brew 없이 받을 DMG 주소(`releases/latest/download/aing-check.dmg`)를 출력합니다.

**다시 실행해도 되나** — 같은 버전·같은 zip 으로 다시 돌리는 것은 안전하게 짜여 있습니다. 태그는 건너뛰고, 릴리즈 자산은 원격과 같으면 건너뛰고 없는 것만 올리며, Cask 에 변경이 없으면 커밋을 건너뛰되 **지난 실행이 커밋만 하고 푸시에 실패했으면 4 에서 그 커밋을 푸시**하고, 서버 게시는 같은 build 면 `unchanged`(노트만 바뀌었으면 `refreshed`)로 끝납니다. 다만 "완전히 멱등"은 아닙니다.

- 중간에 멈추면 **앞 단계는 이미 공개된 상태**입니다(예: GitHub 릴리즈는 나갔는데 tap 은 옛것). 원인을 고치고 같은 명령을 다시 돌려 나머지를 채우세요. 그 사이 build 71 이하 앱의 GitHub 확인은 새 릴리즈를 brew 보다 먼저 볼 수 있습니다.
- 그 사이 **zip 을 다시 만들면** sha256 이 바뀌어 사전점검에서 멈춥니다(원격과 다른 자산). 이미 받은 사람과 해시가 달라지니 같은 zip 으로 재실행하세요. 정말 바꿔야 하면 [같은 판 자산 교체](#같은-판-자산-교체-예외-절차) 절차를 따릅니다.
- 예전 스크립트는 **커밋은 됐는데 푸시가 실패한 상태를 재실행해도 푸시하지 않고 성공을 찍었습니다**(스테이징할 변경이 없으면 커밋·푸시를 둘 다 건너뜀). 지금은 4 가 앞섬을 보고 푸시한 뒤 원격을 되읽어 확인합니다.

### dry-run

`--dry-run` 을 붙이면 태그/릴리즈/푸시/서버 게시를 실제로 실행하지 않고 각 단계에서 **무엇을 할지**만 출력합니다(생성될 Cask 내용, 올릴 자산 목록, 서버에 보낼 SQL 미리보기 포함). 사전점검이 어긋나도 종료하지 않고 경고만 남기므로, 흐름 전체를 미리 확인할 때 유용합니다. zip·DMG 게이트(압축 풀기·읽기 전용 마운트)는 dry-run 에서도 실제로 돕니다.

- **supabase 는 부르지 않습니다.** 서버 사전점검(현재 build 조회)은 건너뛴다고 출력만 합니다. 실제 실행 전에 서버 상태를 보려면 아래 [지금 무엇이 게시돼 있나](#지금-무엇이-게시돼-있나-읽기-전용)를 직접 조회하세요.
- **tap 원격 fetch·읽기는 실제로 합니다**(읽기 전용). 전체 흐름의 dry-run 은 Cask 를 커밋하지 않으니 원격이 옛 버전인 게 정상이라 게이트 불일치를 **경고**로 넘기고, `--server-only --dry-run` 에서는 **실패**로 멈춥니다(그 모드에선 원격이 이미 새 버전이어야 하므로). 로컬이 원격보다 앞서 있으면 `[dry-run] git -C … push` 로 푸시할 것을 알리고, 푸시하면 원격이 가질 로컬 HEAD 기준으로 판정합니다.

```sh
GH_OWNER=yehsung ./scripts/release-brew.sh 0.2.0 --dry-run
GH_OWNER=yehsung ./scripts/release-brew.sh 0.2.0 --server-only --dry-run
```

### 소스 출처(provenance)

여러 세션이 한 체크아웃을 같이 쓰므로, 남의 미커밋 소스가 섞인 바이너리나 다른 커밋의 바이너리가 태그와 다른 내용으로 나갈 수 있었습니다. 지금은 스크립트가 강제합니다(공용 함수 `scripts/lib/release-provenance.sh`, 자기 시험 `bash scripts/lib/release-provenance-selftest.sh`).

| 단계 | 하는 일 |
|---|---|
| `build-local.sh` | 빌드 **전후**의 `git rev-parse HEAD` 와 바이너리 입력의 `git status --porcelain`(추적 안 된 새 파일 포함)을 재서, 앱 `Info.plist` 에 `AingSourceCommit`(문자열) · `AingSourceDirty`(bool)를 **서명 전에** 적습니다. git 은 **빌드하는 그 작업 트리(워크트리)** 에서 돕니다. 빌드 중 HEAD 가 앞서 갔어도 빌드 시작 커밋이 새 HEAD 의 조상이고 그 사이 바이너리 입력이 같으면(다른 세션의 문서·시험 커밋) 빌드 시작 커밋을 적고 깨끗한 빌드로 칩니다. 입력이 바뀌었거나, 다른 가지로 갔거나, git 이 아니면 dirty 로 적습니다. |
| `package-notarized.sh` | dirty 면 빌드 전·서명 전에 멈춥니다. 로컬 시험용으로만 `ALLOW_DIRTY_BUILD=1` 로 넘길 수 있습니다(그 산출물은 릴리스 불가). zip 을 만든 뒤, 그리고 DMG 를 만든 뒤 `dist/build-provenance.json`(판 · build · commit · dirty · allow_dirty_build · zip/dmg 이름·sha256·바이트 · 시각)을 씁니다. 지난 기록은 사전 확인(dirty · 인증서)을 지난 뒤 **빌드 바로 앞에서** 걷습니다 — 사전 확인에서 멈춘 실행은 이미 공증된 zip 의 기록을 그대로 둡니다. 빌드부터 중간에 멈추면 기록이 없습니다. |
| `release-brew.sh` | zip 안 커밋이 `HEAD` 와 같거나 `HEAD` 의 조상이면서 그 사이 바이너리 입력이 같은지(`git merge-base --is-ancestor` + `git diff --quiet <커밋> HEAD -- <바이너리 입력>`), 이미 있는 태그의 커밋과 같은지, dirty=false, zip·DMG sha256 == 출처 기록, DMG 안 커밋 == zip 커밋을 사전점검에서 봅니다. 태그는 **zip 의 소스 커밋**에 겁니다(HEAD 가 아니다). `build-provenance.json` 과 `SHA256SUMS` 를 릴리스 자산으로 함께 올립니다. `--server-only` 는 태그·자산을 만들지 않으므로 HEAD 대조만 건너뜁니다. |

**바이너리 입력**(출처 경로, `AING_PROVENANCE_PATHS`) = `Sources` · `Package.swift` · `Package.resolved` · `Resources` · `packaging/appicon/AppIcon.icns`(번들에 복사되는 아이콘) · `scripts/build-local.sh` · `scripts/package-notarized.sh` · `scripts/lib/release-provenance.sh`. `Tests` 는 넣지 않습니다 — 어떤 제품도 시험 타깃을 링크하지 않으므로 시험이 바뀌어도 바이너리는 같습니다. 문서 · 랜딩 · `CHANGELOG.md` · `packaging/homebrew` 도 바깥입니다.

- **어디서 릴리스하나** — 빌드한 그 작업 트리에서 `release-brew.sh` 를 돌립니다. main 으로 fast-forward 한 뒤 메인 체크아웃에서 돌려도 HEAD 가 같으면 통과합니다. 메인 체크아웃이 zip 의 커밋을 품지 않은 다른 가지에 있으면 멈춥니다(워크트리에서 돌리세요).
- **패키징 뒤에 커밋·머지가 들어왔을 때** — 흔한 경우입니다. 0.4.7 은 버전 커밋 `958ea98c0` 에서 패키징한 뒤, origin/main 이 fast-forward 되도록 main 의 문서를 출시 가지에 합쳐(`a1f720d7b`) 그 HEAD 에서 릴리스했습니다. 0.4.5 · 0.4.6.1 도 패키징 뒤 시험만 고친 커밋이 들어왔습니다. 이때는 **다시 서명·공증하지 않습니다**: zip 의 커밋이 `HEAD` 의 조상이고 그 사이 바이너리 입력이 하나도 안 바뀌었으면 사전점검이 통과시키고("HEAD(…)의 조상, 그 사이 바이너리 입력 바뀜 없음"), 태그는 zip 의 소스 커밋(`958ea98c0` 같은)에 걸립니다 — 패키징 뒤 들어온 시험·문서 커밋은 태그에 없습니다. 그 사이 `Sources` 등 바이너리 입력이 하나라도 바뀌었으면 멈춥니다: 그 변경이 바이너리에 없으니 지금 HEAD 로 다시 패키징합니다.
- **배포된 파일의 출처를 거꾸로 찾기** — 받은 zip 이나 설치된 앱에서: `plutil -extract AingSourceCommit raw /Applications/aing-check.app/Contents/Info.plist`. 릴리스 자산의 `build-provenance.json` · `SHA256SUMS` 와 `git rev-parse v<버전>^{commit}` 이 같은 커밋이어야 합니다.
- **DMG 만 다시 만들었을 때** — `package-dmg.sh` 는 출처 기록을 고치지 않으므로 DMG sha256 이 어긋나 멈춥니다. DMG 안 앱의 커밋은 사전점검이 zip 과 따로 대조하므로, 같은 앱으로 다시 만든 DMG 라면 기록만 다시 씁니다:
  `bash -c 'source scripts/lib/release-provenance.sh && aing_write_provenance dist/build-provenance.json dist/aing-check.zip dist/aing-check.dmg'`
- 출처 기록 전(0.4.8 까지) 빌드의 zip 에는 `AingSourceCommit` 이 없어 이 스크립트로는 다시 릴리스할 수 없습니다.

### 같은 판 자산 교체 (예외 절차)

**원칙: 한 번 나간 판의 자산은 바꾸지 않는다.** 문제가 있으면 build 를 올려 새 판으로 냅니다. 같은 판의 파일이 바뀌면 이미 받은 사람과 sha256 이 달라지고, brew 는 Cask 의 sha256 을 마지막 업로드에 맞추므로 겉으로는 정상으로 보입니다.

예외(교체가 허용되는 경우): 올린 자산 자체가 깨졌거나(잘림·공증 스테이플 누락) 엉뚱한 파일을 올렸고, **아직 서버 릴리스 알림을 게시하기 전**이라 받은 사람이 거의 없을 때. 판단이 서지 않으면 새 판으로 냅니다.

```sh
# 1) 먼저 dry-run 으로 무엇이 바뀌는지 본다 — 자산마다 '원격과 같음 / 원격에 없음 / 이전 sha256 → 새 sha256' 이 찍힌다
GH_OWNER=yehsung ./scripts/release-brew.sh 0.2.0 --dry-run
# 2) 교체 — REPLACE_ASSETS=1 일 때만 다른 자산을 --clobber 로 바꾼다(없으면 사전점검에서 아무것도 안 건드리고 멈춘다)
REPLACE_ASSETS=1 GH_OWNER=yehsung ./scripts/release-brew.sh 0.2.0
```

- 스크립트는 교체 전에 이전·새 sha256 을 찍고, 교체 뒤 원격 자산을 되받아 새 sha256 과 같은지 확인합니다. 새 Cask 는 그 zip 의 sha256 을 싣고, tap 원격 게이트가 원격 Cask 를 되읽어 한 번 더 대조합니다.
- 교체해도 출처 규칙은 그대로입니다 — 새 자산도 깨끗한 빌드여야 하고 커밋이 태그와 같아야 합니다(태그는 옮기지 않습니다).
- 교체한 사실(판 · 자산 · 이전/새 sha256 · 이유)을 릴리스 기록에 남깁니다.

## DMG

`package-notarized.sh` 가 zip 을 만든 뒤 같은 스테이플된 앱으로 `package-dmg.sh` 를 부릅니다. 따로 돌릴 수도 있습니다.

```sh
./scripts/package-dmg.sh dist/aing-check.app            # → dist/aing-check.dmg (stdout 마지막 줄 = 경로)
./scripts/package-dmg.sh dist/aing-check.app /tmp/x.dmg # 출력 경로 지정
```

- **만들기** — [dmgbuild](https://github.com/dmgbuild/dmgbuild) 1.6.5 를 `.build/dmgbuild-venv` 에 처음 한 번 설치합니다(`/usr/bin/python3 -m venv`, PyPI 접속 필요). Finder AppleScript 를 쓰지 않고 `.DS_Store` 를 직접 써서 창 배치·배경·볼륨 아이콘을 넣으므로 권한 창이 뜨지 않습니다. 포맷 UDZO, 파일시스템 HFS+, 볼륨 이름 `aing-check`.
- **서명·공증** — DMG 자체를 Developer ID 로 서명하고 `notarytool submit --wait` 로 **따로 한 번 더** 공증한 뒤 스테이플합니다. 공증은 종료코드와 `status == Accepted` 를 **둘 다** 보고, 실패하면 `notarytool log` 를 찍고 멈춥니다.
- **검증(전부 실패 시 종료, DMG 를 남기지 않음)** — DMG 의 `stapler validate` · `spctl -a -t open --context context:primary-signature`(출처 `Notarized Developer ID`) · `hdiutil verify`, 읽기 전용 마운트 후 안의 앱 `codesign --verify --deep --strict` · `stapler validate` · `spctl --assess --type execute` · 버전/build/CDHash 가 입력 앱과 같은지 · `Applications` 링크 · `.background.tiff`/`.DS_Store`/`.VolumeIcon.icns`. 시작할 때 옛 `dist/aing-check.dmg` 를 먼저 지우므로, 실패한 뒤 낡은 DMG 가 남아 릴리스에 붙는 일이 없습니다.
- **창 배치를 바꿀 때** — `packaging/dmg/settings.py` 의 좌표와 `background.html` 의 좌표는 짝입니다. 둘 다 고치고 `node packaging/dmg/render-background.mjs` 로 1x(640x420)·2x(1280x840) PNG 를 다시 굽습니다(Playwright 는 `$PLAYWRIGHT_BASE` 가 가리키는 것을, 글꼴은 `$PRETENDARD_DIR` 의 Pretendard 를 씁니다 — 비우면 스크립트의 기본 위치). dmgbuild 가 같은 폴더의 `@2x` 를 찾아 `tiffutil -cathidpicheck` 로 한 장의 HiDPI TIFF 로 묶습니다.
- **Finder 사실(2026-10-12 macOS 27 실측)** — `.DS_Store` 의 WindowBounds 는 **제목 막대까지 포함한 창 전체**라, 창을 내용 640x400 + 28 로 잡고 배경을 아래로 20 더 길게 굽습니다. 아이콘 이름 글자색은 바꿀 수 없어(라이트 모드 검정 · 다크 모드 흰색) 이름이 놓이는 띠를 중간 밝기로 칠했습니다. `hide_extensions` 는 쓰면 안 됩니다 — `.app` 에 `com.apple.FinderInfo` 가 붙어 `codesign --strict` 가 거절합니다.

## 서버 릴리스 알림

예전에는 앱이 **팝오버를 열 때만, 하루 한 번** GitHub `releases/latest` 를 물어 새 버전을 알았습니다 — 사용자는 하루 늦게 알거나, 팝오버를 안 열면 아예 모르고 지나갔습니다. 이제는 릴리스 스크립트가 맨 마지막에 **서버에 새 버전을 게시**하고, 켜져 있는 앱이 그 값을 주기적으로 읽습니다.

| 서버 객체 | 역할 |
| --- | --- |
| `public.app_release` | 최신 릴리스 한 행만 담는 표. 클라이언트는 표에 직접 접근할 수 없습니다 |
| `public.app_latest_release()` | anon · authenticated 실행 가능(로그인 안 해도 알림을 받음). `{"v":1,"version":"0.3.20","build":72,"notes":["…"],"published_at":"…"}` — 아직 게시 전이면 version·build·published_at 이 null, notes 는 `[]` |
| `public.app_publish_release(p_version, p_build, p_notes, p_force)` | **service_role(과 소유자)만** 실행. build 기준으로 앞으로만 갑니다 |

`app_publish_release` 의 결과(`status`)와 거절:

- `published` — 더 높은 build 를 올렸습니다(`published_at` = 지금).
- `refreshed` — 같은 build · 같은 버전인데 노트만 달라 노트를 갈았습니다(`published_at` 유지).
- `unchanged` — 완전히 같습니다.
- `app_release_regression` 예외 — 더 낮은 build 이거나, 같은 build 에 다른 버전. `p_force = true` 로만 넘길 수 있습니다.
- `app_release_invalid` 예외 — 버전 형식(`^[0-9]+(\.[0-9]+){1,3}$`), build 1..1000000, 노트 8줄 이하 · 줄마다 1..200자 위반.

게시되는 노트는 CHANGELOG `## <버전>` 섹션의 항목 줄(`- `·`* ` 로 시작)에서 불릿을 뗀 것입니다. GitHub 릴리즈 본문 끝의 설치 안내 줄은 들어가지 않습니다.

> **처음 켤 때**: 릴리스 알림 마이그레이션이 서버에 먼저 적용돼 있어야 합니다(위 파이프라인 1-1). 없으면 스크립트가 사전점검에서 `서버의 현재 릴리스를 읽지 못했습니다` 로 멈춥니다 — 태그를 만들기 전이라 아무것도 나가지 않습니다.

### 순서 보장 — brew 가 먼저, 서버 알림이 마지막

앱은 알림을 받는 즉시 "업데이트"를 띄우고, **brew 로 설치된 앱**의 [지금 업데이트]는 `brew upgrade` 를 부릅니다(DMG 로 설치된 앱은 릴리스 자산을 직접 받으므로 tap 과 무관합니다). tap 이 아직 옛 Cask 인데 알림이 먼저 나가면 사용자가 눌러도 아무것도 받지 못합니다. 그래서:

1. 게시에 필요한 확인(노트 규칙 · zip build · 서버의 현재 build · tap 상태)은 **태그를 만들기 전에** 끝냅니다.
2. tap 커밋을 푸시한 뒤 **원격을 fetch 로 되읽어** `Casks/aing-check.rb` 의 version·sha256 이 이번 zip 과 같을 때만 다음으로 갑니다. 로컬 커밋만 보고 넘어가지 않습니다.
3. 서버 게시는 **맨 마지막**이고, 게시 응답이 아니라 앱이 실제로 읽는 `app_latest_release()` 를 되읽어 build 를 확인합니다.

원격 게이트에서 멈추면 서버에는 아무것도 게시되지 않습니다. 서버 게시가 실패해도 brew 쪽은 이미 끝난 상태이므로 **게시만 다시** 하면 됩니다(`--server-only`).

### 앱이 알게 되는 속도

- **서버 알림을 읽는 앱(build 72 이상)** — 켜진 뒤 약 5초에 한 번, 이후 **5분마다**, 잠에서 깰 때, 팝오버를 열 때(60초에 한 번까지) 조회합니다. 게시 뒤 **켜져 있는 앱은 길어야 5분 남짓**이면 알고, 곧바로 캐릭터 말풍선("새 업데이트가 있어요!")을 띄우려 하며, 업데이트가 있는 동안 메뉴바 아이콘에 작은 점이 뜹니다. 꺼져 있던 앱은 켜질 때 압니다.
- 비교는 **build(`CFBundleVersion` 정수)** 로 합니다. 버전 문자열 축은 `"0.3.01"=="0.3.1"` 같은 함정이 있었습니다.
- GitHub 하루 1회 확인은 예비 경로로 남아 있습니다.
- **build 71 이하(이미 설치된 앱)는 이 코드를 가질 수 없어** 예전처럼 팝오버를 열 때 하루 1회 GitHub 확인만 합니다. 이들이 한 번 업그레이드하고 나면 그다음 릴리스부터 빨라집니다.

### `--server-only` — 게시만 다시 · 현재 릴리스 심기

```sh
GH_OWNER=yehsung ./scripts/release-brew.sh 0.2.0 --server-only --dry-run   # 먼저 확인
GH_OWNER=yehsung ./scripts/release-brew.sh 0.2.0 --server-only
```

사전점검(zip 버전 · build · 서버 현재 build 포함)을 전부 돌리고, 태그 · GitHub 릴리즈 · Cask 커밋은 **건너뛰고**, tap 원격 게이트(로컬 커밋이 원격보다 앞서 있으면 그 푸시 포함)를 통과한 뒤에만 게시합니다. 쓰는 때:

- 전체 실행이 **서버 게시에서 실패**했을 때(마이그레이션 미적용, CLI 계정 문제 등) — 원인을 고치고 이것만 다시.
- 알림 기능을 처음 켤 때 **이미 brew 로 나간 현재 릴리스를 서버에 심을** 때. 선택 사항입니다 — 서버 알림을 읽는 첫 앱은 그다음 build 부터라, 심지 않아도 다음 릴리스가 첫 게시가 됩니다.

`dist/aing-check.zip` 은 **실제로 배포된 그 zip** 이어야 합니다. 원격 게이트가 tap 의 sha256 과 대조하므로, 그 뒤에 zip 을 다시 만들었다면 통과하지 못합니다.

### 역행 방지

서버 build 는 뒤로 가지 않습니다. 스크립트는 사전점검에서 `app_latest_release()` 를 읽어, 서버 build 가 이번 zip 의 build 보다 크거나 같은 build 에 다른 버전이 게시돼 있으면 **태그를 만들기 전에** 멈추고 강제 게시 SQL 을 안내합니다. 서버 함수도 같은 규칙으로 한 번 더 거절합니다(`app_release_regression`). 대개 낡은 zip 이거나 버전 착오이니, 강제하기 전에 그것부터 확인하세요.

### 되돌리기 (운영자 수동)

스크립트는 **강제 게시를 하지 않습니다.** 잘못 나간 릴리스를 내리고 알림도 이전 릴리스로 돌려야 할 때만, 운영자가 Supabase SQL Editor(또는 SQL 을 파일로 저장해 `supabase db query --linked --agent=no -f <파일>`)에서 마지막 인자 `true` 로 직접 게시합니다.

```sql
-- 예: 0.3.20(build 72)을 내리고 0.3.19(build 71)로 되돌림. 노트는 CHANGELOG 의 그 버전 섹션 항목 줄.
select public.app_publish_release('0.3.19', 71,
  array['3시간 근무 보상 안내를 루비로 고쳤어요','울트라가 없으면 상점으로 안내해요']::text[],
  true);
select public.app_latest_release();   -- 되읽어 확인
```

- **brew 를 먼저 되돌리세요.** tap 원격의 Cask 를 이전 버전으로 되돌려 푸시한 뒤 서버를 되돌립니다. 반대면 알림이 가리키는 버전과 brew 가 주는 버전이 어긋납니다.
- build 71 이하 앱은 GitHub `releases/latest` 만 보므로, 잘못된 릴리즈를 지우거나 pre-release 로 돌려 **GitHub 도 이전 버전을 가리키게** 하세요.
- 서버를 되돌려도 **이미 올린 앱은 내려가지 않습니다** — 자기 build 가 더 높으니 알림이 안 뜰 뿐입니다.
- 고쳐서 다시 낼 때는 **새 build 번호**로 릴리스하세요. 같은 build 에 다른 버전은 역행으로 거절됩니다.
- 노트에 작은따옴표가 있으면 두 번 씁니다(`'사장님''s'`). 역행으로 멈춘 스크립트가 출력하는 강제 게시 SQL 은 이미 이스케이프돼 있습니다.
- `app_publish_release` 는 service_role 과 소유자만 실행할 수 있습니다. `permission denied for function` 이 나오면 SQL Editor(소유자 권한)에서 실행하세요.

### 지금 무엇이 게시돼 있나 (읽기 전용)

```sh
supabase db query --linked --agent=no -o json "select public.app_latest_release() as r"
```

## 사용자 설치 / 업그레이드

배포 담당자가 릴리즈를 마치면 사용자에게 아래를 안내합니다.

```sh
# 최초 1회
brew tap yehsung/check
brew install --cask aing-check
# (tap + 설치를 한 줄로: brew install yehsung/check/aing-check)

# 이후 업데이트
brew update && brew upgrade --cask aing-check
```

brew 를 쓰지 않는 사용자에게는 DMG 주소를 줍니다: `https://github.com/yehsung/check/releases/latest/download/aing-check.dmg` (열고 앱을 Applications 로 끌어 놓기. 새 버전도 같은 주소에서 다시 받습니다).

앱은 공증(notarized)되어 있으므로 사용자는 격리 해제(`xattr`)나 `설치하기.command` 없이 바로 실행됩니다. 실행하면 메뉴바에 아이콘이 뜨고, 이후 가입/로그인 절차는 [`docs/team-install.md`](team-install.md) 의 2번 이후와 동일합니다.

Cask 는 업그레이드/삭제 시 실행 중인 앱을 먼저 종료하고(`uninstall quit` — 앱 종료 훅이 근무중이면 퇴근 동기화 후 종료), 설치/업그레이드 완료 후에는 `postflight` 가 앱을 백그라운드로 재실행합니다 — 업그레이드가 앱을 종료만 하고 방치해 근무가 미기록되는 일을 막기 위한 짝입니다.

## 공개 릴리즈의 의미 (사용자 인지 사항)

brew 배포는 앱 소스 저장소와 tap 저장소를 **public** 으로 두는 것을 전제로 합니다(private 저장소는 사용자마다 GitHub 인증 설정이 필요해 배포가 번거로워짐). 즉 **앱 바이너리(공증된 zip)와 Cask 가 인터넷에 공개**됩니다.

이것이 허용되는 이유:

- 앱은 누구나 받아 가입할 수 있습니다. 데이터 경계는 서버가 지킵니다 — 근무·메시지·찌르기는 같은 그룹 사람끼리만 보이고 닿으며, 비공개 그룹은 초대 코드·링크로만 들어옵니다.
- Supabase 접근은 RLS 로 보호되며, 번들에 들어가는 값은 **anon/public key** 뿐입니다(공개되어도 무방한 키). service_role 키나 비밀은 배포물에 포함되지 않습니다.

따라서 앱 공개는 **인지된 상태에서 허용한 리스크**입니다. 다만 다음은 유지해야 합니다.

- `.env.local`, service key, Supabase 대시보드 크리덴셜은 절대 커밋하지 않습니다(`.gitignore` 로 `.env.local`, `dist/` 등 제외).
- 비공개 그룹의 초대 코드는 그룹장·부그룹장이 공유하며, 유출되면 그룹 설정에서 새 코드를 만들어 대응합니다.
- 공개를 원치 않으면 두 저장소를 private 으로 만들 수 있으나, 사용자마다 `brew` 의 GitHub 인증(`HOMEBREW_GITHUB_API_TOKEN` 또는 `gh auth`)이 필요해집니다.

## 서버(Supabase) 운영

앱은 Supabase(Auth + REST)와 동기화합니다. URL: `https://<프로젝트 ref>.supabase.co`.
anon key 원문은 git 에 커밋하지 않습니다 — 로컬에선 `.env.local` 의 `CHECK_SUPABASE_ANON_KEY` 로 주입합니다.
앱에 `Supabase 키 오류`가 표시되면 주입한 anon key 가 원격에서 거부된 것입니다. Dashboard 의
Project Settings > API 에서 현재 anon/public key 를 다시 가져와 주입하세요.

### 스키마 적용

기존 스키마는 이미 적용되어 정상 동작 중입니다. 다만 **새 마이그레이션 SQL 이 추가된 릴리즈는 앱을 올리기 전에 반드시 적용**해야 합니다(위 파이프라인 1-1 단계). 새 표를 쓰는 앱을 먼저 배포하면 그 표를 쓰는 기능(예: 토큰 사용량 업로드)이 조용히 실패한 채 돌아갑니다 — 앱은 `DB 스키마 필요`를 표시하지만 다음 동기화에서 문구가 갱신되므로 놓치기 쉽습니다. 적용이 늦어도 로컬 원장이 그 달치를 보관하므로 push 직후 값은 스스로 복구됩니다.

```sh
supabase link --project-ref <프로젝트 ref>
supabase db push
```

> `supabase db push` 는 아직 적용되지 않은 마이그레이션만 올리므로 여러 번 실행해도 안전합니다. 계정이 여러 개면
> `supabase projects list` 로 위 project-ref 가 보이는 계정인지 먼저 확인하세요(다른 계정이면 403 이 납니다).

Dashboard 의 SQL Editor 에서 직접 실행하려면 `supabase/migrations/` 아래 SQL 파일들을
파일명(타임스탬프) 순서대로 실행합니다.

#### 함수를 `drop` + `create` 로 바꿀 때 — **인자 default 까지** 원본과 대조한다

> **반환 컬럼만 맞추고 넘어가지 마세요.** `drop function` + `create function` 은 인자의
> **기본값(`default`)** 을 같이 버립니다. default 만 빠진 함수는 SQL 로 부르면 멀쩡히 돌기 때문에
> 눈으로도 테스트로도 멀쩡해 보이지만, PostgREST 는 **본문에 실려 온 키의 집합으로 함수를 고릅니다** —
> 그 키를 생략하고 부르던 앱 요청이 `PGRST202`(404) 로 죽습니다. 서버만의 변경이라 **앱 버전과 무관**해
> 구버전 사용자까지 같이 죽고, 앱은 한 줄도 안 바뀌었는데 화면만 빕니다.
>
> **2026-09-12 v0.3.13 실사고** — `20260912143000_profile_center.sql` 이 `center` 컬럼을 얹으려고
> `minigame_board` 를 drop+create 하면서 원본의 `p_day date default null`
> (`supabase/migrations/20260908090000_minigame_scores.sql:152`) 에서 **default 만 떨어뜨렸습니다.**
> 앱은 '오늘' 순위를 볼 때 `p_day` 키를 아예 **보내지 않습니다**(`encodeIfPresent` —
> `Sources/check/SupabaseWorkModels.swift` 의 `MiniGameBoardRequest`). 서버에 `minigame_board(p_game)` 에
> 맞는 함수가 없어지자 미니게임 창이 최고기록·오늘 순위까지 **통째로 빈 화면**이 됐습니다(운영자 신고).
> 그 마이그레이션에 붙어 있던 프로브 26개는 **전부 초록이었습니다 — 프로브가 `p_day` 를 넣어서 불렀기
> 때문입니다.** 핫픽스: `supabase/migrations/20260912151142_minigame_board_default_restore.sql`.

> **대조하는 법**: `pg_get_function_identity_arguments` 를 쓰지 마세요 — 이름 그대로 오버로드를 가리는
> **신원**용이라 default 를 **안 보여 줍니다**. `pg_get_function_arguments` 를 써야 default 가 문자열에
> 같이 나옵니다. 바꾸기 **전에** 찍어 두고 바꾼 **뒤에** 같은지 되물으세요(사람 눈보다 정확합니다).
>
> ```sql
> -- 교체 전 / 교체 후 둘 다 돌려 출력을 그대로 비교한다 (관리자 SQL)
> select p.proname, pg_get_function_arguments(p.oid) as args
>   from pg_proc p
>  where p.pronamespace = 'public'::regnamespace
>    and p.proname in ('minigame_board','minigame_yesterday_winner')   -- 이번에 바꾼 함수들
>  order by 1;
> -- 기대: minigame_board | p_game text, p_day date DEFAULT NULL::date
> ```
>
> 마이그레이션 안에서 **기계로** 막는 것이 제일 낫습니다. 위 핫픽스 파일 끝의 `do $$ ... raise exception`
> 처럼, 문자열이 기대값과 다르면 배포가 멈추도록 사후 단언을 답니다.

> **프로브도 같이 고치세요.** 인자를 전부 채워 부르는 프로브는 default 가 사라진 것을 **원리적으로 못
> 봅니다.** default 가 있는 인자는 **빼고** 한 번 더 부르는 줄을 반드시 넣으세요 — 이번 사고에서 26개를
> 전부 통과시킨 것이 바로 이 구멍이었습니다.

> **함수 주석(`comment on function`)도 같이 날아갑니다.** `create or replace` 는 주석을 남기지만
> `drop` + `create` 는 지웁니다. 함수를 갈아 끼울 때는 원본 마이그레이션의 `comment on function` 도
> 같이 옮겨 붙이세요. 지금 무엇이 비었는지는 이렇게 봅니다.
>
> ```sql
> select p.proname, obj_description(p.oid,'pg_proc') is not null as has_comment
>   from pg_proc p where p.pronamespace = 'public'::regnamespace order by 1;
> ```

#### 별명·울트라 스키마에서 **지우면 안 되는 것** (v0.2.16)

> **`grant execute on function public.display_name_key(text) to authenticated;` 를 지우지 마세요.**
> 유니크 인덱스가 `display_name_key(display_name)` 식에 걸려 있어, profiles 에 인덱스 튜플이 새로 생길 때마다
> 이 함수가 **호출자 권한으로** 평가됩니다(PostgreSQL 이 그 자리에서 EXECUTE 를 검사합니다). 회수하면 아바타
> PATCH 가 HOT 갱신에 실패하는 순간에만 403 이 나는 **간헐적** 장애가 됩니다. `normalize_display_name` 도 같습니다.

> **`display_name_key`/`normalize_display_name` 을 고칠 때는 같은 마이그레이션에서
> `reindex index profiles_display_name_key_unique;` 를 함께 돌리세요.** PostgreSQL 은 함수를
> `create or replace` 해도 인덱스를 재구축하지 않아, 인덱스가 옛 정의로 만든 키를 그대로 들고 있게 됩니다
> (중복이 뚫리거나 멀쩡한 이름이 taken 이 됩니다). PG 메이저 업그레이드 후에도 같습니다.

> **`revoke execute on function public.unique_display_name(text, uuid) from anon, authenticated;` 를
> 되돌리지 마세요.** 이 함수는 가입 트리거 전용이고, 권한이 없어도 트리거는 멀쩡히 돕니다 —
> 이 함수를 부르는 `handle_check_auth_user` 가 `security definer` 라 본문 실행 중 유효 사용자가 호출자가
> 아니라 **소유자**이기 때문입니다. "권한이 없어서 가입이 죽나?" 싶어 다시 grant 하면
> `POST /rest/v1/rpc/unique_display_name` 이 열려 **anon 키만으로 전 사용자 별명을 열거**할 수 있습니다
> (응답이 `은호-2` 면 은호가 이미 있다는 뜻이라 존재 확인까지 공짜입니다).
> `revoke all ... from public` 하나로는 못 닫습니다 — Supabase 의 기본권한이 EXECUTE 를 PUBLIC 이 아니라
> 두 역할에 **직접** 붙이기 때문에 역할을 지목해 회수해야 합니다.

> ~~**울트라 하루 한도를 바꾸려면 두 곳입니다**~~ — **이 메모는 폐기됐습니다(v0.2.34).**
> 하루 한도(`ultra_poke_daily_limit`)는 **재화 경제로 대체**됐습니다. 발사 가능 여부는 이제 날짜별
> 횟수가 아니라 **잔량**이 정하고, 클라 상수 `ultraPokeDailyLimit` 은 삭제됐습니다.
> `ultra_used_today` 라는 상태 어휘만 옛 이름 그대로 남았는데, 지금 그 뜻은 "오늘 몫 소진"이 아니라
> **"잔량 0"** 입니다(어휘를 넓히지 않으려고 이름을 유지했습니다 — `20260901120000_admin_ultra_ledger.sql`).
>
> **지금 울트라 수급을 바꾸려면**: 자정 밑바닥은 `ultra_daily_floor(app_build)`, 구매 가격은
> `ultra_ruby_price()`(루비 5 — 2026-10-14 에 3 에서 올렸다, `20261014120000_ruby_economy_v2.sql`), 한 번에 사는 상한은 `ultra_buy_max()`(20). **보유 상한은 2026-09-13 에
> 폐지**됐습니다(`ultra_balance_cap()` 이 int4 최대값). 자세한 계약은 [재화 경제 문서](ultra-economy.md).

> **롤백 시 주의**: `drop function ultra_poke_user` 한 줄이면 울트라만 죽습니다. 다만 위 두 `grant execute`
> 와 `grant update on public.profiles to service_role` 은 **남겨 두세요** — 지우면 아바타 PATCH 와
> 운영자 수동 조치가 함께 죽습니다.

#### v0.3.13 소속 센터 표시 — **롤백 순서** (★ RPC 가 먼저, 컬럼은 나중)

되돌릴 일이 생기면 **순서가 전부입니다.** 아래 순서로만 하세요.

1. center 를 싣는 **다섯 RPC** 를 center 항이 없는 **직전 정의**로 되돌린다.
2. 가입 트리거 `handle_check_auth_user()` 를 직전 정의로 되돌린다.
3. **그 다음에야** `profiles.center` 컬럼을 뗀다. (급하지 않습니다 — 아래 참고)

> **반대로 하면 화면 넷이 동시에 죽습니다.** 다섯 함수는 본문이 전부 **문자열**이라
> (`pg_proc.prosqlbody` 가 null — 실서버에서 확인함) PostgreSQL 이 `profiles.center` 에 대한 의존성을
> 기록해 두지 않습니다. 그래서 `alter table public.profiles drop column center` 는 **막히지 않고 그냥
> 성공하고**, 그 순간부터 콕 찌르기 목록·AI 토큰 순위판·팀 리그·미니게임 순위가 호출될 때마다
> `42703`(column p.center does not exist) 로 한꺼번에 죽습니다. 서버만의 변경이라 **앱 버전과 무관**해
> 구버전 사용자까지 같이 죽습니다. 트리거(2)를 남겨 둔 채 컬럼을 떼면 더 나쁩니다 — 트리거가 실패하면
> 롤백이 `auth.users` INSERT 까지 되돌려 **가입 자체가 실패합니다.**

> **1·2 만 해도 사용자 화면은 정상입니다.** 네 모델의 `center` 가 전부 Optional 이라
> (`Sources/check/SupabaseWorkModels.swift` 의 `TeamLeaderboardEntry`·`PokeDirectoryEntry` 등) center 항이
> 없는 구버전 RPC 가 내려와도 디코딩이 죽지 않고 **배지만 사라집니다.** 그러니 3 은 서두르지 마세요 —
> 오히려 **컬럼은 남기고 RPC 만 되돌린 상태가 가장 안전한 정지 지점**입니다. 40명의 값이 그대로 남아
> 다시 켤 때 컷오프 백필을 또 하지 않아도 됩니다.

직전 정의는 아래 파일에 있습니다. **손으로 다시 쓰지 말고 그대로 베껴** 새 마이그레이션 한 파일로 묶으세요.

| 함수 | 직전 정의가 있는 파일 |
| --- | --- |
| `app_user_directory()` | `20260903131000_revert_team_poke.sql` |
| `token_usage_board(text)` | `20260912001500_shared_codex_bucket_reconcile.sql` |
| `minigame_board(text, date)` | `20260908090000_minigame_scores.sql` — ★ `p_day date default null`, **default 를 빠뜨리지 말 것** |
| `minigame_yesterday_winner(text)` | `20260908180000_minigame_prize_quorum.sql` (090000 이 아닙니다 — 정족수판이 나중입니다) |
| `team_weekly_leaderboard()` | `20260826010000_work_session_integrity.sql` |
| `handle_check_auth_user()` | `20260804010000_display_name_unique.sql` |

> `token_usage_board` 는 **절대 손으로 다시 쓰지 마세요.** 본문에 계정 우선·fork_safe 게이트·prefer_device·
> 옛 표 병합이 들어 있어, 다시 쓰면 지난 두 주의 사고 수정이 통째로 사라집니다.
>
> 되돌릴 때도 위 **"함수를 drop+create 할 때"** 규약이 그대로 적용됩니다 — `minigame_board` 의
> `p_day` default 와, 두 미니게임 함수의 `comment on function` 을 같이 옮겨 붙이세요.

1·2 가 끝났는지 확인(**0 이어야** 정상):

```sql
select count(*) from pg_proc
 where pronamespace = 'public'::regnamespace
   and proname in ('app_user_directory','token_usage_board','minigame_board',
                   'minigame_yesterday_winner','team_weekly_leaderboard','handle_check_auth_user')
   and prosrc like '%center%';
```

3 단계는 위 count 가 0 인 것을 **눈으로 확인한 뒤에만** 합니다.

```sql
-- ★ 되돌릴 수 없습니다. 40명의 센터 값이 사라집니다.
alter table public.profiles drop constraint if exists profiles_center_valid;
alter table public.profiles drop column if exists center;
```

`revoke select (center) ...` 는 따로 하지 않아도 됩니다 — 컬럼이 사라지면 컬럼 단위 권한도 같이 사라집니다.
(`update (center)` 는 사장님 지시로 이미 회수돼 있습니다 — `20260912161754_center_revoke_user_update.sql`.
컬럼을 남기는 정지 지점을 고르더라도 **이 회수를 되돌리지 마세요.** 센터는 가입 때 한 번 고르는 값이고,
잘못 고른 사람은 운영자가 SQL 로 고칩니다.)

마지막으로 PostgREST 에 스키마를 다시 읽힙니다.

```sql
notify pgrst, 'reload schema';
```

### 무료 플랜 일시정지 → Restore

무료 플랜은 7일 미사용 시 프로젝트가 자동 일시정지되고, 이 상태에서는 앱에 연결 오류가 납니다
(실제로 겪은 상황). 소유 계정으로 [supabase.com/dashboard](https://supabase.com/dashboard)에서 해당
프로젝트의 **Restore** 를 누르면 몇 분 뒤 복원됩니다. 스키마/데이터는 유지되므로 재적용은 불필요합니다.

### 관리자 SQL (선택)

> 2026-12-01 그룹 개편 전 기준 기록입니다(표·함수 이름 teams·create_team 은 서버 옛 이름).

팀 생성/합류는 앱 UI 로 충분하지만, SQL Editor 에서 직접 다룰 수도 있습니다. `weekly_goal_hours` 는
**구성원 1인당 주간 목표**입니다(그룹 총합 아님). 참여코드는 `create_team` RPC 로 만들 때만 자동 발급됩니다.

```sql
-- 앱과 동일하게 참여코드까지 자동 발급하며 만들기(로그인 사용자 컨텍스트):
select * from public.create_team('팀이름', 60);

-- 코드를 직접 정하는 저수준 삽입(코드는 팀마다 고유해야 함):
insert into public.teams (name, invite_code, weekly_goal_hours) values ('팀이름', '코드', 60);

-- 기존 팀의 주간 목표시간 변경(다음 새로고침부터 반영):
update public.teams set weekly_goal_hours = 40 where name = '팀이름';
```

## 트러블슈팅

- **`stapler validate` 실패 / 스테이플 없음** — `dist/aing-check.zip` 이 공증 전(예: `package-local.sh` 산출물)일 때 발생합니다. `./scripts/package-notarized.sh` 로 다시 만드세요.
- **`aing-check.dmg 이 없습니다` / `DMG 내부 앱 버전(…)이 릴리스 버전(…)과 다릅니다` / `DMG 내부 build(…)가 zip 의 build(…)와 다릅니다`** — DMG 가 없거나 낡았습니다. zip 과 같은 앱으로 다시: `./scripts/package-dmg.sh dist/aing-check.app`. zip 까지 낡았으면 `./scripts/package-notarized.sh`. DMG 공증만 계속 실패하고 당장 나가야 하면 `SKIP_DMG=1 ./scripts/release-brew.sh <버전>` 으로 zip 만 내보내고, 나중에 `gh release upload v<버전> dist/aing-check.dmg --repo yehsung/check` 로 채웁니다.
- **`dmgbuild 설치에 실패했습니다`** — 처음 한 번 PyPI 에서 받습니다. 네트워크를 확인하고 다시 돌리세요. 설치가 꼬였으면 `.build/dmgbuild-venv` 를 지우면 다음 실행이 새로 만듭니다.
- **`CHANGELOG.md 에 '## <버전>' 섹션이 없거나 비어 있습니다`** — 이번 버전의 변경 내용을 아직 안 적은 것입니다. `CHANGELOG.md` 맨 위에 `## <버전>` 을 만들고 사용자 문장으로 한 줄씩(2~4줄) 적은 뒤 다시 실행하세요. 앱 배너에 그대로 뜨는 문구이므로 내부 구조·파일명 대신 "무엇이 좋아졌는지"를 씁니다.
- **`gh auth status` 실패** — `gh auth login` 을 다시 실행합니다.
- **tap 저장소를 찾을 수 없음** — `../homebrew-check` 에 클론했는지, 아니면 `GH_TAP_DIR` 로 경로를 지정했는지 확인합니다. 저장소가 없으면 스크립트가 `gh repo create ...` 안내를 출력합니다. 이 확인은 사전점검이라 태그·릴리즈가 나가기 전에 멈춥니다.
- **`서버 게시(app_publish_release)가 실패했습니다`** — brew 쪽(태그·릴리즈·tap)은 이미 끝났습니다. 함께 출력된 원인(바로 아래 항목)을 고친 뒤 **게시만 다시** 하세요: `./scripts/release-brew.sh <버전> --server-only` (먼저 `--dry-run` 을 붙여 확인). 게시가 됐는지 모르겠으면 [지금 무엇이 게시돼 있나](#지금-무엇이-게시돼-있나-읽기-전용)로 봅니다 — 같은 build 로 다시 게시하면 `unchanged` 로 끝나니 재실행은 안전합니다.
- **`서버의 현재 릴리스를 읽지 못했습니다` / `supabase db query` 실패** — 대개 셋 중 하나입니다. (1) 릴리스 알림 마이그레이션이 아직 서버에 없음(`function public.app_latest_release() does not exist`) → 위 "스키마 적용" 대로 먼저 적용. (2) supabase CLI 가 다른 계정으로 로그인됨(403) → `supabase projects list` 에 `<프로젝트 ref>` 가 보이는지 확인하고, 안 보이면 `supabase login` 으로 소유 계정에 다시 로그인. (3) 이 체크아웃이 link 되지 않음 → `supabase link --project-ref <프로젝트 ref>` (`supabase/` 는 git 에서 제외라 새로 클론한 곳·워크트리에는 link 정보가 없습니다).
- **`… 역행이라 아무것도 건드리지 않고 멈춥니다` / `app_release_regression`** — 대개 `dist/aing-check.zip` 이 낡았거나 버전을 잘못 골랐습니다. zip 을 다시 만들고 버전을 확인하세요. 정말 되돌리는 것이면 [되돌리기](#되돌리기-운영자-수동)대로 운영자가 직접 강제 게시합니다.
- **`tap 원격(origin/main)의 Casks/aing-check.rb 가 이번 릴리스가 아닙니다`** — 전체 실행이면 tap 푸시가 원격에 닿지 않은 것입니다. `git -C ../homebrew-check status`, `git -C ../homebrew-check log --oneline -1 origin/main` 으로 확인하고 같은 명령을 다시 돌리면 앞선 커밋을 푸시합니다. `--server-only` 라면 대개 `dist/aing-check.zip` 이 배포된 zip 과 다릅니다(그 뒤 다시 패키징함) — 배포된 zip 으로 되돌리거나 새 버전으로 릴리스하세요.
- **`tap 저장소가 원격보다 N커밋 뒤처져 있습니다`** — 다른 곳에서 tap 이 갱신됐습니다. `git -C ../homebrew-check pull --ff-only` 후 다시 실행합니다.
- **`HEAD 의 Cask 가 이번 릴리스가 아닙니다 — 푸시하지 않습니다`** — tap 로컬에 이번 릴리스와 무관한 커밋이 푸시되지 않은 채 남아 있습니다. `git -C ../homebrew-check log --oneline @{u}..HEAD` 로 무엇인지 보고, 필요 없는 커밋이 확실할 때만 `git -C ../homebrew-check reset --hard @{u}` 로 정리한 뒤 다시 실행합니다.
- **`항목이 서버 알림 규칙(8줄 이하 · 한 줄 200자 이하)에 어긋납니다`** — CHANGELOG 섹션의 `- ` 항목을 8줄 이하로 줄이거나 긴 줄을 나눕니다(배너에는 어차피 앞의 몇 줄만 보입니다).
- **사용자가 옛 버전을 받음** — `brew update` 로 tap 을 먼저 갱신한 뒤 `brew upgrade --cask aing-check` 를 실행하도록 안내합니다.
- **`출처 경로 … 에 미커밋 소스가 있다`(package-notarized.sh)** — 다른 세션의 미커밋 `Sources/`·아이콘·패키징 스크립트 등이 있는 체크아웃입니다(미커밋 `Tests/` 는 걸리지 않습니다). 남의 파일을 stash·되돌리지 말고 깨끗한 워크트리를 만들어 거기서 패키징합니다. 로컬 확인만이면 `ALLOW_DIRTY_BUILD=1`(릴리스 불가).
- **`zip 의 소스 커밋(…)과 이 작업 트리의 HEAD(…) 사이에 바이너리 입력(…)이 바뀌었다`** — 패키징 뒤에 앱에 들어가는 파일(`Sources` · 아이콘 · 패키징 스크립트 등)을 바꾼 커밋이 들어왔습니다. 그 변경은 zip 에 없습니다 — 지금 HEAD 로 다시 패키징합니다. 시험·문서만 바뀐 커밋은 여기에 걸리지 않습니다.
- **`zip 의 소스 커밋(…)이 이 작업 트리의 HEAD(…)의 조상이 아니다`** / **`… 견주지 못했다`** — 빌드한 워크트리가 아닌 다른 가지(또는 그 커밋이 없는 클론)에서 릴리스하고 있습니다. 빌드한 워크트리에서 돌리거나 지금 HEAD 로 다시 패키징합니다.
- **`태그 v… 가 이미 … 를 가리킨다`** — 같은 판 번호가 이미 다른 커밋에 붙어 있습니다. 태그를 옮기지 말고 판(build)을 올립니다.
- **`zip 안 앱이 미커밋 소스가 있는 작업 트리에서 빌드됐다` / `zip sha256 … 이 출처 기록 … 과 다르다`** — dirty 빌드이거나 패키징 뒤 zip 이 바뀌었습니다. 깨끗한 워크트리에서 `./scripts/package-notarized.sh` 를 다시 돌립니다.
- **`릴리즈 v… 에 이번과 다른 자산이 이미 올라가 있습니다`** — 같은 판을 다른 파일로 다시 내려 하고 있습니다. 대개 새 판으로 내야 합니다. 정말 교체해야 하면 [같은 판 자산 교체](#같은-판-자산-교체-예외-절차).

## 맥 앱스토어(MAS) 판 (접음 · 기록)

> 맥 앱스토어 판은 2026-10-18 출시를 접었습니다. 아래 절은 그때의 절차를 남긴 기록입니다.

같은 소스를 `-DCHECK_MAS` 로 빌드한 **별개 앱**입니다. 아이폰과 같은 App Store 레코드 **아잉체크(6812768622)** 에 macOS 를 붙인 유니버설 구매이고,
번들 ID 도 아이폰과 같은 `com.yehsung.aingcheck` 입니다. Developer ID 판(`kingcheck` — brew·DMG)은 **그대로 유지**합니다. 둘은 번들 ID 가 달라
따로 설치되고(파일도 `AingCheck.app` 과 `aing-check.app` 으로 갈린다), 키체인·설정·기기 ID 를 나누지 않으므로 MAS 로 옮기는 사람은 한 번 다시 로그인합니다.

| | Developer ID 판 | MAS 판 |
| --- | --- | --- |
| 스크립트 | `build-local.sh` → `package-notarized.sh` → `release-brew.sh` | `package-mas.sh` (업로드는 손으로 — 아래) |
| 번들 · 파일 · 표시 이름 | `kingcheck` · `aing-check.app` · aing-check | `com.yehsung.aingcheck` · `AingCheck.app` · 아잉체크 (`CFBundleName` 은 ASCII `AingCheck`) |
| 서명 | Developer ID Application + 하드닝 런타임 + 공증·스테이플 | Apple Distribution + 하드닝 런타임 + 샌드박스 엔타이틀먼트 + `embedded.provisionprofile`, pkg 는 Mac Installer Distribution. 공증 없음(애플이 다시 서명) |
| 업데이트 | 앱 안 [지금 업데이트](brew · DMG 자가 교체) | App Store 만. 앱 안 업데이트 코드는 `#if CHECK_MAS` 로 **컴파일에서 빠진다** |
| 산출물 · 빌드 캐시 | `dist/aing-check.{app,zip,dmg}` · `.build/` | `dist/mas/AingCheck.{app,pkg}` · `.build-mas/` (서로 덮지 않는다) |

### 서명 자산 (저장소 밖 — 2026-10-14 ASC API 로 만듦)

| 무엇 | 어디 | 만료 |
| --- | --- | --- |
| 앱 서명 `Apple Distribution: <개발자 이름> (<팀 ID>)` | 로그인 키체인(아이폰 배포와 공용) | 2027-09-17 |
| pkg 서명 `3rd Party Mac Developer Installer: <개발자 이름> (<팀 ID>)` | **전용 키체인** `~/Library/Keychains/<전용 키체인>.keychain-db` — 검색 목록에 넣지 않았다. 스크립트가 `productbuild --keychain` 으로 지정하고, 암호 `<비밀 폴더>/mas/keychain-password`(600)를 stdin 으로 넘겨 잠금을 푼다(암호 창 없음) | 2027-10-13 |
| 프로파일 `aing check Mac AppStore`(MAC_APP_STORE) | `<비밀 폴더>/mas/aingcheck-mac-appstore.provisionprofile` → 앱의 `Contents/embedded.provisionprofile` | 2027-09-17 |
| ASC API 키 | `~/.appstoreconnect/private_keys/AuthKey_<키 ID>.p8`, 발급자 ID 는 `.env.local` 의 `ASC_API_ISSUER`(공개 저장소라 여기 적지 않는다) | — |

프로파일은 **그 Apple Distribution 인증서에 묶여** 있습니다. 인증서를 새로 만들면 프로파일도 같은 이름으로 다시 만들어야 하고, 스크립트는 서명에 쓴
인증서가 프로파일 안에 없으면 멈춥니다.

### 엔타이틀먼트 — `packaging/mas.entitlements`

| 키 | 왜 |
| --- | --- |
| `com.apple.security.app-sandbox` | MAS 필수 |
| `com.apple.security.network.client` | Supabase REST · Realtime 웹소켓 · 사용량 API |
| `com.apple.security.files.user-selected.read-only` | 아바타 사진 고르기(NSOpenPanel) |
| `com.apple.security.temporary-exception.files.home-relative-path.read-only` = `/.claude/` `/.codex/` `/.gemini/` `/Library/Application Support/orca/` `/Library/Application Support/Claude/local-agent-mode-sessions/`(v0.3.73) | AI 토큰 집계가 사용자 홈의 AI 도구 사용 기록을 **읽기만** 한다(2026-10-14 소유자 결정: 폴더 고르기 대신 예외 권한 신청, 반려 위험 감수). ASC 의 *App Sandbox Entitlement Usage Information* 에 사유를 적어야 한다 |
| `com.apple.application-identifier` · `com.apple.developer.team-identifier` | 프로파일과 짝(`<팀 ID>.com.yehsung.aingcheck` · `<팀 ID>`) |

그 밖의 키는 없습니다 — Developer ID 전용(하드닝 런타임 예외 등)도, `get-task-allow` 도 없고, 스크립트가 서명 뒤 **서명된 엔타이틀먼트가 이 파일과
정확히 같은지** 다시 잽니다. 키를 더하면 프로파일이 허락하는지(`security cms -D -i <프로파일>` 의 `Entitlements`)부터 보세요.

**샌드박스 실측(2026-10-14, 같은 엔타이틀먼트만 단 프로브 앱):**
`homeDirectoryForCurrentUser` · `NSHomeDirectory()` · `$HOME` 은 전부 컨테이너(`~/Library/Containers/<번들>/Data`)이고 **실제 홈은 `getpwuid` 만** 준다.
예외 네 경로는 목록·열기·읽기가 되고(경로에 공백이 있는 Orca 도), 쓰기는 EPERM, 예외 안의 심볼릭 링크가 **밖**을 가리키면 EPERM, 예외 밖
(`~/Documents` · `~/Desktop` · `~/.ssh` · `~/Library/Application Support` · 홈 자체)은 전부 EPERM 이었다. sqlite 는 `-wal` 만 있고 `-shm` 이 없으면
READONLY 열기가 `SQLITE_CANTOPEN(14)` — `immutable=1` 은 열리지만 WAL 의 최신 행을 놓치고, `.db`+`-wal` 을 컨테이너 임시 폴더로 복사해 열면 전부 읽힌다.
`-shm` 이 있으면(쓰는 프로세스가 열어 둔 상태 포함) READONLY 가 WAL 까지 읽는다. 자식 프로세스 `/usr/bin/security find-generic-password … -w` 와
CGEventSource 유휴 시간은 샌드박스 안에서도 됐다(앱스토어 판이 Claude 리밋을 빼는 건 기술이 아니라 심사 지침 때문이다).

### 한 번에: 빌드 → 서명 → pkg → 검증

```sh
# .env.local 에 CHECK_SUPABASE_ANON_KEY 와 ASC_API_ISSUER (워크트리에서 내면 메인의 .env.local 을 복사해 둔다)
./scripts/package-mas.sh 0.3.52 105 --validate     # <버전> <build> — 같은 커밋의 Developer ID 릴리스와 같은 값
# → dist/mas/AingCheck.pkg (stdout 마지막 줄), dist/mas/validate.log, dist/mas/AingCheck.app.dSYM(크래시 기호화용)
```

스크립트가 멈추는 곳(하나라도 어긋나면 pkg 를 남기지 않는다):
- **anon 키** 가 없거나 anon 이 아니면(service_role 이면) 멈춘다 — 키 없는 번들은 서명·검증·업로드를 다 통과하고 심사관만 로그인을 못 한다.
- **방금 만든 바이너리인가**: 빌드 전에 산출물을 지우고, 빌드 뒤 '빌드 시작보다 새것' · '어떤 소스보다 새것' 을 잰다(Xcode 27 산출물 경로 함정).
- **CHECK_MAS 갈래가 컴파일됐나**: 자가 업데이트(`brew upgrade --cask` · `releases/latest/download` · `api.github.com/repos` · `aing-check-update`),
  타사 자격증명(`Claude Code-credentials`), 외부 실행(`account/usage/read` · `/opt/homebrew/bin/agy`) 문자열이 바이너리에 0건이어야 한다.
  16바이트 이상만 쓴다 — 15바이트 이하 Swift 문자열은 코드에 인라인돼 바이트 검색으로 원리상 못 찾는다.
- **SDK 스탬프**를 빌드 SDK 로 고치고(LD 도구 항목은 보존) 두 아키텍처 · minos = `LSMinimumSystemVersion` 을 잰다.
- **프로파일**: 앱 ID · 팀 · 플랫폼 OSX · 만료 전 · 기기 목록 없음 · 서명 인증서 포함. 엔타이틀먼트가 프로파일 밖이면 멈춘다.
- **서명**: 서명자 = Apple Distribution, Identifier = 번들 ID, 엔타이틀먼트 = 파일, `--verify --deep --strict`. quarantine 속성 0.
- **pkg**: 서명자 = Mac Installer Distribution, 펼친 pkg 안의 앱 CDHash = 방금 서명한 앱, 그 안의 build · anon 키.
- **검증**(`--validate`): `altool --validate-app` 의 rc 0 **과** 성공 문구(`VERIFY SUCCEEDED`) 둘 다.

Info.plist 는 스크립트가 키마다 씁니다: `LSApplicationCategoryType=public.app-category.productivity`, `ITSAppUsesNonExemptEncryption=false`,
`DT*`·`BuildMachineOSBuild` 는 지금 툴체인에서 읽은 값(`xcodebuild -version` · `xcrun --show-sdk-*` · `sw_vers`), `CFBundleDevelopmentRegion` 은
Developer ID 판처럼 넣지 않습니다(넣으면 시스템 패널 언어와 `Locale.current` 가 판마다 달라진다). 리소스 번들(`check_check` · `check_CheckCore`)의
`CFBundleIdentifier` 는 SwiftBuild 가 빌드한 폴더 이름으로 적기 때문에(`v0351-maspipe.check.resources` 식) `com.yehsung.aingcheck.resources.<타깃>` 으로
고정합니다. 개인정보 매니페스트는 `Sources/check/Resources/PrivacyInfo.xcprivacy`(앱 코드 쪽이 관리)를 `Contents/Resources/` 에 넣습니다.

**리허설**: 맥 앱스토어 판 앱 코드(`#if CHECK_MAS` 갈래)가 아직 없는 소스에서는 금지 문자열 게이트를 증명할 수 없어 멈춥니다. 파이프라인만 미리
돌려 보려면 `MAS_REHEARSAL=1` — 그 게이트를 경고로 낮추고 pkg 이름을 `AingCheck-rehearsal.pkg` 로 바꿉니다(이건 올리지 않는다). 갈래가 있는
소스에서는 `MAS_REHEARSAL` 을 거부하므로 제출본에서 게이트를 끄는 손잡이는 없습니다.

### 업로드 (사람이 따로 — 스크립트는 올리지 않는다)

```sh
xcrun altool --upload-package dist/mas/AingCheck.pkg --apple-id 6812768622 \
  --api-key <키 ID> --api-issuer "$ASC_API_ISSUER" --wait
```

- 검증과 업로드는 **호출을 나눕니다**(파이프로 묶은 테스트가 빨간 채로 푸시된 전례). 검증이 초록인 `validate.log` 를 본 뒤에 올립니다.
- `--apple-id` 는 레코드를 직접 집습니다. 번들 ID 로 찾게 두면 레코드에 macOS 플랫폼이 붙기 전에는
  `Unable to find Apple ID for Bundle ID 'com.yehsung.aingcheck' on platform 'macOS App'` 로 죽습니다(2026-10-14 검증에서 실측 — `--apple-id` 를 주면
  macOS 플랫폼이 없어도 `VERIFY SUCCEEDED`). **업로드 명령은 이 저장소에서 아직 한 번도 실행하지 않았습니다** — 첫 업로드 전 ASC 에서
  아잉체크에 macOS 플랫폼을 추가해 두세요(유니버설 구매는 한 번 붙이면 뗄 수 없습니다 — 소유자 결정).
- 그 뒤: 맥 TestFlight 내부 테스트로 실제 샌드박스 실행(로그인 화면이 키체인 창 없이 뜨는지 · 근무 시작/종료 · 단축키 · 유휴 감지 · 아바타 · Realtime ·
  토큰 집계) → 심사 제출. 제출 자료(설명 · 스크린샷 · 예외 권한 사유 · 리뷰 노트)는 따로 준비합니다.

### build 번호 — 카운터는 하나

서버는 채널(번들 ID)을 모르고 **`CFBundleVersion` 정수만** 봅니다(`profiles.app_build` → 메시지 `target_outdated` · 오목/체스/채팅 게이트 등).
그래서 MAS 판은 Developer ID 판과 **같은 build 줄**을 씁니다: 같은 커밋이면 같은 버전·build, MAS 만 다시 올려야 하면 번호를 하나 소모하고 다음
DMG 릴리스는 그 위에서 이어 갑니다. 스크립트는 `scripts/build-local.sh` 의 build 보다 낮으면 멈추고, 다르면 경고합니다. App Store 의 build 문자열은
플랫폼마다 따로라 아이폰(1.0.x · 16 …)과 겹치지 않습니다.

MAS 판은 심사를 거치는 만큼 늦게 도착합니다. **서버의 build 게이트(`chess_min_build()` 같은 것)를 올리는 변경은 MAS 빌드가 판매 중이 된 뒤에**
적용하세요 — 그 전에 올리면 심사를 기다리는 MAS 사용자가 구버전으로 판정돼 메시지·대결 상대에서 빠집니다.

### MAS 트러블슈팅

- **`Sources 에 '#if … CHECK_MAS' 갈래가 없다`** — 맥 앱스토어 판 앱 코드가 병합되지 않은 소스입니다. 병합하거나, 파이프라인 리허설이면 `MAS_REHEARSAL=1`.
- **`CHECK_MAS 판 바이너리에 빠졌어야 할 코드가 있다: …`** — 찍힌 문자열의 코드 경로가 `#if !CHECK_MAS` 로 감싸이지 않았습니다(또는 `-DCHECK_MAS` 가
  안 들어간 빌드). 금지 목록에서 지우는 것으로 해결하지 마세요 — 그 기능을 앱스토어 판에 **남기기로** 정했고 심사상 안전할 때만 목록을 고칩니다.
- **`서명 인증서(SHA-1 …)가 프로파일에 없다`** — 프로파일이 다른 Apple Distribution 인증서로 만들어졌습니다. 프로파일을 지금 인증서로 다시 만듭니다.
- **`'Apple Distribution: …' 가 여럿이다`** — 갱신 직후 유효한 인증서가 둘입니다. 프로파일에 든 쪽의 SHA-1 을 `MAS_APP_IDENTITY_HASH` 로 줍니다.
- **`설치 패키지 키체인을 열지 못했다`** — `<비밀 폴더>/mas/keychain-password` 가 키체인 암호와 다릅니다.
- **`altool 이 rc 0 인데 성공 문구가 없다`** — `dist/mas/validate.log` 를 직접 읽고 판정합니다(문구가 바뀌었을 수 있다).
- **`write: Permission denied` 네 줄(pkgbuild/productbuild)** — 에이전트의 샌드박스 셸에서 빈 폴더 하나짜리 `pkgbuild --root` 도 똑같이 찍었습니다.
  내용물과 무관하고 pkg 는 정상이었습니다(서명 확인 · 펼침 · CDHash · `VERIFY SUCCEEDED`).
