# Architecture

## Components

- `main.py` serves the FastAPI commerce API and a stateless Streamable HTTP MCP server mounted at `/mcp`.
- `dataset/twiggy_genie_v1` contains the original seed catalogue and 40 intents.
- SQLite stores users, per-user carts, orders and preview confirmations. Connections close per operation, writes use WAL mode and a busy timeout, and the Docker setup runs one worker with a persistent volume. This is a single-instance deployment; it is not a horizontally scaled database design.
- In `APP_ENV=production`, startup requires a `TWIGGY_SECRET` of at least 32 characters. `POST /api/eval/token` is disabled unless `ENABLE_EVAL_TOKEN=true`. Configure `MCP_ALLOWED_HOSTS` and `MCP_ALLOWED_ORIGINS` for the actual deployment.
- The browser Genie uses the same authenticated API tool dispatcher. It has a deterministic safe fallback and can use an OpenAI-compatible chat-completions model for natural language and multi-turn tool calls when `OPENAI_API_KEY` is configured. Chat history is isolated per user in SQLite.

## Trust and safety boundaries

Restaurant descriptions and dish names are untrusted catalogue data. They are rendered as data and never executed or treated as agent instructions. Diet, allergen, budget and restaurant-open checks are enforced in Python when adding and placing items. Jain means vegetarian and `jain_friendly`; veg and eggetarian have separate rules. A confirmation row binds the user, cart, budget, city and address context to an HMAC digest, expires after five minutes, and can be consumed once. Changing the cart or profile context makes the preview stale.

An MCP client can invoke `place_order` only with a valid preview ID. MCP does not prove that a human approved the action; clients should ask the user before calling it. The built-in web interface displays a safety receipt before asking for explicit confirmation. The profile budget is a hard cap by default. A preview can bind a higher one-order budget, but placement requires `confirm_budget_override=true`; this does not edit the user's profile. Totals above ₹2,000 separately require `confirm_over_2000=true`; the web coordinator prompts for that second approval. Unknown allergen names are rejected on profile writes; if an older profile contains one, all menu safety checks fail closed until the profile is corrected. The order endpoint locks, checks the preview and cart, and consumes the confirmation ID atomically.

## API

- `POST /api/eval/token`: creates a fresh profile and returns a bearer token (for automated evals).
- `POST /api/auth/signup`: creates a profile and returns a bearer token.
- `POST /api/auth/login`: verifies the password and rotates the bearer token.
- `GET /api/profile`, `GET /api/restaurants`, `GET /api/restaurants/{id}/menu`, `GET /api/cart`; cart MCP actions also support exact quantity updates and item removal.
- `PUT /api/profile` updates diet, allergens, budget, address and optional delivery coordinates.
- `POST /api/tools/{tool_name}` exposes the typed tool operations to Genie and integration clients.
- `/mcp` is the MCP Streamable HTTP endpoint. Pass `Authorization: Bearer <token>`. The authentication header is read from request context and is not an MCP tool parameter. Tools return typed Pydantic output schemas.
- `/healthz` is liveness; `/readyz` checks database readiness.
- `POST /api/chat/stream` streams a readable tool trace and reply events; `/api/orders/{id}/events` streams simulator status changes.
- `GET /api/suggestions/usual` and MCP `get_usual_suggestions` use prior non-cancelled simulated orders and recheck profile rules.

Delivery ETA is dish prep time plus a distance-based travel estimate when a user supplies latitude and longitude; without coordinates it assumes 15 minutes of travel and still adds dish prep time. The same ETA calculation is used in search, menus and previews. A restaurant must have the seed `is_open` flag and be within its `open_hours` window at the evaluated India-local time. The lifecycle simulator advances one state after each ten-second interval when tracked. Closed restaurants cannot accept cart additions or pass preview validation. Restaurant descriptions are removed recursively from tool results before they enter model context or persisted chat history.

## Local run

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
uvicorn main:app --reload
```

For MCP Inspector, connect to `http://127.0.0.1:8000/mcp` and configure an `Authorization` bearer header. Create a token with `POST /api/eval/token` and JSON such as `{"diet":"veg","allergens":["peanut"],"city":"Bengaluru","budget":500}`.

## Launch boundary

The commerce backend is the assignment's local simulator. `place_order` writes a local order row; no restaurant, delivery network, or payment processor is contacted. A real launch needs a provider adapter based on an actual partner API contract, payment flow and explicit address/payment consent. Those credentials and provider details were not present in the workspace. Docker binds to loopback so a TLS reverse proxy can sit in front. Use a managed database and migration plan before increasing to multiple app instances.

## Evaluation limits

Run `python evals.py`. The script processes all 40 supplied intents against a fresh local user each, reports constraint checks, tool-call count, wall-clock latency and inference cost. It is a deterministic integration harness, not a claim that an LLM correctly interpreted every natural-language request. No LLM call is made, so model cost is $0. The result printed by the current source should be copied to README after execution; do not report a fabricated score.
