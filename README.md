# Nora

A semi-autonomous, multi-user family assistant built with Elixir/Phoenix on the BEAM.

Nora helps busy households manage scheduling, tasks, email triage, meal planning, family coordination, health tracking, finances, social obligations, and daily routines.

## Features

- **Semi-autonomous:** Proposes actions, humans approve before execution
- **Multi-user:** Equal-access household members with independent SMS channels
- **Three-tier privacy:** Data is shared, private, or strategically surfaced
- **Agent-per-domain:** Each concern is an independent supervised GenServer
- **LLM-flexible:** Provider-agnostic LLM layer (Anthropic, OpenAI, or local via Ollama)

## Tech Stack

- **Elixir** / **Phoenix** with LiveView
- **SQLite** via ecto_sqlite3
- **Oban** for background jobs
- **Twilio** for SMS

## Setup

```bash
mix setup        # Install deps, create DB, run migrations
mix phx.server   # Start dev server
mix test         # Run tests
```

See `docs/SETUP.md` for detailed setup instructions.

## Documentation

- `docs/DESIGN_SPEC.md` — Full design specification
- `docs/ARCHITECTURE.md` — Technical architecture
- `docs/CONVENTIONS.md` — Coding standards
- `docs/SETUP.md` — Development environment setup

## License

AGPL-3.0
