const {onCall, HttpsError} = require("firebase-functions/v2/https");
const logger = require("firebase-functions/logger");
const admin = require("firebase-admin");

admin.initializeApp();

/**
 * Stores automated host verification signals after the client runs ML Kit checks.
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
    source: "cloud_function",
    checkedAt: admin.firestore.FieldValue.serverTimestamp(),
  };

  await admin.firestore().collection("users").doc(uid).set(
      {automatedVerification},
      {merge: true},
  );

  logger.info("finalizeHostVerification", {uid, passed});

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
  if (!userRecord.phoneNumber) {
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

  // ── Check automatedVerification.status on user doc ─────────────────────
  const verification = userData.automatedVerification || {};
  const verificationStatus = verification.status;
  const verificationSource = verification.source;

  if (verificationStatus !== "passed") {
    throw new HttpsError(
        "failed-precondition",
        `Automated verification status is "${verificationStatus || "missing"}" — must be "passed".`,
    );
  }
  if (verificationSource !== "cloud_function") {
    throw new HttpsError(
        "failed-precondition",
        "Verification must be confirmed by the server, not a client fallback.",
    );
  }

  // ── Check HostApplications doc exists and belongs to user ──────────────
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

  logger.info("promoteToHost", {uid, applicationId});

  return {ok: true};
});
