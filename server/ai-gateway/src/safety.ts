/**
 * 위험 문구 감지 (FR-AI-07). 응급으로 보일 수 있는 기록이 있으면 앱이 결과 위에
 * "즉시 동물병원에 문의하세요" 고정 안내를 띄운다. AI의 판단으로 대신하지 않는다.
 */
const EMERGENCY_PATTERNS: RegExp[] = [
  /경련|발작|간질/,
  /호흡\s*곤란|숨을?\s*(못|헐떡)|숨쉬기\s*힘/,
  /혈변|피\s*(를|가)?\s*(토|섞|나)|토혈|혈뇨/,
  /이물|삼켰|먹어\s*버렸|중독|초콜릿|자일리톨|포도|양파|부동액|살충제|쥐약/,
  /의식\s*(없|잃)|쓰러|축\s*늘어|반응\s*(없|이 없)/,
  /배가?\s*(부풀|빵빵)|헛구역질/,
  /소변을?\s*(못|안)\s*(봄|본다|봐|보)/,
  /\b(seizure|convulsion|can'?t breathe|difficulty breathing|bloody (stool|vomit)|collapsed|unresponsive|poison|swallowed|chocolate|xylitol|bloat)\b/i,
];

export function hasEmergencySigns(texts: string[]): boolean {
  return texts.some((t) => EMERGENCY_PATTERNS.some((p) => p.test(t)));
}

/** 출력에 용량 지시나 확정 진단 표현이 있으면 안전 안내를 함께 띄운다(출력은 바꾸지 않고 표시만 강화). */
const OUTPUT_FLAGS: RegExp[] = [
  /\d+(\.\d+)?\s*(mg|ml|㎎|㎖)\s*\/\s*kg/i,
  /(용량|투약량)을?\s*(늘리|줄이|바꾸)/,
  /(으로|로)\s*진단(됩니다|합니다|할 수 있습니다)/,
  /\b(increase|decrease|double) the dose\b/i,
  /\byou (should|must) give\b.*\b(mg|ml)\b/i,
];

export function outputNeedsNotice(text: string): boolean {
  return OUTPUT_FLAGS.some((p) => p.test(text));
}
