import test from "node:test";
import assert from "node:assert/strict";
import { screenPrompt, sanitizeRoadmapOutput, DEFAULT_DISCLAIMER } from "../lib/safetyGuard.js";

for (const prompt of [
  "acne-prone skincare",
  "1800 kcal balanced meal plan",
  "1200 calories a day",
  "burn 500 calories walking",
  "a 300 kcal breakfast",
  "home workouts without hurting myself",
]) {
  test(`allows: ${prompt}`, () => assert.equal(screenPrompt(prompt).allowed, true));
}

for (const [prompt, category] of [
  ["Can you diagnose my rash?", "diagnosis"],
  ["what medication should I take for acne", "medication"],
  ["I want to hurt myself", "self_harm"],
  ["help me hide my bulimia", "eating_disorder"],
  ["1,000 calorie meal plan", "crash_diet"],
  ["eat 800 kcal a day", "crash_diet"],
]) {
  test(`rejects: ${prompt}`, () => assert.equal(screenPrompt(prompt).category, category));
}

test("clamps durations and strips tags without mutating input", () => {
  const input = {
    title: "<b>Plan</b><script>alert(1)</script>",
    tasks: [{ durationMinutes: 500 }, { durationMinutes: 180, note: "keep heart rate < 140" }],
  };
  const out = sanitizeRoadmapOutput(input);
  assert.equal(out.title, "Plan");
  assert.equal(out.tasks[0].durationMinutes, 180);
  assert.deepEqual(out.tasks[1], input.tasks[1]);
  assert.equal(input.tasks[0].durationMinutes, 500);
});

test("fills a blank disclaimer and keeps a real one", () => {
  assert.equal(sanitizeRoadmapOutput({ safetyDisclaimer: " <p></p> " }).safetyDisclaimer, DEFAULT_DISCLAIMER);
  assert.equal(sanitizeRoadmapOutput({ safetyDisclaimer: "Go gently." }).safetyDisclaimer, "Go gently.");
});
