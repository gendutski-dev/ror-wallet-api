# Wallet API

An internal wallet transactional API built with Ruby on Rails (API-only) and PostgreSQL.
Any entity (User, Team, Stock, or any other model) can own a wallet. Money can be deposited,
withdrawn, and transferred between wallets. Every balance change is recorded as an
append-only transaction, and **balances are never stored: they are calculated by summing
transaction records**.

## Table of contents

- [Tech stack](#tech-stack)
- [Architecture](#architecture)
- [Getting started](#getting-started)
- [Running the tests](#running-the-tests)
- [Authentication](#authentication)
- [API reference](#api-reference)
- [LatestStockPrice library](#lateststockprice-library)
- [Design decisions](#design-decisions)
- [Deploying to production](#deploying-to-production)
- [Known limitations](#known-limitations)

## Tech stack

| Item                    | Choice                                        |
| ----------------------- | --------------------------------------------- |
| Ruby / Rails            | Ruby 3.4, Rails 8.0 (`--api`)                 |
| Database                | PostgreSQL                                    |
| Tests                   | Minitest + Rails fixtures                     |
| Passwords               | `has_secure_password` (bcrypt)                |
| Session tokens          | `SecureRandom` token, SHA256 digest stored    |
| Stock price HTTP client | `Net::HTTP` (standard library, no extra gems) |
| Money                   | `decimal(20, 2)`, single currency             |

## Architecture

```
Entity (User / Team / Stock)
   | include Walletable
   v
Wallet (polymorphic owner, one wallet per owner)
   | has_many
   v
Transaction (STI)
   |- CreditTransaction    source = nil,  target = wallet   (deposit)
   |- DebitTransaction     source = wallet, target = nil    (withdraw)
   `- TransferTransaction  source != nil, target != nil     (transfer)
```

Layers:

1. **Controllers** (`app/controllers/api/v1`): authentication, params, response formatting.
2. **Service objects** (`app/services`): money operations (`Wallets::Deposit`, `Wallets::Withdraw`,
   `Wallets::Transfer`) and `Auth::Login`. Each runs inside a database transaction.
3. **Models**: validations, associations, balance calculation.
4. **`lib/latest_stock_price`**: gem-style client for the stock price API, independent of the wallet domain.

## Getting started

### Requirements

- Ruby 3.4
- PostgreSQL (the repository's Docker Compose file starts one)
- Bundler

### Setup

```bash
git clone <repository-url>
cd <repository-directory>

docker compose up -d      # starts PostgreSQL
bundle install
bin/rails db:setup        # creates the database, loads the schema, runs the seeds
bin/rails server          # http://localhost:3000
```

`config/database.yml` contains the database connection settings.

### Seed data

`db/seeds.rb` is idempotent and creates:

| Record | Details                                                             |
| ------ | ------------------------------------------------------------------- |
| Users  | `alice@example.com` (balance 1000), `bob@example.com` (balance 500) |
| Team   | `Engineering` (balance 2000)                                        |
| Stock  | `AAPL`                                                              |

The default password is `password123`. Override it with the `SEED_PASSWORD` environment variable.
The seeds print the wallet ids when they finish.

There is no sign-up endpoint. Users are created through seeds (or `bin/rails runner`, see
[production](#deploying-to-production)).

### Environment variables

| Variable                               | Used for                                                | Required                            |
| -------------------------------------- | ------------------------------------------------------- | ----------------------------------- |
| `RAPIDAPI_KEY`                         | Stock price API (see [limitations](#known-limitations)) | Only for `/stock_prices/*`          |
| `SEED_PASSWORD`                        | Password for seeded users                               | Required in production when seeding |
| `DATABASE_URL`                         | Database connection in production                       | Production                          |
| `RAILS_MASTER_KEY` / `SECRET_KEY_BASE` | Rails secrets                                           | Production                          |

## Running the tests

```bash
bin/rails test
```

| Area        | What is covered                                                                                |
| ----------- | ---------------------------------------------------------------------------------------------- |
| Models      | validations, STI rules, balance calculation                                                    |
| Services    | deposit, withdraw, transfer, idempotency, insufficient balance, rollback, concurrent transfers |
| Controllers | authentication, JSON responses, HTTP status codes, pagination                                  |
| Library     | `LatestStockPrice` with the HTTP layer stubbed (`minitest/mock`)                               |

## Authentication

Custom session tokens, no external gem and no sign-up.

1. `POST /api/v1/sessions` with email and password.
2. The API returns a random token **once**. Only its SHA256 digest is stored in `sessions.token_digest`.
3. Send it on every request: `Authorization: Bearer <token>`.
4. Tokens expire after 24 hours. `last_used_at` is updated on every request.
5. `DELETE /api/v1/sessions` deletes the current session (logout).

## API reference

Base path: `/api/v1`. All endpoints except login require the `Authorization` header.

| Method | Path                                     | Description                                          |
| ------ | ---------------------------------------- | ---------------------------------------------------- |
| POST   | `/sessions`                              | Log in, returns a token                              |
| DELETE | `/sessions`                              | Log out                                              |
| GET    | `/wallets/:id`                           | Wallet details and balance                           |
| GET    | `/wallets/:id/transactions`              | Transaction history (`?page=1&per_page=20`, max 100) |
| POST   | `/wallets/:id/deposit`                   | Credit a wallet                                      |
| POST   | `/wallets/:id/withdraw`                  | Debit a wallet                                       |
| POST   | `/transfers`                             | Transfer between two wallets                         |
| GET    | `/stock_prices/price?symbol=AAPL`        | Latest price for one symbol                          |
| GET    | `/stock_prices/prices?symbols=AAPL,MSFT` | Latest prices for several symbols                    |
| GET    | `/stock_prices/price_all`                | Latest prices for all symbols                        |

User, Team, and Stock wallets are all reached through the same `/wallets/:id` endpoints.

### Examples

```bash
# Log in
curl -s -X POST http://localhost:3000/api/v1/sessions \
  -H 'Content-Type: application/json' \
  -d '{"email":"alice@example.com","password":"password123"}'
# => {"data":{"token":"...","expires_at":"...","user":{"id":1,"name":"Alice","email":"alice@example.com"}}}

TOKEN=<token from above>
AUTH="Authorization: Bearer $TOKEN"

# Wallet and balance
curl -s http://localhost:3000/api/v1/wallets/1 -H "$AUTH"
# => {"data":{"id":1,"owner_type":"User","owner_id":1,"balance":"1000.00"}}

# Deposit
curl -s -X POST http://localhost:3000/api/v1/wallets/1/deposit \
  -H "$AUTH" -H 'Content-Type: application/json' \
  -d '{"amount":"100.00","description":"Top up","reference":"dep-001"}'

# Withdraw
curl -s -X POST http://localhost:3000/api/v1/wallets/1/withdraw \
  -H "$AUTH" -H 'Content-Type: application/json' \
  -d '{"amount":"25.50","description":"Cash out"}'

# Transfer
curl -s -X POST http://localhost:3000/api/v1/transfers \
  -H "$AUTH" -H 'Content-Type: application/json' \
  -d '{"source_wallet_id":1,"target_wallet_id":2,"amount":"50.00","reference":"tr-001"}'

# History
curl -s "http://localhost:3000/api/v1/wallets/1/transactions?page=1&per_page=20" -H "$AUTH"
```

Send `amount` as a **string** (`"100.00"`). JSON numbers are parsed as floats and can lose precision.
Amounts must be greater than zero with at most 2 decimal places. Amounts in responses are strings
too (`"150000.00"`).

### Response format

Success:

```json
{ "data": {} }
```

Transaction list responses also include `meta`:

```json
{ "data": [], "meta": { "page": 1, "per_page": 20, "total": 42 } }
```

Error:

```json
{ "error": { "code": "insufficient_balance", "message": "...", "details": {} } }
```

### HTTP status codes

| Code | Meaning                                                                   |
| ---- | ------------------------------------------------------------------------- |
| 200  | Success, or an idempotent replay of an existing transaction               |
| 201  | New transaction (or session) created                                      |
| 401  | Missing, invalid, or expired token; wrong credentials                     |
| 404  | Wallet or resource not found                                              |
| 409  | `reference` already used with different parameters (`reference_conflict`) |
| 422  | Validation failed, missing parameter, or insufficient balance             |
| 502  | The stock price API could not be reached or rejected the request          |

### Idempotency

`deposit`, `withdraw`, and `transfer` accept an optional `reference` (a unique string chosen by the client).

- Same `reference` and same parameters: the existing transaction is returned with `200`, no new record.
- Same `reference` but different parameters: `409 reference_conflict`.
- Two simultaneous requests with the same `reference` are resolved by a unique database index.

## LatestStockPrice library

Located in `lib/latest_stock_price/`, structured like a gem:

```
lib/
  latest_stock_price.rb
  latest_stock_price/
    version.rb
    configuration.rb
    client.rb
    errors.rb
```

```ruby
LatestStockPrice.configure { |c| c.api_key = ENV["RAPIDAPI_KEY"] }

client = LatestStockPrice::Client.new
client.price("AAPL")
client.prices(%w[AAPL MSFT])
client.price_all
```

Errors: `LatestStockPrice::Error` (base), `ConnectionError`, `ApiError`, `AuthenticationError`.
The controller maps all of them to `502 stock_price_unavailable`.

The library is excluded from Zeitwerk autoloading (`config.autoload_lib(ignore: ...)`) and loaded
explicitly by `config/initializers/latest_stock_price.rb`.

## Design decisions

- **Balance is calculated, not stored.** `balance = SUM(incoming) - SUM(outgoing)`. There is no
  `balance` column that could drift out of sync with the transactions.
- **STI for transactions.** Credit, debit, and transfer share one table. Database `CHECK`
  constraints enforce `amount > 0` and the source/target rules for each type, in addition to
  model validations.
- **Append-only ledger.** Transactions are never updated or deleted by the application;
  corrections are new transactions.
- **ACID and concurrency.** Withdraw and transfer run inside a database transaction. The involved
  wallets are locked with `SELECT ... FOR UPDATE`, ordered by id to avoid deadlocks, and the balance
  is checked after the lock is held, so two concurrent withdrawals cannot overdraw a wallet.
- **Idempotency via `reference`**, backed by a partial unique index.
- **Money as `decimal(20, 2)`** (BigDecimal), never Float. One currency only.
- **Own authentication.** Tokens are random and high-entropy, stored as SHA256 digests, so a
  database leak does not expose usable tokens.

## Deploying to production

These steps assume a container-based deployment using the Dockerfile generated by Rails 8
(`Dockerfile` in the project root). Check the details against your own `Dockerfile` and
`config/deploy.yml`.

### 1. Prerequisites

- A PostgreSQL database (managed or self-hosted). Row-level locking is what protects balances, so
  PostgreSQL is required.
- HTTPS in front of the app. Bearer tokens must never travel over plain HTTP. Make sure
  `config.force_ssl` (and `config.assume_ssl` when TLS is terminated by a proxy) is enabled in
  `config/environments/production.rb`.

### 2. Environment variables

| Variable                               | Description                                                                  |
| -------------------------------------- | ---------------------------------------------------------------------------- |
| `RAILS_ENV=production`                 | Set by the Rails Dockerfile                                                  |
| `RAILS_MASTER_KEY`                     | Decrypts `config/credentials.yml.enc` (or provide `SECRET_KEY_BASE` instead) |
| `DATABASE_URL`                         | e.g. `postgres://user:password@host:5432/wallet_api_production`              |
| `RAPIDAPI_KEY`                         | Only if the stock price endpoints are used                                   |
| `RAILS_LOG_LEVEL`                      | Optional, default `info`                                                     |
| `WEB_CONCURRENCY`, `RAILS_MAX_THREADS` | Optional Puma tuning; keep the DB pool size at least `RAILS_MAX_THREADS`     |

Keep secrets in your platform's secret store, never in the repository.

### 3. Build and run

```bash
docker build -t wallet-api .

docker run -d --name wallet-api -p 80:80 \
  -e RAILS_MASTER_KEY=... \
  -e DATABASE_URL=postgres://... \
  -e RAPIDAPI_KEY=... \
  wallet-api
```

The generated Dockerfile's entrypoint runs `db:prepare` when the container starts the server, so
migrations are applied on boot. If you prefer explicit control, run it as a release step before
switching traffic:

```bash
docker run --rm -e RAILS_MASTER_KEY=... -e DATABASE_URL=... wallet-api bin/rails db:prepare
```

Rails 8 also ships with [Kamal](https://kamal-deploy.org). If you use it, fill in
`config/deploy.yml` (server, registry, secrets) and run `bin/kamal setup` once, then
`bin/kamal deploy` for each release.

### 4. Create the first users

There is no sign-up, so create accounts explicitly. Do **not** use the demo seeds with default
credentials in production.

```bash
docker exec -it wallet-api bin/rails runner '
  User.create!(name: "Admin", email: "admin@example.com", password: ENV.fetch("NEW_USER_PASSWORD"))
'
```

(Pass `-e NEW_USER_PASSWORD=...` to `docker exec`.) The wallet is created automatically.
If you do want to run the seeds, `SEED_PASSWORD` is mandatory in production; the seeds abort without it.

### 5. Verify the deployment

```bash
curl -i https://your-host/up                      # health check, expect 200
curl -s -X POST https://your-host/api/v1/sessions \
  -H 'Content-Type: application/json' \
  -d '{"email":"admin@example.com","password":"..."}'
```

Use `/up` as the load balancer / orchestrator health check.

### 6. Operations checklist

- **Back up PostgreSQL** regularly and test restores. The `transactions` table is the source of
  truth for every balance.
- **Scaling:** multiple app instances are safe, because correctness relies on database locks and
  unique indexes, not on in-process state.
- **Expired sessions** are rejected but not deleted. Schedule a periodic cleanup, for example:
  `Session.where("expires_at < ?", 7.days.ago).delete_all`.
- **Rotate** `RAPIDAPI_KEY` and the Rails master key through your secret store; sessions are
  server-side, so rotating the master key does not invalidate user tokens.
- **Logs:** request parameters such as `password` are filtered by Rails by default. Confirm that
  `config/initializers/filter_parameter_logging.rb` still includes `:password` and `:token`.

## Known limitations

- **Authorization is not per wallet.** Any authenticated user can read and operate on any wallet.
  This is an internal API. Per-owner or role-based authorization would be the next step.
- **Stock price API is unverified.** The RapidAPI listing referenced by the assignment
  (`https://rapidapi.com/suneetk92/api/latest-stock-price`) could not be accessed during
  implementation, so the host, paths, and parameter names in `LatestStockPrice` could not be checked
  against its documentation. The library is tested with stubbed HTTP only. If documentation becomes
  available, adjust `LatestStockPrice::Client::ENDPOINTS` and
  `LatestStockPrice::Configuration::DEFAULT_HOST`. Without a valid `RAPIDAPI_KEY`, the stock price
  endpoints respond with `502`.
- **No rate limiting** on login or other endpoints. Put the API behind a gateway or add a rate
  limiter before exposing it publicly.
- **Single currency** and no sign-up, UI, or external payment integration.
