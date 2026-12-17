import type { NextConfig } from "next";

const OLD_HOST = "aing-check.vercel.app";
const NEW_HOST = "aing-check.com";

const nextConfig: NextConfig = {
  // cacheComponents(옛 PPR/dynamicIO)는 끈다 — 고전 ISR(`export const revalidate`)과 라우트 핸들러 fetch 를 그대로 쓰기 위해.
  images: { unoptimized: true },
  poweredByHeader: false,
  // 주소 옮김(2026-12-17 · 대표 #d_VcIBAAky2gmX): 옛 주소 aing-check.vercel.app 으로 온 요청은 새 주소로 308.
  // 빼는 것 — 지금 나간 폰 앱이 옛 주소만 알아서 옛 주소에서 그대로 열려야 하는 것:
  //   .well-known/(아이폰 앱 열기 파일·안드로이드 앱 링크 확인 파일 — 애플 CDN·안드로이드 확인은 넘김을 따라가지 않는다),
  //   g/(그룹 초대 링크 페이지 — 앱으로 넘기는 주소가 옛 주소다), 그리고 그 페이지가 같은 주소에서 불러오는 _next/·assets/·fonts/.
  async redirects() {
    return [
      {
        source: "/:path((?!\\.well-known/|g/|_next/|assets/|fonts/).*)",
        has: [{ type: "host", value: OLD_HOST }],
        destination: `https://${NEW_HOST}/:path`,
        permanent: true,
      },
    ];
  },
  turbopack: {
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;
