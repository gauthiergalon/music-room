# Music Room

Real-time collaborative music room application.

## Architecture

```
music-room/
├── server/           # REST API + WebSocket (Rust + Axum)
├── client/           # Flutter app (Android, iOS, web, Linux, Windows)
└── docker-compose.yaml
```

## Technologies

### Backend
- **Rust** with [Axum](https://github.com/tokio-rs/axum) for REST API and WebSocket
- **PostgreSQL** for data persistence
- **JWT** for authentication
- **Google Sign-In** (ID tokens verified against Google's public keys)
- **Jamendo API** for music: a free catalogue of independent music under Creative Commons licences

### Mobile
- **Flutter** for iOS, Android, and Web

## Prerequisites

- Docker and Docker Compose
- Rust (via rustup), only to run the backend outside Docker
- Flutter SDK

## Configuration

Copy `.env.example` to `.env` and fill it in:

```bash
cp .env.example .env
```

#### Database
| Variable | Description |
|----------|-------------|
| `DATABASE_URL` | PostgreSQL connection URL |
| `POSTGRES_USER` | PostgreSQL username |
| `POSTGRES_PASSWORD` | PostgreSQL password |
| `DB_MAX_CONNECTIONS` | Size of the connection pool (default `10`) |

#### Authentication
| Variable | Description |
|----------|-------------|
| `JWT_SECRET` | Secret key for signing JWT tokens |
| `GOOGLE_CLIENT_ID` | Google OAuth client ID the mobile app signs in with |
| `GOOGLE_JWKS_URL` | Where Google's signing keys are fetched (default: Google's endpoint) |
| `AUTH_RATE_LIMIT_PER_MINUTE` | Requests per client and per minute on login, register and password reset (default `30`, `0` disables) |

#### Music (Jamendo)
Jamendo is free for non-commercial use: create an application on
https://devportal.jamendo.com to get a Client ID.

| Variable | Description |
|----------|-------------|
| `JAMENDO_CLIENT_ID` | Client ID of the Jamendo application (required) |
| `JAMENDO_AUDIO_FORMAT` | Audio streamed to the apps, chosen at deployment: `mp32` (MP3 ~192 kbps, the default) or `flac` (lossless, several times heavier, exact seeking) |
| `JAMENDO_API_URL` | Jamendo API base URL (default `https://api.jamendo.com/v3.0`), to point at a stand-in |

#### Email / SMTP
| Variable | Description |
|----------|-------------|
| `SMTP_HOST` | SMTP server host (default `localhost`) |
| `SMTP_PORT` | SMTP port (default `1025` without TLS, the standard port otherwise) |
| `SMTP_SECURITY` | `none` (default, for Mailhog), `starttls` or `tls` |
| `SMTP_USERNAME` / `SMTP_PASSWORD` | Credentials, if the server needs them |
| `SMTP_FROM` | Sender address |
| `PUBLIC_URL` | Address users reach the backend at (default `http://localhost:3000`). The email links (confirm the email, reset the password) open pages the backend serves, so it must be reachable from the device the email is read on: the public address in production, the machine's LAN address to test from a phone |

#### Email links
The emails link to pages the backend serves (`<PUBLIC_URL>/confirm-email`,
`/reset-password`), which work in any browser. On Android they also offer
"Open in the Music Room app", a `musicroom://` link Chrome hands to the app.
- Emails read on the machine running the backend (Mailhog at
  http://localhost:8025): the default `PUBLIC_URL` works.
- Emails opened on a phone: set `PUBLIC_URL` to the machine's LAN address,
  the same as `BACKEND_URL` in `client/.env`.

#### Other
| Variable | Description |
|----------|-------------|
| `PORT` | Port the backend listens on (default `3000`) |
| `CORS_ALLOWED_ORIGINS` | Comma-separated allowed origins; unset or `*` allows any |

## Running

### With Docker Compose (recommended)

```bash
docker compose up --build
```

Inside Compose the backend reaches the other services by their service name, so
`.env` must use `postgres` and `mailhog` as hosts (see
`.env.example`).

Available services:
- **Backend**: http://localhost:3000
- **Swagger UI**: http://localhost:3000/swagger-ui
- **PostgreSQL**: localhost:5432
- **Mailhog** (email testing): http://localhost:8025

The backend applies the SQL migrations in `server/migrations/` when it starts,
on a fresh database as well as on an existing one. To change the schema, add a
new numbered file; never edit a migration that has already been applied.

### Local Backend

```bash
cd server
cargo run
```

### Mobile

```bash
cd client
cp .env.example .env   # backend URL and Google client ID
flutter pub get
flutter run
```

A release APK is signed with the debug key unless `mobile/android/key.properties`
exists (see the comment in `mobile/android/app/build.gradle.kts`).

## Tests

### Backend

The tests need a PostgreSQL server; each test creates its own database on it.

```bash
cd server
DATABASE_URL=postgres://user:password@localhost:5432/postgres cargo test
```

SQL queries are checked at compile time. After changing a query, refresh the
metadata used by offline builds (Docker image, CI) and commit the result:

```bash
cargo install sqlx-cli --no-default-features --features postgres,rustls
cargo sqlx prepare -- --all-targets
```

### Mobile

```bash
cd client
flutter analyze
flutter test
```

### Load test

How many people can use the Playlist Editor and the Control Delegation at
the same time, on a backend capped like a 2 vCPU / 2 GB server. Method,
success criteria and results: [loadtest/README.md](loadtest/README.md).

```bash
cd loadtest
./run.sh        # live charts on http://localhost:5665
```

## Backend Structure

```
server/src/
├── handlers/     # HTTP/WebSocket handlers
├── models/       # Data models
├── repositories/ # Data access
├── services/     # Business logic
├── dtos/         # Data Transfer Objects
├── routes/       # Route definitions
├── middleware/   # Authentication, request logging, rate limiting
├── ws/           # WebSocket connections and room presence
└── validation.rs # Normalisation of usernames, emails and passwords
```

## Rooms and playback

- The database decides whether a room exists; the server only keeps in memory
  who is connected to it.
- A room is closed when its owner deletes it, creates another one, stays
  disconnected for more than 30 seconds, or when nobody controls it for two hours.
- The server stamps every playback change with its own clock and numbers each
  room state, so clients stay in sync whatever their local clock says.
- When the queue is not empty and nothing is playing, the next track starts by
  itself.
- Tracks are full files from Jamendo (MP3 or FLAC, see `JAMENDO_AUDIO_FORMAT`),
  which the apps and browsers load straight from Jamendo's servers.

## API

Swagger documentation is available at `/swagger-ui` once the backend is running.
The WebSocket protocol is described in `server/src/dtos/ws.rs`.
