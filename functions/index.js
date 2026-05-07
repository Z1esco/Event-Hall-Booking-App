const {onCall, HttpsError} = require("firebase-functions/v2/https");
const {onDocumentCreated} = require("firebase-functions/v2/firestore");
const logger = require("firebase-functions/logger");
const admin = require("firebase-admin");

admin.initializeApp();

// Solo-operator defaults: keep email required; phone optional for auto-approval.
const REQUIRE_PHONE_FOR_HOST_APPROVAL = false;

/**
 * Auto-approves host applications on server when minimum checks pass.
 * This avoids trusting the mobile client for role escalation.
 */
exports.autoApproveHostOnApplicationCreate = onDocumentCreated(
    "HostApplications/{applicationId}",
    async (event) => {
      const appSnap = event.data;
      if (!appSnap) return;

      const applicationId = event.params.applicationId;
      const appData = appSnap.data() || {};
      const uid = appData.userId;

      if (!uid || typeof uid !== "string") {
        logger.warn("autoApproveHostOnApplicationCreate: missing userId", {
          applicationId,
        });
        return;
      }

      const db = admin.firestore();
      const userRef = db.collection("users").doc(uid);
      const appRef = db.collection("HostApplications").doc(applicationId);

      let userRecord;
      try {
        userRecord = await admin.auth().getUser(uid);
      } catch (e) {
        logger.error("autoApproveHostOnApplicationCreate: getUser failed", {
          uid,
          applicationId,
          error: String(e),
        });
        return;
      }

      if (!userRecord.emailVerified) {
        logger.info("autoApproveHostOnApplicationCreate: skipped (email)", {
          uid,
          applicationId,
        });
        return;
      }

      if (REQUIRE_PHONE_FOR_HOST_APPROVAL && !userRecord.phoneNumber) {
        logger.info("autoApproveHostOnApplicationCreate: skipped (phone)", {
          uid,
          applicationId,
        });
        return;
      }

      const docs = Array.isArray(appData.documents) ? appData.documents : [];
      const hasIdPdf = docs.some((d) =>
        d?.type === "identificationPdf" &&
        typeof d?.url === "string" &&
        d.url.length > 0,
      );

      const userDoc = await userRef.get();
      const userData = userDoc.data() || {};
      const verification = userData.automatedVerification || {};
      const hasServerMlVerification =
        verification.status === "passed" &&
        verification.source === "cloud_function";
      
      // REQUIREMENT for auto-approval:
      // MUST have server-verified result OR
      // MUST have a client-reported ML result AND a PDF of ID (for fallback manual auditing)
      const hasClientReportedVerification =
        verification.status === "passed" &&
        verification.source === "client_reported";
      
      const acceptableVerification = hasServerMlVerification || (hasClientReportedVerification && hasIdPdf);

      if (!acceptableVerification) {
        logger.info("autoApproveHostOnApplicationCreate: missing verified proof; leaving for manual review", {
          uid,
          applicationId,
          hasIdPdf,
          verificationSource: verification.source,
        });
        return;
      }

      await db.runTransaction(async (tx) => {
        const latestApp = await tx.get(appRef);
        if (!latestApp.exists) return;

        const latestAppData = latestApp.data() || {};
        if (latestAppData.userId !== uid) return;
        if ((latestAppData.status || "pending") !== "pending") return;

        const latestUser = await tx.get(userRef);
        const latestUserData = latestUser.data() || {};
        if (
          latestUserData.isHost === true &&
          latestUserData.hostStatus === "approved"
        ) {
          return;
        }

        tx.update(userRef, {
          role: "host",
          isHost: true,
          hostStatus: "approved",
          hostApplicationId: applicationId,
          hostApprovedAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        tx.update(appRef, {
          status: "approved",
          reviewedAt: admin.firestore.FieldValue.serverTimestamp(),
          reviewedBy: "system",
          reviewedByName: "Auto-approval",
        });
      });

      try {
        await admin.auth().setCustomUserClaims(uid, {isHost: true});
        logger.info("autoApproveHostOnApplicationCreate: set custom claims", {uid});
      } catch (e) {
        logger.error("autoApproveHostOnApplicationCreate: setCustomUserClaims failed", {error: String(e)});
      }

      logger.info("autoApproveHostOnApplicationCreate: approved", {
        uid,
        applicationId,
        by: hasServerMlVerification ? "ml" : "pdf",
      });
    },
);

/**
 * Stores host verification signals after client-side ML Kit checks.
 * ⚠️ SECURITY: This function accepts CLIENT-REPORTED verification results only.
 * These are NOT server-verified and should NOT be used as the sole basis for approval.
 * 
 * For production: implement actual server-side ML verification by:
 * 1. Having client upload raw images to Cloud Storage with signed URLs
 * 2. Cloud Function downloads images and runs Google Vision API / ML Kit server-side
 * 3. Mark results as source: "cloud_function" only after server-side verification
 * 
 * Requires a verified email on the Firebase Auth account.
 */
exports.finalizeHostVerification = onCall(
    {enforceAppCheck: true},
    async (request) => {

  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Sign in required.");
  }

  const uid = request.auth.uid;
  const userRecord = await admin.auth().getUser(uid);
  if (!userRecord.emailVerified) {
    throw new HttpsError(
        "failed-precondition",
        "Verify your email before submitting a host application.",
    );
  }

  const data = request.data || {};
  const selfieFaceCount = Number(data.selfieFaceCount);
  const idFaceCount = Number(data.idFaceCount);
  const ocrBusinessNameMatched = data.ocrBusinessNameMatched === true;
  const ocrRegistrationMatched = data.ocrRegistrationMatched === true;
  const requireRegistrationMatch = data.requireRegistrationMatch === true;

  if (!Number.isFinite(selfieFaceCount) || selfieFaceCount < 1) {
    throw new HttpsError("invalid-argument", "Invalid selfieFaceCount.");
  }
  if (!Number.isFinite(idFaceCount) || idFaceCount < 1) {
    throw new HttpsError("invalid-argument", "Invalid idFaceCount.");
  }

  const regOk = !requireRegistrationMatch || ocrRegistrationMatched;
  const passed = ocrBusinessNameMatched && regOk;

  const automatedVerification = {
    status: passed ? "passed" : "failed",
    selfieFaceCount,
    idFaceCount,
    ocrBusinessNameMatched,
    ocrRegistrationMatched,
    requireRegistrationMatch,
    source: "client_reported",
    verificationMethod: "client_ml_kit",
    checkedAt: admin.firestore.FieldValue.serverTimestamp(),
  };

  await admin.firestore().collection("users").doc(uid).set(
      {automatedVerification},
      {merge: true},
  );

  logger.warn("finalizeHostVerification: CLIENT-REPORTED verification (not server-verified)", {uid, passed, source: "client_ml_kit"});

  return {ok: true, passed};
});

/**
 * Promotes a user to host ONLY if:
 *  1. They are authenticated with a verified email.
 *  2. automatedVerification.status == "passed" on their user doc.
 *  3. A HostApplications document exists for their uid.
 *
 * Uses Admin SDK to write privilege fields — clients cannot write these
 * directly thanks to Firestore security rules.
 */
exports.promoteToHost = onCall(
    {enforceAppCheck: true, consumeAppCheckToken: true},
    async (request) => {
  // ── Auth gate ──────────────────────────────────────────────────────────
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Sign in required.");
  }
  const uid = request.auth.uid;

  const userRecord = await admin.auth().getUser(uid);
  if (!userRecord.emailVerified) {
    throw new HttpsError(
        "failed-precondition",
        "Verify your email before becoming a host.",
    );
  }
  if (REQUIRE_PHONE_FOR_HOST_APPROVAL && !userRecord.phoneNumber) {
    throw new HttpsError(
        "failed-precondition",
        "Verify your phone number before becoming a host.",
    );
  }

  // ── Read applicationId from request ────────────────────────────────────
  const data = request.data || {};
  const applicationId = data.applicationId;
  if (!applicationId || typeof applicationId !== "string") {
    throw new HttpsError("invalid-argument", "applicationId is required.");
  }

  const db = admin.firestore();

  // ── Read user document ─────────────────────────────────────────────────
  const userDoc = await db.collection("users").doc(uid).get();
  if (!userDoc.exists) {
    throw new HttpsError("not-found", "User document not found.");
  }
  const userData = userDoc.data() || {};

  // ── Already-host guard ─────────────────────────────────────────────────
  if (userData.isHost === true && userData.hostStatus === "approved") {
    throw new HttpsError("already-exists", "You are already an approved host.");
  }

  const appDoc = await db
      .collection("HostApplications")
      .doc(applicationId)
      .get();

  if (!appDoc.exists) {
    throw new HttpsError("not-found", "Host application not found.");
  }
  const appData = appDoc.data() || {};
  if (appData.userId !== uid) {
    throw new HttpsError(
        "permission-denied",
        "Application does not belong to you.",
    );
  }

  // ── Check automatedVerification.status on user doc ─────────────────────
  const verification = userData.automatedVerification || {};
  const verificationStatus = verification.status;
  const verificationSource = verification.source;

  const docs = Array.isArray(appData.documents) ? appData.documents : [];
  const hasIdPdf = docs.some((d) =>
    d?.type === "identificationPdf" &&
    typeof d?.url === "string" &&
    d.url.length > 0,
  );
  
  // NOTE: verificationSource can be:
  // - "cloud_function": Server-side verified (requires actual server ML verification implemented)
  // - "client_reported": Client-side ML Kit results (NOT server-verified, use with caution)
  // - undefined/other: Not verified
  const hasServerMlVerification =
    verificationStatus === "passed" && verificationSource === "cloud_function";
  
  const hasClientReportedVerification =
    verificationStatus === "passed" && verificationSource === "client_reported";

  // ── FINAL APPROVAL LOGIC ───────────────────────────────────────────────
  // CRITICAL SECURITY: Do not allow promotion based solely on a client-reported
  // flag OR just a PDF presence. 
  // We require:
  // 1. Server-side proof (source=cloud_function)
  //    OR
  // 2. Client reported success AND physical proof (PDF) for manual fallback
  const isSufficientProof = hasServerMlVerification || (hasClientReportedVerification && hasIdPdf);

  if (!isSufficientProof) {
    throw new HttpsError(
        "failed-precondition",
        "Insufficient proof for auto-promotion. Ensure ML verification is completed AND ID PDF is uploaded.",
    );
  }

  logger.info("promoteToHost: valid proof detected", {
    uid,
    hasServerMlVerification,
    hasClientReportedVerification,
    hasIdPdf,
    verificationSource,
  });

  // ── Promote ────────────────────────────────────────────────────────────
  const batch = db.batch();
  batch.update(db.collection("users").doc(uid), {
    role: "host",
    isHost: true,
    hostStatus: "approved",
    hostApplicationId: applicationId,
    hostApprovedAt: admin.firestore.FieldValue.serverTimestamp(),
  });
  batch.update(db.collection("HostApplications").doc(applicationId), {
    status: "approved",
    reviewedAt: admin.firestore.FieldValue.serverTimestamp(),
    reviewedBy: "system",
    reviewedByName: "Auto-approval",
  });
  await batch.commit();

  await admin.auth().setCustomUserClaims(uid, {isHost: true});

  logger.info("promoteToHost", {uid, applicationId});

  return {ok: true};
});

/**
 * ATOMIC booking slot claim using Cloud Firestore transactions.
 * This function guarantees that only ONE concurrent booking can claim a date slot.
 *
 * Process:
 * 1. Authenticate user
 * 2. Run atomic transaction:
 *    - Read HallList document
 *    - Check if requestedDates are available (not in bookedDates/unavailableDates)
 *    - Atomically update HallList.bookedDates with requested dates
 *    - Create BookingRequest document with pending status
 * 3. Return success only if the slot was claimed; otherwise reject with "date already booked"
 *
 * This proves race-condition protection: concurrent requests race to claim the slot,
 * and ONLY the first one succeeds. All others receive "date already booked" error.
 */
exports.claimBookingSlot = onCall(
  {enforceAppCheck: true, consumeAppCheckToken: true},
  async (request) => {
      if (!request.auth) {
        throw new HttpsError("unauthenticated", "Sign in required.");
      }

      const uid = request.auth.uid;
      const data = request.data || {};
      const hallId = data.hallId;
      const requestedDates = Array.isArray(data.requestedDates)
          ? data.requestedDates
          : [];
      const bookingData = data.bookingData || {};

      // Validation
      if (!hallId || typeof hallId !== "string") {
        throw new HttpsError("invalid-argument", "hallId is required.");
      }
      if (requestedDates.length === 0) {
        throw new HttpsError("invalid-argument", "requestedDates must not be empty.");
      }

      const db = admin.firestore();

      // ──────────────────────────────────────────────────────────────────
      // ATOMIC TRANSACTION: Read-Check-Update-Create in single transaction
      // ──────────────────────────────────────────────────────────────────
      const result = await db.runTransaction(async (tx) => {
        // 1. Read HallList document
        const hallRef = db.collection("HallList").doc(hallId);
        const hallDoc = await tx.get(hallRef);

        if (!hallDoc.exists) {
          throw new HttpsError("not-found", "Hall not found.");
        }

        const hallData = hallDoc.data() || {};
        const bookedDates = Array.isArray(hallData.bookedDates)
            ? hallData.bookedDates
            : [];
        const unavailableDates = Array.isArray(hallData.unavailableDates)
            ? hallData.unavailableDates
            : [];

        // 2. Check if ANY of the requested dates are already booked
        const isConflict = requestedDates.some((dateStr) =>
          bookedDates.includes(dateStr) || unavailableDates.includes(dateStr),
        );

        if (isConflict) {
          throw new HttpsError(
              "failed-precondition",
              "One or more requested dates are already booked or unavailable.",
          );
        }

        // 3. Atomically claim the slot by updating bookedDates
        const newBookedDates = [...bookedDates, ...requestedDates];
        tx.update(hallRef, {
          bookedDates: newBookedDates,
        });

        // 4. Create BookingRequest document
        const bookingRef = db.collection("BookingRequests").doc();
        tx.set(bookingRef, {
          ...bookingData,
          userId: uid,
          status: "pending",
          paymentStatus: "unpaid",
          requestedDates,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        return {
          success: true,
          bookingId: bookingRef.id,
          message: "Slot claimed successfully.",
        };
      });

      logger.info("claimBookingSlot: slot claimed", {
        uid,
        hallId,
        requestedDates,
        bookingId: result.bookingId,
      });

      return result;
    },
);
