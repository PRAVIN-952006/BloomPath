import type { Firestore } from "firebase-admin/firestore";

export type QuotaType = "generation" | "adaptation";

export interface QuotaDeps {
  db: Firestore;
  /** Pass the values from readConfig().dailyQuota. */
  limits: Record<QuotaType, number>;
  now?: () => Date;
}

export interface QuotaReceipt {
  uid: string;
  type: QuotaType;
  date: string;
  logId: string;
}

export class QuotaExceededError extends Error {
  constructor(readonly type: QuotaType) {
    super(`Daily ${type} limit reached.`);
    this.name = "QuotaExceededError";
  }
}

export class ProfileMissingError extends Error {
  constructor() {
    super("User profile not found.");
    this.name = "ProfileMissingError";
  }
}

const FIELDS = {
  generation: "dailyGenerationsCount",
  adaptation: "dailyAdaptationsCount",
} as const;

export async function checkAndConsumeQuota(
  uid: string,
  type: QuotaType,
  { db, limits, now = () => new Date() }: QuotaDeps,
): Promise<QuotaReceipt> {
  const userRef = db.collection("users").doc(uid);
  const logRef = db.collection("usage_logs").doc();

  return db.runTransaction(async (tx) => {
    const snapshot = await tx.get(userRef);
    const user = snapshot.data();
    if (!user) throw new ProfileMissingError();

    const time = now();
    const date = time.toISOString().slice(0, 10);
    const sameDay = user.lastQuotaResetDate === date;
    const counts = {
      dailyGenerationsCount: sameDay ? Number(user.dailyGenerationsCount ?? 0) : 0,
      dailyAdaptationsCount: sameDay ? Number(user.dailyAdaptationsCount ?? 0) : 0,
    };
    const field = FIELDS[type];
    if (counts[field] >= limits[type]) throw new QuotaExceededError(type);
    counts[field] += 1;

    tx.update(userRef, { ...counts, lastQuotaResetDate: date });
    tx.set(logRef, { uid, type, quotaDate: date, status: "consumed", createdAt: time });
    return { uid, type, date, logId: logRef.id };
  });
}

/** Call after an upstream failure. Safe to call twice for one receipt. */
export async function refundQuota(receipt: QuotaReceipt, { db }: Pick<QuotaDeps, "db">): Promise<void> {
  const userRef = db.collection("users").doc(receipt.uid);
  const logRef = db.collection("usage_logs").doc(receipt.logId);

  await db.runTransaction(async (tx) => {
    const log = (await tx.get(logRef)).data();
    const user = (await tx.get(userRef)).data();
    if (log?.status !== "consumed") return;

    const field = FIELDS[receipt.type];
    // Never touch a newer day's counter.
    if (user && user.lastQuotaResetDate === receipt.date) {
      tx.update(userRef, { [field]: Math.max(0, Number(user[field] ?? 0) - 1) });
    }
    tx.update(logRef, { status: "refunded" });
  });
}
