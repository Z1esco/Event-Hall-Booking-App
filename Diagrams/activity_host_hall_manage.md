# Activity 2: Host Create Hall & Manage Availability

> **Notation:** UML Activity Diagram (Object Management Group, 2017)
> **Reference:** Object Management Group. (2017). *OMG Unified Modeling Language (OMG UML), Version 2.5.1*. OMG Document Number formal/2017-12-05.

### Mermaid Source

```mermaid
flowchart TD
  %% Swimlanes
  subgraph HostLane [Host]
    direction TB
    H1([Start])
    H2[Sign in as Host]
    H3[Access Host Dashboard]
    H4{Create new hall or manage existing?}
    H5[Fill hall creation form]
    H6[Upload hall images]
    H7[Set location on map]
    H8[Set amenities, pricing, capacity]
    H9[Submit new hall]
    H10[View My Halls list]
    H11[Edit hall details]
    H12[Toggle hall active/inactive]
    H13[Manage availability calendar]
    H14[Block specific dates]
    H15[View booking requests for hall]
    H16([End])
  end

  subgraph AppLane [App - Flutter Client]
    direction TB
    A1[Display Host Dashboard]
    A2[Show Create Hall form]
    A3[Validate inputs: name, location, price, category]
    A4[Upload images to Storage]
    A5[Encrypt sensitive business data]
    A6[Save hall to Firestore]
    A7[Display My Halls list]
    A8[Show hall edit form]
    A9[Update hall doc in Firestore]
    A10[Show availability calendar]
    A11[Update unavailableDates]
    A12[Show booking requests for this hall]
  end

  subgraph FirebaseLane [Firebase Backend]
    direction TB
    F1[Firestore: query HallList where ownerId==uid]
    F2[Firebase Storage: store hall images]
    F3[Firestore: create HallList doc]
    F4[Firestore: update HallList doc]
    F5[Firestore: update hall isActive flag]
    F6[Firestore: update unavailableDates array]
    F7[Firestore: query BookingRequests where hallId==hid]
  end

  %% Flows
  H1 --> H2 --> A1 --> H3
  H3 --> H4

  H4 -->|Create new| H5
  H5 --> H6 --> H7 --> H8 --> H9
  H9 --> A2 --> A3 --> A4 --> A5 --> A6 --> F2 --> F3 --> A7

  H4 -->|Manage existing| H10
  H10 --> A7 --> F1 --> H11

  H11 --> A8 --> H12
  H12 -->|Edit details| A9 --> F4 --> A7
  H12 -->|Toggle active| A9 --> F5 --> A7

  H11 --> H13 --> A10 --> F6 --> H14
  H14 --> A11 --> F6

  H11 --> H15 --> A12 --> F7
```

---
*Diagram generated from Halla codebase analysis. Reference: Object Management Group. (2017). OMG Unified Modeling Language (OMG UML), Version 2.5.1.*
