#!/usr/bin/env node

const path = require("path");

const admin = require(
  path.resolve(__dirname, "../../notify/node_modules/firebase-admin")
);
const serviceAccount = require(
  path.resolve(__dirname, "../../notify/serviceAccountKey.json")
);

if (!admin.apps.length) {
  admin.initializeApp({
    credential: admin.credential.cert(serviceAccount),
  });
}

const db = admin.firestore();
const COLLECTION = "diagnostics_reports";
const BATCH_SIZE = 400;

async function clearDiagnosticsReports() {
  const beforeAgg = await db.collection(COLLECTION).count().get();
  const initialCount = beforeAgg.data().count;

  if (initialCount === 0) {
    console.log("diagnostics_reports is already empty (0 documents).");
    return;
  }

  let deletedTotal = 0;

  while (true) {
    const snapshot = await db
      .collection(COLLECTION)
      .limit(BATCH_SIZE)
      .get();

    if (snapshot.empty) {
      break;
    }

    const batch = db.batch();
    for (const doc of snapshot.docs) {
      batch.delete(doc.ref);
    }
    await batch.commit();
    deletedTotal += snapshot.size;
  }

  const afterAgg = await db.collection(COLLECTION).count().get();
  const remainingCount = afterAgg.data().count;

  console.log(
    JSON.stringify(
      {
        collection: COLLECTION,
        beforeCount: initialCount,
        deletedCount: deletedTotal,
        remainingCount,
      },
      null,
      2
    )
  );
}

clearDiagnosticsReports()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("Failed to clear diagnostics_reports:", error);
    process.exit(1);
  });
