# Race Condition Fix Plan: Atomic Booking Slot Claiming

## Root Cause

The test script [`halla-race-test.py`](/Users/ahilm/Downloads/Zul/APP/halla-race-test.py) and the Flutter app both write **directly to Firestore** to create `BookingRequest` documents, bypassing the `claimBookingSlot` Cloud Function.

The Firestore security rule `isDateSlotAvailable()` at [`firestore.rules:40`](c:/Users/ahilm/flutter/HallBooker/eventbookingapp/firestore.rules:40) reads `HallList.bookedDates` to check date availability, but this check is **non-atomic** — it is a classic **TOCTOU (Time-of-check to Time-of-use)** race condition:

1. 20 concurrent requests all read `HallList` at roughly the same time
2. All 20 see the date as available (none have committed yet)
3. All 20 pass the security rule check
4. All 20 create documents → 20/20 succeed

The `claimBookingSlot` Cloud Function at [`functions/index.js:323`](c:/Users/ahilm/flutter/HallBooker/eventbookingapp/functions/index.js:323) **already contains a correct atomic implementation** using `db.runTransaction()`, but it is **never called** by either the Flutter app or the test script.

## Fix Steps

### Step 1 — Lock Firestore Security Rules

**File:** [`firestore.rules`](c:/Users/ahilm/flutter/HallBooker/eventbookingapp/firestore.rules)

Change `BookingRequests.create` from:
```
allow create: if isSignedIn() && ... isDateSlotAvailable(...);
```
to:
```
allow create: if false;
```

This blocks ALL direct client-side writes to `BookingRequests`. Only the Admin SDK (Cloud Functions) can create documents here.

### Step 2 — Route Flutter App Through `claimBookingSlot`

**File:** [`lib/services/booking_request_service.dart`](c:/Users/ahilm/flutter/HallBooker/eventbookingapp/lib/services/booking_request_service.dart)

Modify `createRequest()` to call the `claimBookingSlot` Cloud Function via `FirebaseFunctions.instance.httpsCallable('claimBookingSlot')` instead of writing directly to Firestore.

Remove the redundant non-atomic `FieldValue.arrayUnion(datesToBlock)` lines (106-110) since the function handles `bookedDates` atomically.

### Step 3 — Update Test Script to Call Cloud Function

**File:** [`halla-race-test.py`](/Users/ahilm/Downloads/Zul/APP/halla-race-test.py)

Change from POSTing to the Firestore REST API:
```
POST https://firestore.googleapis.com/v1/projects/{project}/databases/(default)/documents/BookingRequests
```

To calling the callable function URL:
```
POST https://callable-{region}-{project}.cloudfunctions.net/claimBookingSlot
```

Payload changes from Firestore document structure to `{"data": { "hallId": "...", "requestedDates": [...], "bookingData": {...} }}`.

### Step 4 — Deploy
```bash
firebase deploy --only functions
firebase deploy --only firestore:rules
```

## How Atomicity Works After Fix

1. 20 concurrent requests call `claimBookingSlot` Cloud Function
2. Each function invocation starts a Firestore `runTransaction()`
3. Only **one transaction** commits first — it reads `HallList`, sees date is available, atomically updates `bookedDates` + creates `BookingRequest` → **success**
4. The other 19 transactions read `HallList`, find the date is now in `bookedDates` → **rejected with "date already booked"**

## Expected Test Result
```
[*] Firing 20 concurrent requests for Hall: vpe8mKJBVyUBelic2jP2

[+] Results in X.XXs:
----------------------------------------
Successful Bookings: 1
Rejected Bookings:   19
----------------------------------------
```
