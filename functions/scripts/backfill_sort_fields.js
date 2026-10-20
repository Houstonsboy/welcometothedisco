/**
 * One-off backfill so paginated queries don't silently drop documents.
 *
 * The app now loads versus, polls and posts newest-first, a page at a time
 * (orderBy + limit). Firestore leaves a document OUT of an orderBy query when
 * it lacks the ordered field, so every doc must have it:
 *
 *   versus  `timestamp`    (older docs migrated by migrate_versus.js only have
 *                           `createdAt`; album docs are read as createdAt ?? timestamp)
 *   polls   `timestamp`    (falls back to `created_at`)
 *   posts   `Created_at` and `modified_at` (each falls back to the other)
 *
 * A missing value is copied from the fallback field, else from the document's
 * own creation time. Existing values are never changed. Safe to re-run.
 *
 * Run BEFORE releasing the app build that paginates, and deploy the indexes
 * (firebase deploy --only firestore:indexes) at the same time.
 *
 * DEFAULT = DRY RUN (prints what would change). Pass --commit to write.
 *
 * Usage:
 *   GOOGLE_APPLICATION_CREDENTIALS=~/keys/jukebox-admin.json \
 *     node functions/scripts/backfill_sort_fields.js [--commit]
 */

"use strict";

const admin = require("firebase-admin");

const PROJECT_ID = "jukebox-996de";
const COMMIT = process.argv.slice(2).includes("--commit");

if (!process.env.GOOGLE_APPLICATION_CREDENTIALS) {
  console.error(
    "ERROR: GOOGLE_APPLICATION_CREDENTIALS is not set.\n" +
    "Usage: GOOGLE_APPLICATION_CREDENTIALS=/path/to/key.json node backfill_sort_fields.js [--commit]"
  );
  process.exit(1);
}

admin.initializeApp({ projectId: PROJECT_ID });
const db = admin.firestore();

// collection → [[field, fallback field], ...]
const PLAN = {
  versus: [["timestamp", "createdAt"]],
  polls: [["timestamp", "created_at"]],
  posts: [["Created_at", "modified_at"], ["modified_at", "Created_at"]],
};

async function main() {
  console.log(`Mode: ${COMMIT ? "COMMIT" : "DRY RUN"}`);
  const writes = [];

  for (const [collection, fields] of Object.entries(PLAN)) {
    const snap = await db.collection(collection).get();
    const counts = Object.fromEntries(fields.map(([f]) => [f, 0]));
    for (const doc of snap.docs) {
      const update = {};
      for (const [field, fallback] of fields) {
        if (doc.get(field) != null) continue;
        update[field] = doc.get(fallback) ?? doc.createTime;
        counts[field]++;
      }
      if (Object.keys(update).length) writes.push([doc.ref, update]);
    }
    const summary = Object.entries(counts).map(([f, n]) => `${n} missing ${f}`).join(", ");
    console.log(`${collection.padEnd(7)} ${snap.size} docs: ${summary}`);
  }

  if (!COMMIT) {
    console.log("\nDry run — nothing written. Re-run with --commit to apply.");
    return;
  }

  for (let i = 0; i < writes.length; i += 500) {
    const batch = db.batch();
    for (const [ref, update] of writes.slice(i, i + 500)) batch.update(ref, update);
    await batch.commit();
  }
  console.log(`\nUpdated ${writes.length} docs.`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
