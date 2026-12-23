const {onCall, HttpsError} = require("firebase-functions/v2/https");
const {onDocumentCreated} = require("firebase-functions/v2/firestore");
const {defineSecret} = require("firebase-functions/params");
const logger = require("firebase-functions/logger");
const admin = require("firebase-admin");
const crypto = require("crypto");

// Master secret for deriving per-user encryption seeds.
// Set via: firebase functions:secrets:set ENCRYPTION_MASTER_SECRET
const ENCRYPTION_MASTER_SECRET = defineSecret("ENCRYPTION_MASTER_SECRET");

admin.initializeApp();

// Helper: ensure App Check token header is present on the incoming request.
function ensureAppCheck(request) {
  try {
    const headers = request && request.rawRequest && request.rawRequest.headers ? request.rawRequest.headers : {};
    const token = headers['x-firebase-appcheck'] || headers['X-Firebase-AppCheck'] || headers['x-app-check-token'] || null;
    if (!token) {
      throw new HttpsError('failed-precondition', 'App Check token missing. Ensure App Check is enabled on the client and the token is sent.');
    }
  } catch (e) {
    if (e instanceof HttpsError) throw e;
    throw new HttpsError('internal', 'App Check verification failed.');
  }
}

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

      // Google/Apple verify emails server-side, but the emailVerified flag
      // can be unexpectedly false for OAuth users. Treat them as verified.
      const oauthProviders = new Set(
        (userRecord.providerData || [])
          .map((p) => p.providerId)
          .filter((pid) => pid === "google.com" || pid === "apple.com"),
      );
      const isEmailVerified =
        userRecord.emailVerified || oauthProviders.size > 0;

      if (!isEmailVerified) {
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

      if (!hasServerMlVerification && !hasIdPdf) {
        logger.info("autoApproveHostOnApplicationCreate: skipped (verification)", {
          uid,
          applicationId,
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
 * Stores automated host verification signals submitted by the client.
 * Requires a verified email on the Firebase Auth account.
 */
exports.finalizeHostVerification = onCall(
    {enforceAppCheck: true, consumeAppCheckToken: true},
    async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Sign in required.");
  }

  ensureAppCheck(request);

  const uid = request.auth.uid;
  const userRecord = await admin.auth().getUser(uid);
  // Google/Apple verify emails server-side; treat them as verified.
  const oauthProviders = new Set(
    (userRecord.providerData || [])
      .map((p) => p.providerId)
      .filter((pid) => pid === "google.com" || pid === "apple.com"),
  );
  if (!userRecord.emailVerified && oauthProviders.size === 0) {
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
  ensureAppCheck(request);
  const uid = request.auth.uid;

  const userRecord = await admin.auth().getUser(uid);
  // Google/Apple verify emails server-side; treat them as verified.
  const oauthProviders = new Set(
    (userRecord.providerData || [])
      .map((p) => p.providerId)
      .filter((pid) => pid === "google.com" || pid === "apple.com"),
  );
  if (!userRecord.emailVerified && oauthProviders.size === 0) {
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
  const hasServerMlVerification =
    verificationStatus === "passed" && verificationSource === "cloud_function";

  if (!hasServerMlVerification && !hasIdPdf) {
    throw new HttpsError(
        "failed-precondition",
        "Verification not completed. Need server-verified ML or ID PDF.",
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

  await admin.auth().setCustomUserClaims(uid, {isHost: true});

  logger.info("promoteToHost", {uid, applicationId});

  return {ok: true};
});

/**
 * Normalise a date string to yyyy-MM-dd format (with leading zeros).
 * Accepts both "2026-7-15" and "2026-07-15" — always outputs "2026-07-15".
 * Returns the original string if it cannot be parsed.
 */
function normalizeDateString(dateStr) {
  if (typeof dateStr !== "string" || dateStr.trim() === "") return dateStr;
  const trimmed = dateStr.trim();
  const parts = trimmed.split("-");
  if (parts.length !== 3) return trimmed;
  const y = parts[0].padStart(4, "0");
  const m = parts[1].padStart(2, "0");
  const d = parts[2].padStart(2, "0");
  return `${y}-${m}-${d}`;
}

function isNormalizedDateString(dateStr) {
  if (typeof dateStr !== "string") return false;
  if (!/^\d{4}-\d{2}-\d{2}$/.test(dateStr)) return false;
  const parsed = new Date(`${dateStr}T00:00:00.000Z`);
  return !Number.isNaN(parsed.getTime()) &&
    parsed.toISOString().slice(0, 10) === dateStr;
}

/**
 * ATOMIC booking slot claim using Cloud Firestore transactions.
 * This function guarantees that only ONE concurrent booking can claim a date slot.
 *
 * Process:
 * 1. Authenticate user
 * 2. Normalise all date strings to yyyy-MM-dd format
 * 3. Run atomic transaction:
 *    - Read HallList document
 *    - Check if requestedDates are available (not in bookedDates/unavailableDates)
 *    - Atomically update HallList.unavailableDates with normalised requested dates
 *    - Create BookingRequest document with pending status
 * 4. Return success only if the slot was claimed; otherwise reject with "date already booked"
 *
 * Pending requests reserve dates in unavailableDates. Confirmed, paid bookings
 * move those dates into bookedDates later.
 */
exports.claimBookingSlot = onCall(
  {enforceAppCheck: true, consumeAppCheckToken: true},
  async (request) => {
      if (!request.auth) {
        throw new HttpsError("unauthenticated", "Sign in required.");
      }
      ensureAppCheck(request);

      const uid = request.auth.uid;
      const data = request.data || {};
      const hallId = data.hallId;
      const rawDates = Array.isArray(data.requestedDates)
          ? data.requestedDates
          : [];
      // Normalise all date strings to yyyy-MM-dd so they match the format
      // produced by BookingRequestService.inclusiveDateStrings()
      const requestedDates = rawDates.map(normalizeDateString);
      const bookingData = data.bookingData || {};

      // Also normalise individual date fields in bookingData so that cancel/reject
      // operations using inclusiveDateStrings can match them via arrayRemove.
      if (bookingData.requestedDate) {
        bookingData.requestedDate = normalizeDateString(bookingData.requestedDate);
      }
      if (bookingData.requestedEndDate) {
        bookingData.requestedEndDate = normalizeDateString(bookingData.requestedEndDate);
      }

      // Validation
      if (!hallId || typeof hallId !== "string") {
        throw new HttpsError("invalid-argument", "hallId is required.");
      }
      if (requestedDates.length === 0) {
        throw new HttpsError("invalid-argument", "requestedDates must not be empty.");
      }
      if (requestedDates.length > 31) {
        throw new HttpsError(
            "invalid-argument",
            "Booking ranges cannot exceed 31 days.",
        );
      }
      if (!requestedDates.every(isNormalizedDateString)) {
        throw new HttpsError(
            "invalid-argument",
            "requestedDates must use yyyy-MM-dd calendar dates.",
        );
      }
      if (typeof bookingData !== "object" || Array.isArray(bookingData)) {
        throw new HttpsError("invalid-argument", "bookingData must be an object.");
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
        const hallOwnerId = typeof hallData.ownerId === "string"
            ? hallData.ownerId
            : "";
        const bookingHostId = typeof bookingData.hostId === "string"
            ? bookingData.hostId
            : "";
        if (!hallOwnerId || bookingHostId !== hallOwnerId) {
          throw new HttpsError(
              "permission-denied",
              "Booking host does not match the hall owner.",
          );
        }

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

        // 3. Atomically reserve the slot while the host reviews the request.
        const newUnavailableDates = [...unavailableDates, ...requestedDates];
        tx.update(hallRef, {
          unavailableDates: newUnavailableDates,
        });

        // 4. Create BookingRequest document
        const bookingRef = db.collection("BookingRequests").doc();
        tx.set(bookingRef, {
          ...bookingData,
          userId: uid,
          status: "pending",
          paymentStatus: "unpaid",
          requestedDates,
          requestedAt: admin.firestore.FieldValue.serverTimestamp(),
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

/**
 * Cancel a booking request with admin privileges.
 * This function must be used instead of direct client-side writes because
 * the Firestore security rules block non-owner users from modifying
 * HallList availability fields.
 *
 * Process:
 * 1. Authenticate user
 * 2. Read BookingRequest document and verify ownership
 * 3. Compute the date range (inclusiveDateStrings equivalent)
 * 4. Atomically update status and remove dates from HallList availability fields
 *    using admin SDK (bypasses client-side security rules)
 */
exports.cancelBookingRequest = onCall(
  {enforceAppCheck: true, consumeAppCheckToken: true},
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Sign in required.");
    }
    ensureAppCheck(request);

    const uid = request.auth.uid;
    const requestId = request.data?.requestId;

    if (!requestId || typeof requestId !== "string") {
      throw new HttpsError(
        "invalid-argument",
        "requestId is required and must be a string.",
      );
    }

    const db = admin.firestore();

    // ── 1. Read the BookingRequest document ──────────────────────────────
    const bookingRef = db.collection("BookingRequests").doc(requestId);
    const bookingDoc = await bookingRef.get();

    if (!bookingDoc.exists) {
      throw new HttpsError("not-found", "Booking request not found.");
    }

    const bookingData = bookingDoc.data() || {};

    // ── 2. Verify the caller owns this booking ───────────────────────────
    if (bookingData.userId !== uid) {
      throw new HttpsError(
        "permission-denied",
        "You can only cancel your own booking requests.",
      );
    }
    if (bookingData.status === "completed" || bookingData.paymentStatus === "paid") {
      throw new HttpsError(
          "failed-precondition",
          "Completed or paid bookings cannot be cancelled from the app.",
      );
    }

    // ── 3. Get the hall info and date range ─────────────────────────────
    const hallId = bookingData.hallId;
    const requestedDate = bookingData.requestedDate;
    const requestedEndDate = bookingData.requestedEndDate;

    if (!hallId || typeof hallId !== "string") {
      throw new HttpsError(
        "invalid-argument",
        "Booking request has no valid hallId.",
      );
    }

    if (!requestedDate || typeof requestedDate !== "string") {
      throw new HttpsError(
        "invalid-argument",
        "Booking request has no valid requestedDate.",
      );
    }

    // ── 4. Compute the date range to free ───────────────────────────────
    // Replicate inclusiveDateStrings logic from the Dart client
    const parsedStart = new Date(normalizeDateString(requestedDate));
    const endStr = (requestedEndDate && typeof requestedEndDate === "string" && requestedEndDate.trim() !== "")
      ? requestedEndDate
      : requestedDate;
    const parsedEnd = new Date(normalizeDateString(endStr));

    const datesToFree = [];
    const current = new Date(parsedStart);
    while (current <= parsedEnd) {
      const y = current.getFullYear();
      const m = String(current.getMonth() + 1).padStart(2, "0");
      const d = String(current.getDate()).padStart(2, "0");
      datesToFree.push(`${y}-${m}-${d}`);
      current.setDate(current.getDate() + 1);
    }

    // Also generate legacy unpadded formats for backward compatibility
    const legacyFormats = datesToFree.map((dateStr) => {
      const parts = dateStr.split("-");
      return `${parts[0]}-${parseInt(parts[1], 10)}-${parseInt(parts[2], 10)}`;
    });
    const allDateVariants = [...new Set([...datesToFree, ...legacyFormats])];

    // ── 5. Run atomic transaction ───────────────────────────────────────
    try {
      await db.runTransaction(async (tx) => {
        // Read the HallList doc inside the transaction
        const hallRef = db.collection("HallList").doc(hallId);
        const hallDoc = await tx.get(hallRef);

        if (!hallDoc.exists) {
          throw new HttpsError("not-found", "Hall not found.");
        }

        // Update booking request status
        tx.update(bookingRef, {
          status: "cancelled",
          cancelledAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        // Remove dates from bookedDates array
        // We use the current bookedDates array and filter out the freed dates
        // because FieldValue.arrayRemove with admin SDK may have issues
        // with array element ordering in transactions.
        const currentBookedDates = Array.isArray(hallDoc.data()?.bookedDates)
          ? hallDoc.data().bookedDates
          : [];
        const updatedBookedDates = currentBookedDates.filter(
          (d) => !allDateVariants.includes(d),
        );

        const currentUnavailableDates = Array.isArray(hallDoc.data()?.unavailableDates)
          ? hallDoc.data().unavailableDates
          : [];
        const updatedUnavailableDates = currentUnavailableDates.filter(
          (d) => !allDateVariants.includes(d),
        );

        tx.update(hallRef, {
          bookedDates: updatedBookedDates,
          unavailableDates: updatedUnavailableDates,
        });
      });

      logger.info("cancelBookingRequest: cancelled", {
        uid,
        requestId,
        hallId,
        datesToFree,
      });

      return {
        success: true,
        message: "Booking request cancelled successfully.",
      };
    } catch (e) {
      // Re-throw HttpsError instances as-is; wrap others
      if (e instanceof HttpsError) {
        throw e;
      }
      logger.error("cancelBookingRequest: transaction failed", {
        uid,
        requestId,
        error: String(e),
      });
      throw new HttpsError("internal", "Failed to cancel booking request.");
    }
  },
);

/**
 * Serves a deterministic encryption seed derived from the user's UID and a
 * server-held master secret. The client uses this seed to derive its AES-256
 * key, ensuring the same key is reproducible on any device the user logs into.
 *
 * The master secret is stored in Google Cloud Secret Manager and never exposed
 * to clients. The returned seed is cached locally by the client for offline use.
 */
exports.getEncryptionSeed = onCall(
  {secrets: [ENCRYPTION_MASTER_SECRET], enforceAppCheck: true},
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Sign in required.");
    }
    ensureAppCheck(request);

    const uid = request.auth.uid;

    try {
      const hmac = crypto.createHmac("sha256", ENCRYPTION_MASTER_SECRET.value());
      hmac.update(uid);
      const seed = hmac.digest("hex");

      logger.info("getEncryptionSeed: seed derived", {uid});
      return {seed};
    } catch (e) {
      logger.error("getEncryptionSeed: failed", {uid, error: String(e)});
      throw new HttpsError("internal", "Failed to derive encryption seed.");
    }
  },
);

const USERNAME_PATTERN = /^[a-z0-9_]{3,20}$/;
const PHONE_PATTERN = /^\+?[0-9]{10,15}$/;

/**
 * Resolves a username or phone number to the account email for sign-in.
 * Replaces the app's direct query on /users, which needed the whole users
 * collection to be world-readable. The email comes from Firebase Auth, so
 * the client no longer has to decrypt the stored copy.
 * Returns {email: ""} when the account has no email (client shows
 * "use your email instead"); throws not-found when nothing matches.
 */
exports.resolveLoginIdentifier = onCall(
  {enforceAppCheck: true},
  async (request) => {
    ensureAppCheck(request);
    const data = request.data || {};
    const users = admin.firestore().collection("users");
    let snap;

    if (data.type === "username") {
      const username = String(data.username || "").trim().toLowerCase();
      if (!USERNAME_PATTERN.test(username)) {
        throw new HttpsError("not-found", "No matching account.");
      }
      snap = await users.where("UsernameLowercase", "==", username).limit(1).get();
    } else if (data.type === "phone") {
      // Same normalisation and hash as the app's _phoneLookupHash().
      const phone = String(data.phone || "").trim().replace(/[^+0-9]/g, "");
      if (!PHONE_PATTERN.test(phone)) {
        throw new HttpsError("not-found", "No matching account.");
      }
      const phoneHash = crypto.createHash("sha256").update(phone).digest("hex");
      snap = await users.where("PhoneHash", "==", phoneHash).limit(1).get();
      if (snap.empty) {
        // Legacy records that stored the phone number in plain text.
        snap = await users.where("Phone", "==", phone).limit(1).get();
      }
    } else {
      throw new HttpsError("invalid-argument", "Unsupported identifier type.");
    }

    if (snap.empty) {
      throw new HttpsError("not-found", "No matching account.");
    }

    let email = "";
    try {
      const authUser = await admin.auth().getUser(snap.docs[0].id);
      email = authUser.email || "";
    } catch (e) {
      logger.warn("resolveLoginIdentifier: auth lookup failed", {error: String(e)});
    }
    return {email};
  },
);

/**
 * Reports whether a username is free. A username already held by the
 * signed-in caller counts as available, so profile edits keep working.
 */
exports.checkUsernameAvailable = onCall(
  {enforceAppCheck: true},
  async (request) => {
    ensureAppCheck(request);
    const username = String((request.data || {}).username || "").trim().toLowerCase();
    if (!USERNAME_PATTERN.test(username)) {
      throw new HttpsError("invalid-argument", "Invalid username.");
    }
    const snap = await admin.firestore().collection("users")
      .where("UsernameLowercase", "==", username).limit(1).get();
    const callerUid = request.auth ? request.auth.uid : null;
    return {available: snap.empty || snap.docs[0].id === callerUid};
  },
);

/**
 * Temporary one‑time backfill: replaces encrypted userEmail/userPhone fields
 * in BookingRequests with plaintext values from Firebase Auth.
 *
 * The function looks up the caller's email and phoneNumber via
 * `admin.auth().getUser(uid)` (authoritative plaintext source) and writes them
 * to every booking where the caller is the `userId` or `hostId`.
 *
 * Runs with admin privileges (bypasses client‑side security rules which
 * restrict guests from updating contact fields).
 */
exports.backfillBookingContactInfo = onCall(
  {enforceAppCheck: true},
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Sign in required.");
    }
    ensureAppCheck(request);

    const uid = request.auth.uid;
    const data = request.data || {};
    const bookingIds = Array.isArray(data.bookingIds) ? data.bookingIds : [];

    if (bookingIds.length === 0) {
      throw new HttpsError(
        "invalid-argument",
        "bookingIds array is required.",
      );
    }

    // ── Look up email + phone from Firebase Auth (authoritative plaintext) ─
    let email = "";
    let phone = "";
    try {
      const userRecord = await admin.auth().getUser(uid);
      email = userRecord.email || "";
      phone = userRecord.phoneNumber || "";
      logger.info("backfillBookingContactInfo: auth lookup ok", {
        uid,
        hasEmail: Boolean(email),
        hasPhone: Boolean(phone),
      });
    } catch (e) {
      logger.error("backfillBookingContactInfo: auth lookup failed", {
        uid,
        error: String(e),
      });
    }

    const db = admin.firestore();
    let updatedEmail = 0;
    let updatedPhone = 0;
    let errors = 0;

    for (const bookingId of bookingIds) {
      try {
        const bookingRef = db.collection("BookingRequests").doc(bookingId);
        const bookingDoc = await bookingRef.get();

        if (!bookingDoc.exists) {
          logger.warn("backfillBookingContactInfo: booking not found", {
            bookingId,
          });
          continue;
        }

        const bookingData = bookingDoc.data() || {};

        // Verify caller is the guest (userId) or host (hostId)
        if (bookingData.userId !== uid && bookingData.hostId !== uid) {
          logger.warn(
            "backfillBookingContactInfo: caller not authorized",
            {bookingId, uid},
          );
          continue;
        }

        const updateMap = {};

        // Only update fields that look encrypted (iv:ciphertext format)
        if (
          email &&
          typeof bookingData.userEmail === "string" &&
          bookingData.userEmail.includes(":") &&
          bookingData.userEmail.length > 20
        ) {
          updateMap.userEmail = email;
          updatedEmail++;
        }

        if (
          phone &&
          typeof bookingData.userPhone === "string" &&
          bookingData.userPhone.includes(":") &&
          bookingData.userPhone.length > 20
        ) {
          updateMap.userPhone = phone;
          updatedPhone++;
        }

        if (Object.keys(updateMap).length > 0) {
          await bookingRef.update(updateMap);
          logger.info("backfillBookingContactInfo: updated", {
            bookingId,
            fields: Object.keys(updateMap),
          });
        }
      } catch (e) {
        logger.error("backfillBookingContactInfo: error", {
          bookingId,
          error: String(e),
        });
        errors++;
      }
    }

    logger.info("backfillBookingContactInfo: done", {
      uid,
      updatedEmail,
      updatedPhone,
      errors,
    });

    return {updatedEmail, updatedPhone, errors};
  },
);
