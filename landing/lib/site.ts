// lib/site.ts — 배포 주소(메타·robots·sitemap 이 함께 쓴다).
// NEXT_PUBLIC_SITE_URL(배포 도메인)을 먼저, 없으면 Vercel 이 주는 프로덕션 도메인, 그것도 없으면 로컬.
// metadataBase 를 직접 주면 Next 가 VERCEL_PROJECT_PRODUCTION_URL 로 바꿔 주지 않으므로 여기서 같은 폴백을 건다
// (환경 변수 없이 배포해도 og:image·twitter:image 가 localhost 를 가리키지 않게).
const vercel = process.env.VERCEL_PROJECT_PRODUCTION_URL;

export const SITE_URL: string =
  process.env.NEXT_PUBLIC_SITE_URL || (vercel ? `https://${vercel}` : "http://localhost:3000");

/**
 * 지금 나간 폰 앱(아이폰 1.0.25·안드로이드 판 14)이 '초대 링크'로 받아 주는 주소. 홈페이지 주소(SITE_URL)는 2026-12-17 부터
 * aing-check.com 이지만, 앱은 아직 옛 주소만 알아 /g 페이지가 앱에 넘기는 주소(스마트 배너 app-argument · 안드로이드 intent)는
 * 이 주소로 둔다. 두 폰 앱이 새 주소를 받는 판으로 바뀌고 서버 invite_link_base 를 옮긴 뒤에 바꾼다(.scratch/domain-1217/HANDOFF).
 */
export const APP_LINK_HOST = "aing-check.vercel.app";

export const SITE_NAME = "아잉체크";

/** 공유 카드 그림(app/opengraph-image.png 1200×630 과 같은 파일) — 하위 페이지가 openGraph 를 덮어써도 그림을 잃지 않게 함께 쓴다. */
export const OG_IMAGE = { url: "/opengraph-image.png", width: 1200, height: 630, alt: "보랏빛 오로라 위 왼쪽에 '메뉴바에서 바로 켜는 근무 타이머'와 brew 설치 명령, 오른쪽에 유리 팝오버(근무 중 03:45 · 아잉 작업실 5명 근무중 목록), 그 왼쪽 아래에서 아잉이 '오늘도 화이팅!' 하는 아잉체크 첫 화면." } as const; // app/opengraph-image.alt.txt 와 같은 문장(docs/v3/brief.md §8 — v3 히어로 재촬영 2026-10-22 · v3.1 내비 시계 삭제 뒤 재촬영 · 2026-12-12 맥 0.4.5 홈으로 재촬영)
