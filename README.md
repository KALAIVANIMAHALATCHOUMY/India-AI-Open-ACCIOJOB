# Twiggy Genie

Twiggy Genie is a safe food commerce API and MCP server seeded with all 120 restaurants and 3,000 dishes from the supplied dataset. It supports profile-aware search, menus, carts, preview confirmations, order placement, tracking and cancellation. A small web chat demonstrates the same safety-checked tools and exposes a live cart and safety receipt.

## Run locally

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
uvicorn main:app --reload
```

Open `http://127.0.0.1:8000`. Create a demo user token:

```powershell
Invoke-RestMethod -Method Post http://127.0.0.1:8000/api/eval/token -ContentType 'application/json' -Body '{"diet":"veg","allergens":["peanut"],"city":"Bengaluru","budget":500}'
```

Paste the returned token into Genie. The required automated test contract is implemented at `POST /api/eval/token`; it creates a fresh isolated user and returns `{"token":"..."}`.

Open `http://127.0.0.1:8000/account` to create a password-backed account or sign in. Signup displays a user ID for future logins and connects the new session to Genie automatically.

For password-backed accounts, call `POST /api/auth/signup` with the same profile fields plus a password of at least 12 characters. The response includes a `user_id` and bearer token. To sign back in, call `POST /api/auth/login` with `{"user_id":"...","password":"..."}`; it returns a fresh bearer token and invalidates the previous one. Passwords use salted PBKDF2 hashes. Bearer tokens are hashed at rest, expire, and login attempts are limited. `/api/eval/token` remains the token-only path for automated evaluation and returns exactly `{"token":"..."}`.

Genie uses a safe deterministic coordinator by default. To enable natural-language tool calling, set `OPENAI_API_KEY` and optionally `GENIE_MODEL` (default `gpt-4o-mini`) and `OPENAI_BASE_URL` (default OpenAI API base URL) before starting the server. Any compatible chat-completions provider can be used. No API key is bundled, so without one the app stays usable with the fallback coordinator.

## MCP

The Streamable HTTP MCP endpoint is `http://127.0.0.1:8000/mcp`. In MCP Inspector, add an `Authorization: Bearer <token>` request header. Tools: `search_restaurants`, `get_menu`, `add_to_cart`, `update_cart_item`, `swap_cart_item`, `remove_from_cart`, `view_cart`, `preview_order`, `place_order`, `track_order`, `cancel_order`, and `get_usual_suggestions`. MCP tools have typed input and output models; authentication comes from the bearer header, not a tool argument. `place_order` atomically consumes a fresh, single-use confirmation ID from `preview_order` only after all checks pass.

## Safety behavior

Backend code blocks allergens, diet mismatches, over-budget carts and closed restaurants. It rechecks those rules at preview and placement. Unknown allergens are rejected because the catalogue cannot establish safety for them; legacy profiles containing unknown allergens fail closed. Restaurant descriptions are excluded from model tool results and chat history. Preview IDs expire after five minutes and bind to the user's cart, profile and one-order budget; placement checks and consumes the ID in one locked transaction. The saved profile budget is the default hard cap. A user can request a higher `one_order_budget` for one cart/order; the preview labels it and `place_order` requires `confirm_budget_override=true`. This does not change the profile. Totals above ₹2,000 need a separate `confirm_over_2000=true`; Genie asks for these approvals in separate turns. Restaurant availability requires the seed `is_open` flag and, when evaluated at a supplied or current India-local time, its `open_hours` window. For distance-based ETA, include `lat` and `lng` on the user's profile; otherwise prep time is added to a default 15-minute travel estimate.

## Evaluation

Run `python evals.py` for the reproducible 40-intent evaluation. Current local fallback run: **17/40 successes (42.5%), 0 measured constraint violations, 0.85 average tool calls, about 56 ms per intent**, with no LLM configured. Every request goes through `/api/chat` using a fresh user. Results depend on current restaurant hours and machine timing. The score is intentionally modest: fallback behavior handles ambiguity/refusal and previews, but the dataset’s specific dish intents need a real LLM to resolve better. With a model key, provider cost is reported as unknown rather than fabricated. This is not a production model evaluation; run it again with your LLM key and deployed API before reporting production numbers.

See [ARCHITECTURE.md](ARCHITECTURE.md) for trust boundaries, data model, ETA assumptions, API details and evaluation limitations.

## Regression checks

Run `python -m unittest discover -s tests -v` for auth, user isolation, allergen blocking, cart edits and swaps, temporary budget approval, confirmation reuse, open-hours checks, and health checks. The official Python MCP client was exercised against the ASGI endpoint; remote deployment and MCP Inspector still need testing at the public TLS URL after deployment.

## Container deployment

The included Docker Compose setup runs one app instance with a persistent SQLite volume and binds port 8000 to loopback. Put it behind a TLS reverse proxy, then set `TWIGGY_SECRET`, `MCP_ALLOWED_HOSTS`, and `MCP_ALLOWED_ORIGINS` in `.env` using your actual hostname. Start with `docker compose up --build -d`; check `/readyz` for readiness. Keep `ENABLE_EVAL_TOKEN=false` outside evaluation. Configure `OPENAI_API_KEY` only if you want model-backed agent turns.

This deployment is a single-instance service. SQLite is not configured for horizontal scaling, and `place_order` writes to the included local commerce simulator; it does not send an order to a live restaurant, delivery network, or payment processor. Production launch for real purchases needs a contracted commerce/payment provider, its API credentials and integration contract, user-facing payment/address consent, operational support, and a managed database plan. No provider or payment secrets were supplied, so those real-world transactions cannot be configured or exercised from this workspace.

## Vercel demo deployment

Live demo: <https://twiggy-genie-acciojob.vercel.app> (public production deployment; deterministic fallback is active because no model key is configured).

Vercel detects the root `main.py` FastAPI app. The Vercel runtime uses `/tmp/twiggy.sqlite3` when `TWIGGY_DB` is not configured, so user accounts, carts, and orders are temporary and can disappear between function instances or restarts. Set `TWIGGY_SECRET` (at least 32 random characters), `MCP_ALLOWED_HOSTS` to the deployment hostname, `MCP_ALLOWED_ORIGINS` to the HTTPS origin, and `ENABLE_EVAL_TOKEN=true` only if the hosted evaluator needs the token endpoint. Set `OPENAI_API_KEY` to enable model-backed chat. A durable deployment needs an external database adapter; the local SQLite adapter is not shared between Vercel instances.
