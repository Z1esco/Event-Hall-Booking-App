/*
Cleanup script to remove orphaned dates from HallList.bookedDates arrays.
These are dates that remain stuck because:
  - The corresponding BookingRequest was deleted manually (Firestore console)
  - The Firestore security rules blocked the client-side cancel operation

Usage:
  1) npm install firebase-admin minimist   (if not already installed)
  2) set GOOGLE_APPLICATION_CREDENTIALS=C:\path\to\service-account.json
  3) Dry-run: node scripts/cleanup_stuck_dates.js --dry
  4) Run:      node scripts/cleanup_stuck_dates.js
*/

const admin = require('firebase-admin');
const argv = require('minimist')(process.argv.slice(2));

if (!process.env.GOOGLE_APPLICATION_CREDENTIALS) {
  console.warn('Warning: GOOGLE_APPLICATION_CREDENTIALS not set.');
}

admin.initializeApp({
  credential: admin.credential.applicationDefault(),
});

const db = admin.firestore();
const dryRun = !!argv.dry || !!argv.dryRun || argv._.includes('--dry');

async function cleanup() {
  console.log('');
  console.log('=== Stuck Date Cleanup Script ===');
  if (dryRun) console.log('*** DRY RUN — no writes will be performed ***');
  console.log('');

  // ── Hall that has the stuck date from the Python race test ─────────
  const hallId = '4APMUEicgHUGeiJjfRCU';
  const stuckVariants = ['2026-6-15', '2026-06-15'];

  try {
    const hallRef = db.collection('HallList').doc(hallId);
    const hallDoc = await hallRef.get();

    if (!hallDoc.exists) {
      console.log(`Hall ${hallId} not found.`);
      return;
    }

    const data = hallDoc.data() || {};
    const bookedDates = Array.isArray(data.bookedDates) ? data.bookedDates : [];
    const unavailableDates = Array.isArray(data.unavailableDates) ? data.unavailableDates : [];

    console.log(`Hall  : ${hallId} (${data.name || 'unknown'})`);
    console.log(`Owner : ${data.ownerId || 'unknown'}`);
    console.log('');
    console.log(`bookedDates (${bookedDates.length}):`, JSON.stringify(bookedDates));
    console.log(`unavailableDates (${unavailableDates.length}):`, JSON.stringify(unavailableDates));
    console.log('');

    // Find stuck dates in bookedDates
    const stuckBooked = bookedDates.filter(d => stuckVariants.includes(d));
    const stuckUnavailable = unavailableDates.filter(d => stuckVariants.includes(d));

    if (stuckBooked.length === 0 && stuckUnavailable.length === 0) {
      console.log('No stuck dates found. Nothing to clean up.');
      return;
    }

    console.log(`Found ${stuckBooked.length} stuck date(s) in bookedDates:`, JSON.stringify(stuckBooked));
    console.log(`Found ${stuckUnavailable.length} stuck date(s) in unavailableDates:`, JSON.stringify(stuckUnavailable));
    console.log('');

    if (!dryRun) {
      // Perform cleanup
      const updates = {};

      if (stuckBooked.length > 0) {
        const cleanedBooked = bookedDates.filter(d => !stuckVariants.includes(d));
        updates.bookedDates = cleanedBooked;
        console.log(`Will remove from bookedDates. New count: ${cleanedBooked.length}`);
      }

      if (stuckUnavailable.length > 0) {
        const cleanedUnavailable = unavailableDates.filter(d => !stuckVariants.includes(d));
        updates.unavailableDates = cleanedUnavailable;
        console.log(`Will remove from unavailableDates. New count: ${cleanedUnavailable.length}`);
      }

      await hallRef.update(updates);
      console.log('✓ Cleanup completed successfully.');
    } else {
      console.log('DRY RUN — would perform the following updates:');
      if (stuckBooked.length > 0) {
        console.log(`  - Remove from bookedDates: ${JSON.stringify(stuckBooked)}`);
      }
      if (stuckUnavailable.length > 0) {
        console.log(`  - Remove from unavailableDates: ${JSON.stringify(stuckUnavailable)}`);
      }
    }
    console.log('');
  } catch (err) {
    console.error('Error during cleanup:', err);
    process.exit(1);
  }
}

cleanup().then(() => process.exit(0));
