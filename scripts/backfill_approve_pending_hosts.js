/*
Backfill script to re-process pending HostApplications that were skipped by the
old auto-approve function (which didn't treat Google/Apple OAuth users as
email-verified).

Usage:
  1) Install deps: npm install firebase-admin minimist
  2) Set credentials:
       set GOOGLE_APPLICATION_CREDENTIALS=C:\path\to\service-account.json
  3) Dry-run (no writes):
       node scripts/backfill_approve_pending_hosts.js --dry
  4) Run (writes + custom claims):
       node scripts/backfill_approve_pending_hosts.js

The script mirrors the logic in autoApproveHostOnApplicationCreate:
  - User must have emailVerified === true OR be an OAuth (google.com/apple.com) user
  - The HostApplications doc must have an identificationPdf with a valid URL
*/

const admin = require('firebase-admin');
const argv = require('minimist')(process.argv.slice(2));

if (!process.env.GOOGLE_APPLICATION_CREDENTIALS) {
  console.warn(
    'Warning: GOOGLE_APPLICATION_CREDENTIALS not set. ' +
    'Ensure ADC or service account is configured.',
  );
}

admin.initializeApp({
  credential: admin.credential.applicationDefault(),
});

const db = admin.firestore();
const auth = admin.auth();
const dryRun = !!argv.dry || !!argv.dryRun || argv._.includes('--dry');

// ── Helpers ──────────────────────────────────────────────────────────────────

/** True if the user's email is treated as verified (OAuth bypass included). */
function isEffectivelyEmailVerified(userRecord) {
  if (userRecord.emailVerified) return true;
  const providerIds = (userRecord.providerData || []).map((p) => p.providerId);
  return providerIds.includes('google.com') || providerIds.includes('apple.com');
}

/** True if the app data has a valid identificationPdf in its documents array. */
function hasValidIdPdf(appData) {
  const docs = Array.isArray(appData.documents) ? appData.documents : [];
  return docs.some(
    (d) =>
      d?.type === 'identificationPdf' &&
      typeof d?.url === 'string' &&
      d.url.length > 0,
  );
}

// ── Main ─────────────────────────────────────────────────────────────────────

async function backfill() {
  console.log(
    'Starting backfill for pending host applications.',
    'dryRun =',
    dryRun,
  );

  const snapshot = await db
    .collection('HostApplications')
    .where('status', '==', 'pending')
    .get();

  console.log('Found', snapshot.size, 'pending applications.');

  let approved = 0;
  let skipped = 0;
  let errors = 0;

  for (const appDoc of snapshot.docs) {
    const applicationId = appDoc.id;
    const appData = appDoc.data() || {};
    const uid = appData.userId;

    if (!uid || typeof uid !== 'string') {
      console.log(`  SKIP ${applicationId}: missing userId`);
      skipped++;
      continue;
    }

    // ── Fetch user from Firebase Auth ──────────────────────────────────────
    let userRecord;
    try {
      userRecord = await auth.getUser(uid);
    } catch (e) {
      console.log(`  SKIP ${applicationId}: getUser failed (${e.message})`);
      skipped++;
      continue;
    }

    // ── Email verification check (with OAuth bypass) ───────────────────────
    if (!isEffectivelyEmailVerified(userRecord)) {
      console.log(
        `  SKIP ${applicationId}: email not verified (uid=${uid})`,
      );
      skipped++;
      continue;
    }

    // ── Identification PDF check ───────────────────────────────────────────
    if (!hasValidIdPdf(appData)) {
      console.log(
        `  SKIP ${applicationId}: no valid identificationPdf (uid=${uid})`,
      );
      skipped++;
      continue;
    }

    // ── Conditions met — promote ───────────────────────────────────────────
    console.log(`  APPROVE ${applicationId} (uid=${uid})`);

    if (!dryRun) {
      const userRef = db.collection('users').doc(uid);
      const appRef = db.collection('HostApplications').doc(applicationId);

      // Use a transaction for safety (same as the Cloud Function)
      try {
        await db.runTransaction(async (tx) => {
          const latestApp = await tx.get(appRef);
          if (!latestApp.exists) {
            console.log(`    -> app doc gone, skipping`);
            return;
          }
          const latestAppData = latestApp.data() || {};
          if (latestAppData.userId !== uid) {
            console.log(`    -> userId mismatch, skipping`);
            return;
          }
          if ((latestAppData.status || 'pending') !== 'pending') {
            console.log(`    -> already ${latestAppData.status}, skipping`);
            return;
          }

          const latestUser = await tx.get(userRef);
          const latestUserData = latestUser.data() || {};
          if (
            latestUserData.isHost === true &&
            latestUserData.hostStatus === 'approved'
          ) {
            console.log(`    -> already approved, skipping`);
            return;
          }

          tx.update(userRef, {
            role: 'host',
            isHost: true,
            hostStatus: 'approved',
            hostApplicationId: applicationId,
            hostApprovedAt: admin.firestore.FieldValue.serverTimestamp(),
          });

          tx.update(appRef, {
            status: 'approved',
            reviewedAt: admin.firestore.FieldValue.serverTimestamp(),
            reviewedBy: 'system',
            reviewedByName: 'Backfill script',
          });
        });

        // Set custom claims
        try {
          await auth.setCustomUserClaims(uid, { isHost: true });
          console.log(`    -> custom claims set`);
        } catch (e) {
          console.log(`    -> setCustomUserClaims failed: ${e.message}`);
        }

        approved++;
      } catch (e) {
        console.log(`    -> ERROR: ${e.message}`);
        errors++;
      }
    } else {
      approved++; // counted even in dry-run to show what would happen
    }
  }

  console.log('');
  console.log('Backfill complete.');
  console.log(`  Would approve / approved:  ${approved}`);
  console.log(`  Skipped:                   ${skipped}`);
  console.log(`  Errors:                    ${errors}`);
  if (dryRun) {
    console.log('');
    console.log('Dry-run mode — no data was written.');
    console.log('Run without --dry to apply changes.');
  }
}

backfill().catch((err) => {
  console.error('Backfill failed:', err);
  process.exit(1);
});
