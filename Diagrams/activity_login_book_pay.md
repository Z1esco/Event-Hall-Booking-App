# Activity 1: User Login, Book & Payment Flow

> **Notation:** UML Activity Diagram (Object Management Group, 2017)
> **Reference:** Object Management Group. (2017). *OMG Unified Modeling Language (OMG UML), Version 2.5.1*. OMG Document Number formal/2017-12-05.

### Mermaid Source

```mermaid
flowchart TD
  %% Swimlanes
  subgraph UserLane [User]
    direction TB
    U1([Start])
    U2{Has account?}
    U3[Enter email + password]
    U4[Register: name, email, password]
    U5[Approve Google OAuth consent]
    U6[Browse / Search Halls]
    U7[Select Hall & View Details]
    U8[Fill Booking Form: dates, guests, event type]
    U9[Submit Booking Request]
    U10{Request approved?}
    U11[Upload Payment Receipt]
    U12[Receive Confirmation]
    U13([End])
  end

  subgraph AppLane [App - Flutter Client]
    direction TB
    A1[Show sign-in / sign-up screen]
    A2[Call signInWithEmailAndPassword]
    A3[Call registerWithEmailAndPassword]
    A4[Call signInWithGoogle]
    A5[Encrypt PII fields]
    A6[Store user profile in Firestore]
    A7[Check email verification]
    A8[Redirect to Home]
    A9[Display hall listings]
    A10[Show hall details + availability calendar]
    A11[Validate + sanitize inputs]
    A12[Create booking request in Firestore]
    A13[Display request status]
    A14[Upload receipt image to Storage]
    A15[Encrypt receipt metadata]
    A16[Create PaymentReceipt record]
    A17[Display booking confirmation]
  end

  subgraph FirebaseLane [Firebase Backend]
    direction TB
    F1[Firebase Auth: verify credentials]
    F2[Firebase Auth: create user]
    F3[Firebase Auth: send email verification]
    F4[Firebase Auth: Google OAuth token exchange]
    F5[Firestore: initialize user doc]
    F6[Firestore: query HallList]
    F7[Firestore: write BookingRequests doc]
    F8[Firestore: update HallList unavailableDates]
    F9[Firestore: stream BookingRequests]
    F10[Firestore: write PaymentReceipts doc]
    F11[Firestore TRANSACTION: complete booking]
    F12[Firestore: update HallList bookedDates]
  end

  subgraph HostLane [Host]
    direction TB
    H1[View incoming booking requests]
    H2{Review request details}
    H3[Approve request]
    H4[Reject request + reason]
    H5[View pending payment receipts]
    H6{Receipt authentic?}
    H7[Verify receipt - confirm payment]
    H8[Reject receipt + reason]
  end

  %% Auth flows
  U1 --> A1 --> U2
  U2 -->|Sign up| U4 --> A3 --> F2 --> F3 --> F5 --> A5 --> A6 --> A8
  U2 -->|Sign in| U3 --> A2 --> F1
  U2 -->|Google| U5 --> A4 --> F4
  F1 --> A7 -->|verified| A8
  F4 --> A7 -->|verified| A8

  %% Booking flows
  A8 --> U6 --> A9 --> F6 --> U7
  U7 --> U8 --> A11 --> U9
  U9 --> A12 --> F7 --> F8 --> A13
  A13 --> H1 --> H2
  H2 -->|approve| H3 --> F9 --> A13
  H2 -->|reject| H4 --> F9 --> A13

  A13 --> U10
  U10 -->|approved| U11
  U10 -->|rejected| U13

  %% Payment flows
  U11 --> A14 --> A15 --> A16 --> F10
  F10 --> H5 --> H6
  H6 -->|valid| H7 --> F11 --> F12 --> A17 --> U12 --> U13
  H6 -->|invalid| H8 --> A13 --> U13
```

---
*Reference: Object Management Group. (2017). OMG Unified Modeling Language (OMG UML), Version 2.5.1.*
