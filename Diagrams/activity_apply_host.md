# Activity 3: Apply to Be Host

> **Notation:** UML Activity Diagram (Object Management Group, 2017)
> **Reference:** Object Management Group. (2017). *OMG Unified Modeling Language (OMG UML), Version 2.5.1*. OMG Document Number formal/2017-12-05.

### Mermaid Source

```mermaid
flowchart TD
  %% Swimlanes
  subgraph UserLane [User]
    direction TB
    U1([Start])
    U2[Navigate to Apply as Host]
    U3[Fill application form: business details, ID documents]
    U4[Submit application]
    U5{Application approved?}
    U6[Receive approval notification]
    U7[Switch to Host Mode]
    U8([End])
    U9[Receive rejection notification]
  end

  subgraph AppLane [App - Flutter Client]
    direction TB
    A1[Display application form]
    A2[Validate + sanitize inputs]
    A3[Encrypt sensitive data: email, phone, biz reg]
    A4[Upload ID documents to Storage]
    A5[Create HostApplication record]
    A6[Update user hostStatus: pending]
    A7[Display status updates]
    A8[Call promoteToHost Cloud Function]
  end

  subgraph FirebaseLane [Firebase Backend]
    direction TB
    F1[Firestore: write HostApplications doc]
    F2[Firestore: update users doc hostStatus]
    F3[Cloud Function: autoApproveHost triggered]
    F4{Email verified?}
    F5{ID doc or ML verification?}
    F6[Admin SDK: set custom claim isHost]
    F7[Firestore: approve application]
    F8[Firestore: set user role=host, isHost=true]
    F9[Firestore: reject application]
    F10[Needs admin review]
  end

  subgraph AdminLane [Platform Admin]
    direction TB
    A1_1[View pending applications]
    A2_1[Review application details]
    A3_1{Approve or reject?}
    A4_1[Approve - activate host]
    A5_1[Reject - with reason]
  end

  %% Flows
  U1 --> U2 --> A1 --> U3 --> A2 --> A3 --> A4 --> U4
  U4 --> A5 --> F1 --> F2
  F2 --> F3 --> F4

  F4 -->|not verified| F9 --> A7 --> U9 --> U8
  F4 -->|verified| F5

  F5 -->|passed| F6 --> F7 --> F8 --> A7 --> U5
  F5 -->|missing| F10

  F10 --> A1_1 --> A2_1 --> A3_1
  A3_1 -->|approve| A4_1 --> F6 --> F7 --> F8 --> A7 --> U5
  A3_1 -->|reject| A5_1 --> F9 --> A7 --> U9 --> U8

  U5 -->|yes| U6 --> U7 --> U8
  U5 -->|no| U9 --> U8
```

---
*Diagram generated from Halla codebase analysis. Reference: Object Management Group. (2017). OMG Unified Modeling Language (OMG UML), Version 2.5.1.*
