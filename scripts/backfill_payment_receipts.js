/*
Backfill script to set `hostId` on PaymentReceipts documents that are missing it.
The hostId is looked up from the associated BookingRequests document.

Usage:
  1) Install deps: npm install firebase-admin
  2) Set credentials: set GOOGLE_APPLICATION_CREDENTIALS=C:\path\to\service-account.json
  3) Dry-run: node scripts/backfill_payment_receipts.js --dry
  4) Run: node scripts/backfill_payment_receipts.js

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

async function backfill() {
  console.log('Starting backfill. dryRun=', dryRun);

  const snapshot = await db.collection('PaymentReceipts').get();
  console.log('Found', snapshot.size, 'documents in PaymentReceipts');

  let updated = 0;
  let skipped = 0;
  let errors = 0;
  let batch = db.batch();
  let ops = 0;

  for (const doc of snapshot.docs) {
    const data = doc.data();
    const hasHostId = Object.prototype.hasOwnProperty.call(data, 'hostId') &&
      data.hostId != null &&
      data.hostId.toString().trim() !== '';

    if (hasHostId) {
      skipped++;
      continue;
    }

    // Missing hostId — look up the booking request
    const bookingRequestId = data['bookingRequestId'];
    if (!bookingRequestId) {
      console.warn(`  [SKIP] Doc ${doc.id} has no bookingRequestId`);
      skipped++;
      continue;
    }

    try {
      const requestDoc = await db.collection('BookingRequests').doc(bookingRequestId).get();
      if (!requestDoc.exists) {
        console.warn(`  [SKIP] Doc ${doc.id}: BookingRequest ${bookingRequestId} not found`);
        skipped++;
        continue;
      }

      const requestData = requestDoc.data();
      const hostId = requestData?.hostId;
      if (!hostId) {
        console.warn(`  [SKIP] Doc ${doc.id}: BookingRequest ${bookingRequestId} has no hostId`);
        skipped++;
        continue;
      }

      if (!dryRun) {
        batch.update(doc.ref, { hostId: hostId });
        ops++;
        if (ops >= 500) {
          await batch.commit();
          batch = db.batch();
          ops = 0;
        }
      }
      updated++;
      console.log(`  [${dryRun ? 'DRY' : 'UPDATE'}] Doc ${doc.id}: set hostId=${hostId} (from BookingRequest ${bookingRequestId})`);
    } catch (err) {
      console.error(`  [ERROR] Doc ${doc.id}: ${err.message}`);
      errors++;
    }
  }

  if (!dryRun && ops > 0) {
    await batch.commit();
  }

  console.log(`Backfill complete. updated=${updated}, skipped=${skipped}, errors=${errors}`);
}

backfill().catch(err => {
  console.error('Backfill failed:', err);
  process.exit(1);
});
