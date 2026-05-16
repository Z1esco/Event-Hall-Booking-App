# Halla — Data-Flow Diagram

> **Notation:** Gane & Sarson (Gane & Sarson, 1979)
> **Reference:** Gane, C. & Sarson, T. (1979). *Structured Systems Analysis: Tools and Techniques*. Prentice-Hall.

### Mermaid Source (Level 1 DFD)

```mermaid
flowchart TD
  %% External Entities
  User(("`**User**`"))
  Host(("`**Host**`"))
  Admin(("`**Admin**`"))
  GoogleOAuth(("`**Google OAuth**`"))

  %% Processes
  P1["`**1.0** Authentication & Session`"]
  P2["`**2.0** Hall Management`"]
  P3["`**3.0** Booking Request`"]
  P4["`**4.0** Payment & Receipt`"]
  P5["`**5.0** Host Application`"]
  P6["`**6.0** Messaging & Notification`"]

  %% Data Stores
  DS1[/"`D1: users`"\]
  DS2[/"`D2: HallList`"\]
  DS3[/"`D3: BookingRequests`"\]
  DS4[/"`D4: PaymentReceipts`"\]
  DS5[/"`D5: HostApplications`"\]
  DS6[/"`D6: HostConversations`"\]
  DS7[/"`D7: messages`"\]
  DS8[/"`D8: SystemLogs`"\]
  DS9[/"`D9: Firebase Storage`"\]

  %% User flows
  User -->|"login credentials"| P1
  User -->|"search query, category filter"| P2
  User -->|"booking request data"| P3
  User -->|"receipt image + transaction details"| P4
  User -->|"host application form + documents"| P5
  User -->|"chat messages"| P6

  %% Host flows
  Host -->|"login credentials"| P1
  Host -->|"hall creation/update data"| P2
  Host -->|"approve/reject booking decision"| P3
  Host -->|"verify/reject receipt"| P4
  Host -->|"chat messages"| P6

  %% Admin flows
  Admin -->|"approve/reject host application"| P5

  %% Google OAuth
  GoogleOAuth -->|"OAuth identity assertion"| P1

  %% Process-to-DataStore flows
  P1 -->|"create/read user profile"| DS1
  P2 -->|"CRUD hall records"| DS2
  P2 -->|"read hall images"| DS9
  P3 -->|"CRUD booking requests"| DS3
  P3 -->|"read/update hall availability"| DS2
  P4 -->|"CRUD payment receipts"| DS4
  P4 -->|"upload receipt image"| DS9
  P4 -->|"update booking payment status"| DS3
  P5 -->|"CRUD host applications"| DS5
  P5 -->|"update user role/hostStatus"| DS1
  P5 -->|"upload ID documents"| DS9
  P6 -->|"read/write conversations & messages"| DS6
  P6 -->|"read/write messages"| DS7

  %% All processes log to SystemLogs
  P1 -.->|"log auth events"| DS8
  P2 -.->|"log hall events"| DS8
  P3 -.->|"log booking events"| DS8
  P4 -.->|"log payment events"| DS8
  P5 -.->|"log host events"| DS8
```

---
*Reference: Gane, C. & Sarson, T. (1979). Structured Systems Analysis: Tools and Techniques.*
