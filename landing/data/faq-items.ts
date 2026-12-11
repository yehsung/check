// FAQ 5문항(docs/v3/brief.md §8 '자주 묻는 질문' — 글자 그대로, 순서대로. components/faq/faq.test.ts 가 §8 과 글자까지 맞춰 본다).
// 화면(<details>)과 FAQPage JSON-LD 가 이 한 곳에서 읽는다. import 0(node --test 가 그대로 읽는다).
// 센터 문항은 싣지 않는다. 문장을 바꾸려면 brief §8 부터 고친다.

export type FaqItem = { readonly q: string; readonly a: string };

export const FAQ_ITEMS: readonly FaqItem[] = [
  {
    q: "정말 무료로 쓸 수 있나요?",
    a: "네, 무료예요. 앱 안의 루비는 일하거나 게임하면서 모으는 재화라 돈으로 사거나 바꿀 수 없어요.",
  },
  {
    q: "어떤 기기와 OS에서 쓸 수 있나요?",
    a: "macOS 14 이상 맥이면 Apple Silicon·Intel 모두 돼요. 아이폰은 iOS 18 이상, 안드로이드는 8.0 이상이에요. 맥과 휴대폰 앱에서 근무를 시작·종료할 수 있고, 휴대폰에선 그룹 현황·메시지·할 일·게임도 이용해요. 아이폰 앱은 App Store에서 받을 수 있어요. 안드로이드 앱은 Play 스토어에서 받을 수 있어요.",
  },
  {
    q: "그룹에는 어떻게 들어가나요?",
    a: "그룹 사람에게 초대 링크나 코드를 받아 앱에서 넣으면 돼요. 공개 그룹은 앱에서 찾아 들어갈 수도 있어요. 그룹이 없어도 혼자 쓸 수 있고, 구글·애플로 가입했다면 직접 그룹을 만들 수도 있어요.",
  },
  {
    q: "화면이나 키 입력도 기록하나요?",
    a: "아니요. 스크린샷·키 입력·마우스 움직임·앱 사용 기록을 모으지 않고, 화면 기록·손쉬운 사용 권한도 요청하지 않아요. 근무 중에만 마지막 입력(키·클릭·스크롤) 시각 하나만 보내요.",
  },
  {
    q: "내가 일한 시간은 누가 볼 수 있나요?",
    a: "근무 기록은 같은 그룹 사람에게만 보이고, 그룹마다 내 근무 보이기를 끌 수 있어요. 그룹 밖 사람에게는 별명과 캐릭터만 보이고, 전체 순위에는 내가 켰을 때만 들어가요.",
  },
];

/** 문항 n(1부터)의 앵커 id — #faq-1 … #faq-5. */
export const faqId = (n: number): string => `faq-${n}`;

/** FAQPage 구조화 데이터(schema.org). 질문·답은 화면 문장과 같은 출처. */
export function faqJsonLd(items: readonly FaqItem[] = FAQ_ITEMS) {
  return {
    "@context": "https://schema.org",
    "@type": "FAQPage",
    mainEntity: items.map((it) => ({
      "@type": "Question",
      name: it.q,
      acceptedAnswer: { "@type": "Answer", text: it.a },
    })),
  };
}
