# 아잉체크 랜딩

아잉체크(aing-check) 공개 랜딩페이지. Next.js 16 App Router + TypeScript + Tailwind 4. 배포는 Vercel(루트 디렉터리 `landing/`), 운영 주소 https://aing-check.com(2026-12-17 부터 · 옛 주소 https://aing-check.vercel.app 은 새 주소로 넘긴다 — 앱 열기 파일·초대 링크 /g 는 옛 주소에서 그대로).

## 실행

```bash
npm install
npm run dev        # http://localhost:3000
npm run build      # prebuild 로 글꼴 서브셋 누락 글자 검사(check-glyphs)
npm run typecheck && npm run lint
```

## 문서(정본)

- `docs/v3/brief.md` — 지금 판(v3) 문구·구성 정본. 셋이 어긋나면 이 문서가 이긴다.
- `docs/v3/glass-api.md` — 유리 컴포넌트 API · `docs/v3/seo.md` — 검색 설정 메모 · `docs/v3/verify.md` — v3 검증 기록.
- `docs/v2/SPEC.md`, `docs/v2/PLAN.md`, `docs/v2/DECISIONS.md` — 지난 판(v2) 설계 기록. 문구 출처·렌더 이름·alt 같은 사실을 찾을 때만 본다.
- `docs/content-brief.md`, `docs/asset-manifest.md` — 사실 출처와 소재 실측.
- `docs/SPEC.md`, `docs/PLAN.md`, `docs/DECISIONS.md`, `docs/requests/` — 거부된 v1 기록(정본 아님).

## 에셋·글꼴

소재 원본은 저장소 밖 홍보 소재 폴더(aing-check-promo)에 있다. `public/assets/`·`public/fonts/`·`data/generated/` 는 스크립트 출력이며 커밋 대상이다.

```bash
npm run assets     # scripts/build-assets.mjs — 렌더 webp, 캐릭터 알파 영상(webm/mov), JSON 메타
npm run subset     # scripts/subset-fonts.mjs — 소스 글자로 Pretendard 500·600 서브셋 + 300 숫자 전용 서브셋
```

## 다운로드 경로

- `/api/download` → GitHub 최신 릴리스의 `aing-check.dmg` 로 302 (`?file=zip` 은 zip). 폴백 상수는 `data/fixtures.ts` 의 `RELEASE_FALLBACK`.
- `/api/release` → 최신 릴리스 JSON(1시간 ISR).

환경 변수(선택): `NEXT_PUBLIC_SITE_URL`(배포 도메인), `GITHUB_TOKEN`(API 한도).
