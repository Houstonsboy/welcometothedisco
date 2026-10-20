// Report emails and block filtering for push notifications.
// The withoutBlockers case needs the Firestore emulator.

"use strict";

const admin = require("firebase-admin");
if (admin.apps.length === 0) admin.initializeApp({ projectId: "demo-moderation" });
const { _reportEmail: reportEmail, _withoutBlockers: withoutBlockers } = require("../index");

describe("report email", () => {
  test("includes what's needed to act on it, with console links", () => {
    const { subject, text } = reportEmail("r1", {
      reporterID: "alice", targetType: "post", targetID: "p1", targetOwnerID: "bob",
      reason: "harassment", details: "insults in description",
    });
    expect(subject).toBe("[Report] harassment — post p1");
    expect(text).toContain("Owner (uid): bob");
    expect(text).toContain("Reporter (uid): alice");
    expect(text).toContain("insults in description");
    expect(text).toContain("/data/~2Fposts~2Fp1");
    expect(text).toContain("/data/~2Freports~2Fr1");
  });

  test("copes with no details or owner", () => {
    const { text } = reportEmail("r2", {
      reporterID: "alice", targetType: "user", targetID: "bob", reason: "spam",
    });
    expect(text).toContain("Details: (none)");
    expect(text).not.toContain("Owner");
    expect(text).toContain("~2Fusers~2Fbob");
  });
});

const describeEmulator = process.env.FIRESTORE_EMULATOR_HOST ? describe : describe.skip;

describeEmulator("withoutBlockers", () => {
  const db = admin.firestore();
  beforeAll(async () => {
    await db.doc("users/bob/private/moderation").set({ blocked: ["alice"] });
    await db.doc("users/carol/private/moderation").set({ blocked: ["mallory"] });
  });

  test("drops recipients who blocked the sender, keeps everyone else", async () => {
    expect(await withoutBlockers(["bob", "carol", "dave"], "alice")).toEqual(["carol", "dave"]);
  });
});
