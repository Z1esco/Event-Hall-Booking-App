/*
Backfill script to set `isActive` on HallList documents that are missing it.
Usage:
  1) Install deps: npm install firebase-admin
  2) Set credentials: set GOOGLE_APPLICATION_CREDENTIALS=C:\path\to\service-account.json
  3) Dry-run: node scripts/backfill_isActive.js --dry
  4) Run: node scripts/backfill_isActive.js

The script updates documents in batches of 500.
*/

const admin = require('firebase-admin');
const argv = require('minimist')(process.argv.slice(2));

if (!process.env.GOOGLE_APPLICATION_CREDENTIALS) {
  console.warn('Warning: GOOGLE_APPLICATION_CREDENTIALS not set. Ensure ADC or service account is configured.');
}

admin.initializeApp({
  credential: admin.credential.applicationDefault(),
});

const db = admin.firestore();
const dryRun = !!argv.dry || !!argv.dryRun || argv._.includes('--dry');
const setActiveValue = argv.value !== undefined ? (argv.value === 'false' ? false : argv.value === 'true' ? true : argv.value) : true;

async function backfill() {
  console.log('Starting backfill. dryRun=', dryRun, 'setActiveValue=', setActiveValue);
  const snapshot = await db.collection('HallList').get();
  console.log('Found', snapshot.size, 'documents in HallList');
  let updated = 0;
  let skipped = 0;
  let batch = db.batch();
  let ops = 0;

  for (const doc of snapshot.docs) {
    const data = doc.data();
    if (!Object.prototype.hasOwnProperty.call(data, 'isActive')) {
      if (!dryRun) {
        batch.update(doc.ref, { isActive: setActiveValue });
        ops++;
        if (ops >= 500) {
          await batch.commit();
          batch = db.batch();
          ops = 0;
        }
      }
      updated++;
    } else {
      skipped++;
    }
  }

  if (!dryRun && ops > 0) {
    await batch.commit();
  }

  console.log(`Backfill complete. missingField=${updated}, skippedWithField=${skipped}`);
}

backfill().catch(err => {
  console.error('Backfill failed:', err);
  process.exit(1);
});
