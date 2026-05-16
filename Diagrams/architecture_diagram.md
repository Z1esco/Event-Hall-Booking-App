# Halla — Architecture Diagram

> **Notation:** Layered Architecture (Buschmann et al., 1996)
> **Reference:** Buschmann, F., Meunier, R., Rohnert, H., Sommerlad, P., & Stal, M. (1996). *Pattern-Oriented Software Architecture, Volume 1: A System of Patterns*. John Wiley & Sons.

### Mermaid Source

```mermaid
flowchart TD
  subgraph Client [Flutter Client]
    App["`**Mobile / Web App**`"]
  end

  subgraph Backend [Firebase Backend]
    Auth["`**Authentication**
    Email/Password + Google OAuth`"]
    Functions["`**Cloud Functions**
    Host approval, encryption seed`"]
    Firestore["`**Firestore**
    Users, HallList, Bookings,
    Payments, Messages`"]
    Storage["`**Storage**
    Images & Documents`"]
  end

  subgraph External [External]
    Google(("`**Google OAuth**`"))
  end

  User(("`**User**`")) --> App
  Host(("`**Host**`")) --> App
  Admin(("`**Admin**`")) --> App

  App --> Auth
  App --> Functions
  App --> Firestore
  App --> Storage

  Auth --> Google
  Functions --> Firestore
  Functions --> Auth
```

---
*Reference: Buschmann, F. et al. (1996). Pattern-Oriented Software Architecture, Volume 1.*
