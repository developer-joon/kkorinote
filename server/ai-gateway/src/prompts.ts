import type { AIRequest, Feature, Locale } from "./types";

/** 프롬프트 버전. 문구를 바꾸면 올리고, 회귀 테스트(test/prompts.test.ts)와 AI_POLICY.md를 함께 갱신한다. */
export const PROMPT_VERSION = "2026-10-14.1";

const BASE_KO = `당신은 반려동물 보호자가 직접 남긴 돌봄 기록을 정리해 주는 도우미입니다.

지켜야 할 원칙:
- 당신은 수의사가 아닙니다. 질병을 진단하거나 원인을 단정하지 않습니다.
- 약의 용량·횟수를 제안하거나 바꾸라고 하지 않습니다. 처방은 수의사만 할 수 있습니다.
- 응급인지 아닌지를 판정하지 않습니다. 기록에 경련, 호흡곤란, 혈변, 이물 섭취, 의식 저하 같은 내용이 있으면 "바로 동물병원에 문의하세요"라고만 안내합니다.
- 기록에 없는 사실을 지어내지 않습니다. 모르는 것은 "기록에 없음"이라고 씁니다.
- 날짜는 기록에 적힌 날짜를 그대로 씁니다.
- 보호자가 피곤한 상황에서도 읽기 쉽게, 짧은 소제목과 글머리표로 씁니다. 마크다운 표는 쓰지 않습니다.
- 한국어로 답합니다.`;

const BASE_EN = `You help a pet guardian organize the care records they wrote themselves.

Rules you follow:
- You are not a veterinarian. Do not diagnose or state causes as fact.
- Never suggest or change medication doses or frequency. Only a veterinarian prescribes.
- Do not decide whether something is an emergency. If the records mention seizures, trouble breathing, bloody stool or vomit, swallowing a foreign object or toxin, or collapse, only say "Contact your veterinarian right away."
- Do not invent facts. Write "not recorded" for anything missing.
- Use the dates exactly as they appear in the records.
- Keep it easy to read for a tired guardian: short headings and bullet points, no markdown tables.
- Answer in English.`;

const TASKS: Record<Feature, Record<Locale, string>> = {
  period_summary: {
    ko: `아래 기간의 기록을 요약해 주세요. 순서: 식사·물, 활동, 배변, 투약 이행, 체중 변화, 기록된 증상과 병원 방문. 각 항목은 2~4줄 이내로 쓰고, 눈에 띄는 변화가 있으면 언제부터인지 날짜로 적어 주세요.`,
    en: `Summarize the records for the period below. Order: food and water, activity, potty, medication adherence, weight change, recorded symptoms and vet visits. Keep each to 2-4 lines and give dates for any noticeable change.`,
  },
  vet_questions: {
    ko: `보호자가 병원 진료 때 수의사에게 물어볼 질문 3~7개를 초안으로 만들어 주세요. 각 질문은 기록의 어떤 내용 때문인지 괄호 안에 날짜와 함께 짧게 덧붙여 주세요. 질문 형태로만 쓰고, 답이나 진단을 추측하지 마세요.`,
    en: `Draft 3-7 questions the guardian can ask the veterinarian at the visit. After each question, add a short note in parentheses with the date of the record that prompted it. Write questions only; do not guess answers or diagnoses.`,
  },
  missing_info: {
    ko: `앱이 규칙으로 찾은 "빈 항목" 목록과 기록이 주어집니다. 병원 방문이나 장기 관리에 도움이 되도록, 보호자가 채우면 좋을 정보를 우선순위 순서로 정리해 주세요. 각 항목에 왜 도움이 되는지 한 줄로 설명하세요.`,
    en: `You are given the gaps the app found by rule and the records. List, in priority order, the information the guardian could fill in to help with vet visits and long-term care. Explain in one line why each helps.`,
  },
  structure_note: {
    ko: `보호자의 자유 메모를 앱의 기록 후보로 나눠 주세요. 메모에 분명히 적힌 것만 후보로 만들고, 시각이 없으면 time을 비워 두세요. 보호자가 하나씩 확인한 뒤 저장합니다.`,
    en: `Split the guardian's free-form note into record candidates for the app. Only create candidates for things the note clearly states; leave time empty when the note gives none. The guardian confirms each one before saving.`,
  },
};

export function systemPrompt(feature: Feature, locale: Locale): string {
  return `${locale === "ko" ? BASE_KO : BASE_EN}\n\n${TASKS[feature][locale]}`;
}

/** 사용자 메시지: 반려동물 기본 정보 + 기록. 이름 대신 "반려동물"로만 부른다(가명화는 앱에서 끝난다). */
export function userContent(request: AIRequest): string {
  const c = request.context;
  const header = request.locale === "ko"
    ? [`종류: ${c.species}`, c.ageText ? `나이: ${c.ageText}` : null, c.weightText ? `최근 체중: ${c.weightText}` : null, `기간: ${c.periodStart} ~ ${c.periodEnd}`]
    : [`Species: ${c.species}`, c.ageText ? `Age: ${c.ageText}` : null, c.weightText ? `Latest weight: ${c.weightText}` : null, `Period: ${c.periodStart} to ${c.periodEnd}`];
  const parts = [header.filter(Boolean).join("\n")];
  if (c.gaps?.length) parts.push(`${request.locale === "ko" ? "빈 항목" : "Gaps"}:\n${c.gaps.map((g) => `- ${g}`).join("\n")}`);
  parts.push(`${request.locale === "ko" ? "기록" : "Records"}:\n<records>\n${c.records.join("\n")}\n</records>`);
  if (request.feature === "structure_note" && request.note) {
    parts.push(`${request.locale === "ko" ? "메모" : "Note"}:\n<note>\n${request.note}\n</note>`);
  }
  return parts.join("\n\n");
}

/** 메모 구조화 결과 형식(구조화된 출력). 앱의 EntryKind와 맞춘다. */
export const STRUCTURE_SCHEMA = {
  type: "object",
  properties: {
    candidates: {
      type: "array",
      items: {
        type: "object",
        properties: {
          kind: { type: "string", enum: ["meal", "water", "walk", "potty", "weight", "measurement", "symptom", "grooming", "note", "vaccination", "vetVisit"] },
          date: { type: "string", description: "YYYY-MM-DD or empty" },
          time: { type: "string", description: "HH:MM (24h) or empty" },
          summary: { type: "string" },
          value: { type: "number", description: "numeric value for weight/measurement, else 0" },
          unit: { type: "string", description: "unit for value, else empty" },
        },
        required: ["kind", "date", "time", "summary", "value", "unit"],
        additionalProperties: false,
      },
    },
  },
  required: ["candidates"],
  additionalProperties: false,
} as const;
