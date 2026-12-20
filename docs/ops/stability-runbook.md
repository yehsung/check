# 운영 안정성 런북 — 계측 · 백업 · 복원

근거: `docs/plan/service-stability-audit-2026-10-30.md`(2026-10-29 18:54 KST 장애: PGRST003 · 504 · 57014 · cron 시작 시간 초과). 도구는 `scripts/ops/`.
비밀값(.env.local 키·CLI 토큰)은 모든 도구가 프로세스 안에서만 읽는다. 출력·인자·파일에 남기지 않는다.

## 1. 계측 — `stability-snapshot.py`

```sh
python3 scripts/ops/stability-snapshot.py              # 한 줄 → ~/aing-check-ops/snapshots.jsonl (폴더 700)
python3 scripts/ops/stability-snapshot.py --report 24  # 최근 24시간 표
python3 scripts/ops/stability-snapshot.py --stdout --log-end 2026-10-29T10:00:00Z --log-minutes 30  # 지난 구간 재집계
```

- **DB 연결을 쓰지 않는다.** Metrics API(메모리·스왑·CPU·연결·PostgREST 풀)와 관리 API 로그 엔드포인트(건수만)만 읽는다.
- 로그 창은 직전 줄의 창 끝부터 이어 센다(빈틈·겹침 없음, 수집 지연 1분). 키체인을 못 읽으면 로그만 건너뛰고 `skipped` 를 적는다.
- 예외 하나 — **cron 지연**: `public.cron_minutely_lag()`(서버 초안 20261218020000, service_role 만 실행)를 PostgREST GET 한 번(읽기 전용
  트랜잭션 · 10초 상한)으로 읽어 `cron_lag`(alert · lag_seconds · 도는 중/독/느린 단계 수 · 15분 실패 sqlstate 별 수)를 적는다. 실패 메시지 본문은 안 가져온다.
  함수가 운영에 아직 없으면(404) 아무것도 적지 않는다. 끄기 `--no-cron-lag`. `--report` 끝에 '경보(alert) N · 최대 지연' 한 줄.
  자기 시험(네트워크 없음): `python3 scripts/ops/selftest-stability-snapshot.py`.
- 5분 주기 등록 예시: `scripts/ops/com.aingcheck.stability-snapshot.plist.example`. **설치는 사용자 결정.**
- 함정: Metrics 응답은 캐시된다. 지문이 같거나 CPU 카운터가 멈추면 표에 `갱신없음`으로 나오며 0 으로 읽지 않는다.
  경과 시간은 서버 CPU 카운터 합 ÷ CPU 수로 잰다. 스왑은 **페이지/초**다(서버 page size 미확인이라 바이트로 바꾸지 않는다).
- 술어 검증: 2026-10-29 09:30–10:00 UTC 를 다시 세면 504 80 · 5xx 82 · PGRST003 7 · 57014 3 · cron 7 로, 감사 문서 §3 과 같다.

## 2. 장애 때 볼 숫자 (같은 시간축)

| 숫자 | 출처 | 읽는 법 |
|---|---|---|
| 5xx · 504 | 로그 `HTTP/1.1" 5xx` | PostgREST 오류 로그 건수다. 실패율도 사용자 수도 아니다 |
| PGRST003 | 로그 | 풀 확보 실패. `pgrst_db_pool_timeouts_total`(풀TO+) 증가와 함께 본다 |
| 57014 | 로그 `canceling statement due to statement timeout` | authenticated 8초, anon 3초 |
| cron 실패 | 로그 `job startup timeout` | cron 은 장애의 피해자일 수 있다(문서 §1) |
| swpin/s · swpout/s | `node_vmstat_pswpin/out` 차이 | 점유량(스왑MiB)과 **활동**은 다르다. 활동이 판단 기준이다 |
| iowait% · idle% | `node_cpu_seconds_total` 차이 | idle 을 뺀 나머지 전부를 CPU 사용률로 부르지 마라(iowait 포함) |
| 풀대기 · 풀 크기 | `pgrst_db_pool_waiting` · `_max` | PostgREST 풀은 **10** 이다(전체 `max_connections` 60 과 별개) |

기준선(2026-10-30 02:54–03:10 KST, 야간 저부하, 갱신 구간 2개): 가용 메모리 90–94MiB / 436MiB, 스왑 점유 508–571MiB,
**스왑 입력 397–459 · 출력 366–386 페이지/초**, iowait 8.0–8.3%, idle 약 84%, PostgREST 풀 가용 8–9/10 · 대기 0,
pg 백엔드 18/60, 로그 오류 0. 두 번째 구간(02:57–03:10)에는 아래 백업 덤프 세 번이 들어 있다. 그 사이 스왑 점유가 63MiB 늘었다.

## 3. 백업 — `backup-db.sh` · 주간 작업

```sh
scripts/ops/backup-db.sh                      # ~/aing-check-backups/<UTC 시각>/ , 완료본 14개 보존(--keep N)
scripts/ops/backup-db.sh --download-storage   # 사진(Storage 본체)까지 — 개수·바이트가 운영 집계와 다르면 사진 부분 실패(종료 5·6, DB 완료본은 남음)
scripts/ops/backup-freshness.sh               # 마지막 완료본이 8일 넘으면 STALE(종료 1) · 사진을 받는 중이면 사진 포함 완료본도 8일 기준(STALE 사진) — 읽기만
bash scripts/ops/selftest-backup.sh           # 도구 자기 시험(운영 · Docker · 네트워크 없이 가짜 supabase 로)
```

**정책** (대표 결정 2026-11-03 "주 1회 자동 백업(4벌 보관)" + 이 절)

| 항목 | 값 |
|---|---|
| 주기 | 주 1회. LaunchAgent `com.aingcheck.weekly-backup` 가 매일 04:30 깨워, KST 02–06시이고 마지막 성공이 6.5일 넘었을 때만 돈다(실패하면 다음 새벽에 다시) |
| 보관 | 완료본 4벌(`--keep 4`) — 약 4주 |
| RPO(잃을 수 있는 최대 기간) | **7일**. 더 줄이려면(매일 · 플랫폼 PITR) 대표 결정 |
| 범위 | DB 전체(roles · schema · platform · data). **사진은 주간 작업에 `--download-storage` 를 켠 뒤부터** 포함 |
| 위치 | 이 맥 `~/aing-check-backups`(폴더 700 · 파일 600)뿐. 맥 밖(외부 암호화) 사본은 없다 — 대표 결정 전 |
| 끊김 확인 | `backup-freshness.sh`(기준 8일 — DB 완료본, 그리고 최신 완료본이 사진을 받으려 했으면 사진 포함 완료본도). 실패 알림은 이 맥 화면 알림뿐이다(맥 밖 알림 없음) |
| 복원 검증 | **매월 1회** 최신 완료본으로 `restore-drill.sh`(4절). 결과 표(행 수 · RPC · 체크섬)를 운영 기록에 남긴다 |

- 지금 돌고 있는 작업은 저장소 밖 `~/aing-check-ops/weekly-backup.sh` 이고 `backup-db.sh --keep 4` 만 부른다(사진 없음).
  저장소 정본 `scripts/ops/weekly-backup.sh` 는 같은 규칙에 `--download-storage` 를 더한 것이다(버전 관리용 사본).
  **켜는 법(운영 결정 뒤)**: 정본을 `~/aing-check-ops/weekly-backup.sh` 에 덮어 쓰거나 LaunchAgent 가 정본을 가리키게 한다.
  첫 실행은 운영 Storage 를 service_role 로 읽는다(카드 승인). 켠 다음 완료본에서 `backup-freshness.sh` 가 "사진 포함(N개 …)" 을 보여야 한다.
- 사진 대조: `storage-download.py` 의 실패 0, 버킷별 개수 · 바이트가 **목록 요약과 디스크 실물 둘 다** `prod-counts.json` 의 운영 집계와 같아야
  사진까지 든 완료본이다(`storage-verify.py check`). 어긋나면 종료 5(받기 실패) · 6(개수 · 바이트)이고, 성공 표시가 안 남아 다음 새벽에 다시 받는다.
  **그래도 DB 덤프는 버리지 않는다** — 덤프는 온전하므로 완료본으로 올리고(마지막 줄 = 경로) `manifest.json` 의 `storage_download` 에
  `verified=false` · `failed_step`(download|verify|sums) · `exit_code` · `problems`(버킷 이름 · 숫자만)를 남긴다. 예전엔 사진 몇 장 차이로 온전한 DB 덤프까지
  버려, 며칠 이어지면 DB 백업이 끊겼다(codex 리뷰 O02 둘째 판). 보존 정리는 사진 대조를 통과한 가장 새 완료본 하나를 늘 남긴다(부분 실패가 쌓여도
  온전한 사진 묶음이 밀려나지 않는다 — 최대 `--keep` + 1벌). `backup-freshness.sh` 는 그런 완료본을 "사진 실패(…, DB 는 완료) · 마지막 사진 포함 완료본 …" 으로 보인다.
  사진 체크섬 줄을 못 쓸 때(`storage-verify.py sums` 실패 — 객체 이름에 줄바꿈 · 역슬래시)도 같다: 종료 6 · `failed_step=sums` ·
  `sha256sums_storage=false`, SHA256SUMS 는 DB 덤프와 요약 두 파일만 담는다(예전엔 여기서 set -e 로 죽어 DB 덤프가 `.partial-*` 에 남았다 — 셋째 판).
  사진 실패가 이어질 때: 최신 완료본이 사진을 받으려 했는데 사진 대조를 통과한 마지막 완료본이 8일을 넘었거나 없으면 `backup-freshness.sh` 가
  DB 완료본이 새것이어도 첫 줄 `STALE 사진 — …`, 종료 1 이다(예전엔 OK · 0 이라 종료 코드로 거는 확인이 몇 주를 놓쳤다). 최신 완료본이 사진 없이
  받은 것이면(지금 도는 주간 작업) 사진은 보지 않는다. 주간 작업의 화면 알림 제목도 사진만 실패면 "aing-check 사진 백업 실패(DB 백업은 완료)",
  그 밖은 "aing-check DB 백업 실패" 다.
  덤프와 내려받기 사이 몇십 초에 사진이 올라오거나 지워져도 6 이 난다(재시도로 풀린다). 출력에는 버킷 이름과 숫자만 나온다.
- `SHA256SUMS` 는 `storage/**` 와 요약 두 파일(`storage-download.json` · `storage-verify.json`)도 담는다 — 복원 훈련의 `shasum -c` 가 사진까지 확인한다.
  `manifest.json` 의 `storage_download` 에 대조 결과(버킷별 개수 · 바이트, `verified`)가 남는다(사진 없이 받았으면 `null`, 사진 부분 실패면 `verified=false`).
  예전 스크립트는 끝에서 `chmod 600 "$WORK"/*` 로 `storage/` 폴더까지 600 으로 만들어 들어갈 수 없었다(보존 삭제도 막힘) — 폴더 700 · 파일 600 으로 고쳤다.
- 2026-12-16 주간 작업 실측: 155표 164,365행, Storage 6버킷 47개 6,174,040바이트(본체 미포함). 버킷: `avatars` · `game-art` · `team-photos`(공개),
  `message-photos` · `team-chat-photos` · `feedback-shots`(비공개).

- 방식: `supabase db dump --linked` 가 Docker 의 `supabase/postgres:17.6.1.x` 이미지 안에서 pg_dump 를 돈다(Docker 데몬 필수).
  Homebrew pg_dump 15 로는 17 서버를 덤프할 수 없다. CLI 의 DB 명령은 하나씩만 돌린다(동시에 돌리면 임시 로그인 역할이 경합해 pooler 가 끊긴다).
- 산출: `roles` · `schema`(public 등) · `platform-schema`(auth·storage DDL, 로컬 훈련용) · `data`(COPY) 의 `.sql.gz`, `prod-counts.json`, `manifest.json`, `SHA256SUMS`,
  (`--download-storage`) `storage/<버킷>/…` · `storage-download.json` · `storage-verify.json`.
  `prod-counts.json` 에는 data 덤프 바로 앞에서 읽은 표별 정확 행 수, Storage 버킷 목록, **cron 일정 전부**(2026-12-18 운영 카탈로그 기준 25개 — 10-30 엔 18개), **vault 비밀 이름**이 있다.
- **개인정보가 들어 있다.** 저장소와 작업 폴더 밖(폴더 700 · 파일 600)에만 둔다. 커밋 금지.
- 실측(03:08 KST): 43초(roles 5 · schema 16 · platform 6 · 행 수 4 · data 12초), data.sql.gz 3.3MB, 87표 89,504행.
- **덤프에 없는 것.** 새 프로젝트로 복원할 때 손으로 다시 해야 한다.
  1. cron 일정: `prod-counts.json` 의 `cron_jobs` 로 `cron.schedule(jobname, schedule, command)` 를 다시 건다.
  2. vault 비밀 `push_send_url` · `push_send_secret` 의 값: 이름만 남는다. 새 프로젝트의 함수 URL 과 비밀로 다시 만든다.
  3. auth.users 트리거 `on_check_auth_user_created`(가입 → profiles 생성): 표준 `schema.sql` 은 auth 스키마를 빼므로 트리거도 빠진다.
     `gzcat platform-schema.sql.gz | grep '^CREATE OR REPLACE TRIGGER "on_check_auth_user_created"'` 를 schema 복원 뒤에 적용한다.
  4. Storage 본체: DB 에는 메타데이터만 있다. `--download-storage` 로 받은 완료본의 `storage/<버킷>/` 을 새 프로젝트 버킷에 다시 올린다
     (버킷 설정은 `docs/ops/supabase-config.toml.proposed` 의 선언과 같다). 10-30 엔 `avatars` 15개 · 263,228바이트, 12-16 엔 6버킷 47개 · 6,174,040바이트.
- 관리 API `GET /v1/projects/{ref}/database/backups`(2026-10-30 03:07 KST 재조회): `backups: []`, `pitr_enabled: false`, `walg_enabled: true`, `physical_backup_data: {}`.
  **조회 가능한 플랫폼 복구본은 여전히 없다**(그 뒤 재조회 안 함 — 유료 플랜의 일일 백업 · PITR 여부는 대표 결정). 주기 · 보관은 위 정책대로이고,
  맥 밖 암호화 사본(외장 디스크 · iCloud · 비공개 클라우드 중 하나)과 RPO 단축은 대표 결정 전이다. 공개 처리방침(`docs/privacy.md`)은
  "주 1회 · 4벌 · 운영자가 관리하는 컴퓨터" 라고 적고 있어, 맥 밖으로 옮기면 그 문장도 바꿔야 한다.

## 4. 복원

새 Supabase 프로젝트로 복원하는 공식 절차(이번 훈련에서는 실행하지 않음):
```sh
gunzip -k roles.sql.gz schema.sql.gz data.sql.gz
psql --single-transaction -v ON_ERROR_STOP=1 -f roles.sql -f schema.sql \
     -c 'SET session_replication_role = replica' -f data.sql --dbname "$NEW_DB_URL"
```
그 뒤 3절의 1–4를 처리하고, 앱의 Supabase URL·키를 바꾼다.

훈련 `scripts/ops/restore-drill.sh [백업 폴더]` 는 로컬 맨 PostgreSQL 17(brew `postgresql@17` 17.11, `127.0.0.1:55445`)에 되살린다.
**매월 1회** 최신 완료본으로 돌린다(3절 정책). 사진 포함 완료본이면 첫 단계(체크섬)가 `storage/**` 까지 확인한다.
순서는 체크섬 → 예약 역할 준비 → roles → platform → schema → auth 트리거 재적용 → 표별 COPY → 확인이다. 끝나면 데이터 폴더를 지운다(개인정보).

| 항목 | 실측(2026-10-30 03:09 KST, 백업 20261029T180804Z) |
|---|---|
| 복원 소요 | **15.3초**(init 2.7 · schema 3.4 · data 7.7), 확인 1.1초. 다른 빌드가 도는 기계라 9–10초인 회차도 있었다 |
| 행 수 | 87표 중 85표 일치. 나머지 둘(`auth.schema_migrations` · `storage.migrations`)은 CLI 가 일부러 덤프에서 뺀 이력 표다 |
| 읽기 RPC | `message_unread_summary` → object, `token_usage_board(이번 달)` → 39행(authenticated + JWT sub) |
| 쓰기 | `send_message` → `ok`, messages 행 수 +1 |
| 실패(로컬 한정) | `pg_cron` · `pg_net` · `supabase_vault` 확장 없음, `supabase_realtime` publication 없음, auth 트리거 1건(재적용으로 해소) |

- Realtime 은 덤프에 없는 플랫폼 서비스다. 그래서 훈련은 `realtime.messages` 와 `realtime.send` 의 같은 모양 셰임을 깐다(배달은 없다). 이 셰임이 없으면 `send_message` 가 실패한다.
- 행 수 비교에서 뜨거운 표(세션·근무·메시지)가 몇 행 어긋나면, 그것은 행 수 조회와 덤프 시작 사이에 들어온 쓰기다.

## 5. 증설 판단 기준 (결정은 사용자)

- **스왑 입출력이 갱신 구간 대부분에서 0 이 아니면 compute 증설 검토가 1순위다.** `--report` 가 절반을 넘으면 그렇게 표시한다.
  이번 기준선에서는 야간 저부하인데도 두 구간 모두 수백 페이지/초였다.
- 증설 전후로 같은 표(스왑 입출력 · iowait · 5xx · PGRST003 · 57014 · 풀대기)를 비교한다. 연결 풀 확대, statement_timeout 확대, 재시작은 측정 없이 하지 않는다(문서 §7).
- 장애 시각의 줄에서 PGRST003/504 와 함께 스왑 입출력과 iowait 가 치솟았는지가 "메모리 압박이 원인" 가설의 판정 근거다. 계측이 돌고 있어야 남는다.

## 6. 표준 시험 환경

운영(PostgreSQL 17.6 · Storage 사진 버킷 여섯 개)과 같은 조건에서 잰 결과만 "운영과 같다" 로 친다. 운영에는 붙지 않는다.

| 무엇을 | 어디서 | 조건 · 주의 |
|---|---|---|
| SQL(마이그레이션 · 함수 · 역할별 계약) | 로컬 **PG17** 재생 하네스(brew `postgresql@17`, `HARNESS_PGBIN=/opt/homebrew/opt/postgresql@17/bin`) | 하네스 기본값이 아직 15 인 것이 있다(`replay-harness-v2/lib.sh` · 탱크 하네스 `lib.sh`) — PGBIN 을 17 로 넘긴다. 15 로 initdb 한 pgdata 는 17 로 못 쓰니 **새 경로**에 만든다(옛 폴더를 지우지 말고, 남이 쓰는 공유 pgdata 를 바꾸지 마라). 12-12 게임 리허설은 PG15 위에서 돌았다 |
| 백업 · 복원 | `scripts/ops/restore-drill.sh`(로컬 PG17 `127.0.0.1:55445`) | 최신 완료본. 매월 1회(3절) |
| Storage · Edge 함수 통합(사진 올리기 · 지우기, 계정 삭제 사진 정리, `storage-purge`) | Docker `supabase start`(storage 켬) — 설정은 `docs/ops/supabase-config.toml.proposed` | Docker 데몬 · **df ≥ 20GB** · **안드로이드 에뮬레이터 끔**(qemu 가 돌면 Docker 가 막힌다). 로컬 `supabase/config.toml` 은 아직 15 · storage 꺼짐이고 다른 세션의 로컬 스택이 기대므로, 바꾸는 것은 그 세션들과 맞춘 뒤(15→17 은 로컬 DB 볼륨을 새로 만든다) |
| 맥 Swift 시험 | `swift test` 를 sandbox-exec 로 바깥 망을 막고 | 렌더 시험이 운영 URL 로 요청을 보낸다 — 막고 돌린다 |
| 백업 · 스냅숏 도구 | `bash scripts/ops/selftest-backup.sh` · `bash scripts/ops/selftest-schema-snapshot.sh [raw 폴더]` | 가짜 supabase · docker · 받아 둔 raw 로만 돈다 |

- 시험 전에 `df -h /System/Volumes/Data` 를 본다(20GB 아래면 빌드 · 시험 · Docker 를 시작하지 않는다).
- 15 와 17 의 결과를 같은 것으로 치지 않는다. 리허설 기록에는 PG 판(`select version()`)을 함께 적는다.

## 7. 운영 스키마 스냅숏 · 운영 적용 규칙

12월부터 운영 변경은 `supabase db query -f` 로 이력 표(`schema_migrations`) 밖에서 들어간다. 그래서 저장소의 마이그레이션 체인만으로는
운영을 다시 만들 수 없고, 함수의 최종 본문은 운영에만 있다. 운영의 모습을 적용 앞뒤로 떠 두고 그 차이를 변경 기록으로 삼는다.

```sh
scripts/ops/schema-snapshot.sh --label before-<카드>    # 적용 전 — 운영 카탈로그를 읽기만 해 ~/aing-check-ops/schema-snapshots/<UTC 시각>-before-<카드>/
scripts/ops/schema-snapshot.sh --label after-<카드>     # 적용 뒤
python3 scripts/ops/schema-snapshot.py diff <앞 폴더> <뒤 폴더>          # + 생김 · - 없어짐 · ~ 바뀜, 같으면 종료 0
python3 scripts/ops/schema-snapshot.py diff <앞 폴더> <뒤 폴더> --body   # 바뀐 함수 본문 · cron 명령의 unified diff 까지
scripts/ops/schema-snapshot.sh --from-raw <out_*.json 폴더>             # 받아 둔 raw 로 다시 가공(운영에 붙지 않음)
```

- 담는 것: `public` · `private` · `ops` 함수의 **전체 본문**(`pg_get_functiondef`) · `md5` · secdef · 실행권(acl), `public`·`storage` 정책,
  anon/authenticated 표 · 칸 권한, 트리거, cron 일정(명령 포함), RLS 켜짐, 역할 설정, 칸 목록. 함수는 `functions/<schema>.<name>.sql`(오버로드는 한 파일),
  `functions.tsv`(서명 · md5 · acl), `functions_all.sql`.
- 운영에는 질의 셋을 하나씩, 잠금 래퍼(`with-db-lock.sh supabase db query --linked --agent=no -o json -f <파일>`)로 보낸다. 질의마다
  첫 줄이 `set transaction read only;` 다. 링크된 ref 가 운영이 아니면 멈춘다.
- 스냅숏은 **공개 저장소에 두지 않는다**(서버 로직 비공개 — `supabase/` 가 gitignore 인 이유. 저장소 안 `--root` 는 스크립트가 거절한다).
  비공개 aing-ops 에 남길 때는 `tools/scan-ids.sh` 를 먼저 돌린다.

**운영 적용 규칙**

1. 적용 **전과 뒤에** 스냅숏을 뜨고 `diff` 를 적용 기록(APPLY-LOG)에 붙인다. diff 가 의도한 변경과 정확히 같아야 끝이다(다른 줄이 있으면 누가 같이 바꿨거나 적용이 샜다).
2. 함수를 바꿀 때는 **전체 `CREATE OR REPLACE` 본문**을 쓴다. `pg_get_functiondef → replace(앵커) → execute` 로 본문 일부를 바꿔치기하지 않는다 —
   앵커가 어긋나면 멈추기는 하지만, 저장소에는 최종 본문이 남지 않는다. 예외: 한 줄을 여러 함수에 똑같이 넣을 때(게임 스위치 같은)만 쓰고,
   그 결과 본문은 적용 뒤 스냅숏으로 남긴다.
3. 바꾸는 함수마다 **옛 본문 md5 를 전제 조건**으로 건다. 스냅숏의 md5 는 `md5(pg_get_functiondef(oid))` 와 같은 값이다(`functions.tsv` 다섯째 칸):

   ```sql
   do $$
   begin
     if md5(pg_get_functiondef('public.send_message(uuid,text)'::regprocedure)) <> '<앞 스냅숏 functions.tsv 의 md5>' then
       raise exception '[apply <카드>] public.send_message 본문이 스냅숏과 다르다 — 누가 먼저 바꿨다. 멈춘다';
     end if;
   end $$;
   create or replace function public.send_message(...)  -- 전체 본문
   ```

4. 새 함수 · 실행권은 diff 의 `+ 함수` · `~ 함수 … acl` 줄로 확인한다(Supabase 는 새 함수의 EXECUTE 를 anon/PUBLIC 에 자동으로 준다 — docs/release.md 1-3).
5. 체인 밖 적용분을 마이그레이션 파일로 메꾸는 일(`supabase migration repair --status applied`)은 운영 쓰기이므로 카드로 묻고, repair 를 먼저 한다
   (파일이 먼저 `supabase/migrations` 에 들어가면 `db push` · `migration up --include-all` 이 운영에 다시 적용하려 든다).
