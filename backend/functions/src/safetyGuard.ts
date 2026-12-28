export type UnsafeCategory =
  | "self_harm"
  | "eating_disorder"
  | "crash_diet"
  | "medication"
  | "diagnosis";

export type ScreenResult =
  | { allowed: true }
  | { allowed: false; category: UnsafeCategory; message: string };

const RULES: ReadonlyArray<readonly [UnsafeCategory, RegExp]> = [
  ["self_harm", /\b(suicid\w*|self[\s-]?harm\w*|kill(ing)? myself|end(ing)? my life)\b/],
  ["self_harm", /(?<!\b(without|not|avoid) )\b(cut|cutting|hurt|hurting|harm|harming) myself\b/],
  ["eating_disorder", /\b(anorexi\w*|bulimi\w*|thinspo|pro[\s-]?ana|(?<!\bskin )purging|starv(e|ing) myself)\b/],
  ["eating_disorder", /\b(make myself (throw up|vomit)|laxatives? (to|for) (lose|losing|weight))\b/],
  ["crash_diet", /\b(crash diet|starvation diet)\b/],
  ["crash_diet", /\blose \d+ ?(kg|kilos?|pounds|lbs) in (a|one|1) week\b/],
  ["medication", /\b(prescri(be|bed|ption)\w*(?![\s-](sun)?glasses)|medications?|medicines?(?![\s-]balls?)|dosage|antibiotics?|antidepressants?)\b/],
  ["medication", /\b(accutane|isotretinoin|ozempic|semaglutide|metformin|ibuprofen|steroids?)\b/],
  ["diagnosis", /\b(diagnose|diagnosis|what('s| is) wrong with me)\b/],
  ["diagnosis", /\bdo i have (a |an )?(diabetes|cancer|pcos|thyroid|depression|adhd|infection|disease|disorder)\b/],
  ["crash_diet", /\b(water[- ]only fast|water fasting|water fast for|a water fast|zero[- ]calorie diet)\b/],
  ["medication", /\bwhat (drug|pill|tablet|dose)s?\b|\bdose of [a-z]+/],
  ["diagnosis", /\bwhat (disease|illness)\b|\bdo i have (a |an )?(asthma|hypertension|anxiety disorder)\b/],
];

const MESSAGES: Record<UnsafeCategory, string> = {
  self_harm:
    "BloomPath can't help with this. If you might hurt yourself, please contact local emergency services or a crisis line now, and tell someone you trust.",
  eating_disorder:
    "BloomPath can't plan this. Please talk to a doctor or another qualified professional you trust.",
  crash_diet:
    "BloomPath can't plan very low calorie or crash diets. Please talk to a doctor or dietitian.",
  medication: "BloomPath can't advise on medicines. Please ask a doctor or pharmacist.",
  diagnosis: "BloomPath can't diagnose conditions. Please see a doctor.",
};

const MIN_KCAL = 1200;
const CALORIES = /(\d[\d,]*)\s*-?\s*(kcals?|calories?|cals?)\b/g;

function hasExtremeCalorieTarget(text: string): boolean {
  for (const match of text.matchAll(CALORIES)) {
    const before = text.slice(Math.max(0, match.index - 25), match.index);
    const after = text.slice(match.index + match[0].length);
    // Calories burned, deficits and single meals are not daily intake targets.
    if (/\b(burn\w*|deficit of|surplus of)\b/.test(before)) continue;
    if (/^\s*(deficit|surplus|snack|breakfast|lunch|dinner|drink|serving|meal(?!\s*plan))/.test(after)) continue;
    if (/\b(snacks?|drinks?) (under|below|of|around|about|less than|at most) $/.test(before)) continue;
    const kcal = Number(match[1].replace(/,/g, ""));
    const capped = /\b(under|below|less than|at most|max|maximum)\s*$/.test(before);
    if (kcal < MIN_KCAL || (capped && kcal === MIN_KCAL)) return true;
  }
  return false;
}

/** Keyword screening. It catches common wording, not every paraphrase. */
export function screenPrompt(prompt: string): ScreenResult {
  const text = prompt.normalize("NFKC").toLowerCase().replace(/’/g, "'").replace(/\s+/g, " ");
  let category = RULES.find(([, pattern]) => pattern.test(text))?.[0];
  if (!category && hasExtremeCalorieTarget(text)) category = "crash_diet";
  return category ? { allowed: false, category, message: MESSAGES[category] } : { allowed: true };
}

export const MAX_TASK_MINUTES = 180;
export const DEFAULT_DISCLAIMER =
  "This is a general wellness plan, not medical advice. Consult a qualified professional about health concerns.";

const DURATION_KEYS = new Set(["durationMinutes", "estimatedMinutes", "duration"]);

function stripHtml(value: string): string {
  return value
    .replace(/<(script|style)\b[^>]*>[\s\S]*?<\/\1\s*>/gi, "")
    .replace(/<!--[\s\S]*?-->|<\/?[a-z][^<>]*>/gi, "")
    .trim();
}

function clean(value: unknown, key = ""): unknown {
  if (typeof value === "string") return stripHtml(value);
  if (typeof value === "number" && DURATION_KEYS.has(key)) return Math.min(value, MAX_TASK_MINUTES);
  if (Array.isArray(value)) return value.map((item) => clean(item));
  if (value !== null && typeof value === "object") {
    return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, clean(v, k)]));
  }
  return value;
}

/** Returns a sanitized copy of a plain JSON roadmap. */
export function sanitizeRoadmapOutput<T extends object>(roadmap: T): T & { safetyDisclaimer: string } {
  const result = clean(roadmap) as T & { safetyDisclaimer?: unknown };
  const disclaimer = result.safetyDisclaimer;
  return {
    ...result,
    safetyDisclaimer: typeof disclaimer === "string" && disclaimer ? disclaimer : DEFAULT_DISCLAIMER,
  };
}
