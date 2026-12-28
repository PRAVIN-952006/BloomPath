import test from "node:test";
import assert from "node:assert/strict";
import { checkAndConsumeQuota, refundQuota, QuotaExceededError, ProfileMissingError } from "../lib/rateLimiter.js";

// In-memory fake: transactions run one at a time. It does not test Firestore's retry behavior.
function fakeDb(user) {
  const docs = new Map(user ? [["users/u1", { ...user }]] : []);
  let nextId = 0;
  let queue = Promise.resolve();
  const tx = {
    get: async (ref) => ({ data: () => docs.get(ref.path) && { ...docs.get(ref.path) } }),
    set: (ref, data) => docs.set(ref.path, data),
    update: (ref, data) => docs.set(ref.path, { ...docs.get(ref.path), ...data }),
  };
  return {
    docs,
    collection: (name) => ({ doc: (id = `log${++nextId}`) => ({ id, path: `${name}/${id}` }) }),
    runTransaction: (fn) => {
      const run = queue.then(() => fn(tx));
      queue = run.catch(() => {});
      return run;
    },
  };
}

const limits = { generation: 5, adaptation: 15 };
const now = () => new Date("2026-12-28T10:00:00Z");
const today = (g = 0, a = 0) => ({ dailyGenerationsCount: g, dailyAdaptationsCount: a, lastQuotaResetDate: "2026-12-28" });
const setup = (user) => {
  const db = fakeDb(user);
  return { db, deps: { db, limits, now }, user: () => db.docs.get("users/u1") };
};

test("consumes a slot and logs it", async () => {
  const s = setup(today());
  const receipt = await checkAndConsumeQuota("u1", "generation", s.deps);
  assert.equal(s.user().dailyGenerationsCount, 1);
  assert.equal(s.db.docs.get(`usage_logs/${receipt.logId}`).status, "consumed");
});

test("enforces both limits", async () => {
  const s = setup(today(5, 15));
  await assert.rejects(checkAndConsumeQuota("u1", "generation", s.deps), QuotaExceededError);
  await assert.rejects(checkAndConsumeQuota("u1", "adaptation", s.deps), QuotaExceededError);
});

test("resets both counters on a new UTC day", async () => {
  const s = setup({ ...today(5, 15), lastQuotaResetDate: "2026-12-27" });
  await checkAndConsumeQuota("u1", "generation", s.deps);
  assert.deepEqual(s.user(), today(1, 0));
});

test("concurrent requests cannot take more than the last slot", async () => {
  const s = setup(today(4));
  const results = await Promise.allSettled([1, 2].map(() => checkAndConsumeQuota("u1", "generation", s.deps)));
  assert.equal(results.filter((r) => r.status === "fulfilled").length, 1);
});

test("refunds only once", async () => {
  const s = setup(today(2));
  const receipt = await checkAndConsumeQuota("u1", "generation", s.deps);
  await refundQuota(receipt, s.deps);
  await refundQuota(receipt, s.deps);
  assert.equal(s.user().dailyGenerationsCount, 2);
});

test("does not refund into a new day", async () => {
  const s = setup(today());
  const receipt = await checkAndConsumeQuota("u1", "adaptation", s.deps);
  Object.assign(s.user(), today(0, 3), { lastQuotaResetDate: "2026-12-29" });
  await refundQuota(receipt, s.deps);
  assert.equal(s.user().dailyAdaptationsCount, 3);
});

test("rejects a missing profile", async () => {
  await assert.rejects(checkAndConsumeQuota("u1", "generation", setup().deps), ProfileMissingError);
});
