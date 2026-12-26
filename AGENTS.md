IMPORTANT:
MantenimientoRed is Fibraport's internal tool for maintaining fibre infrastructure. It is a modified
version of FieldFleet (© Taskfleet AI Inc.), used under the Elastic License 2.0.

## Repository Purpose
- This repository is PUBLIC. Do not add customer data, credentials, database/auth dumps, private host
  details, screenshots containing real data, or local secrets.
- The only deployment is described in `deployment/mantenimientored/`.
- No upstream branding outside licence notices and internal technical identifiers:
  `tool/comprobar_marca.sh` enforces it in CI.

## Working Rules
- After a big change, commit it before starting a new change.
- Keep edits scoped and consistent with the existing Flutter/Supabase patterns.
- Use placeholders such as `https://api.example.com`,
  `https://app.example.com`, `your-firebase-project-id`, and
  `your-production-supabase-anon-key` in public examples.
- Never commit `.env`, `*.env`, auth-state files, SQL dumps, backup archives,
  Playwright runtime artifacts, or one-off local automation scripts.
- If a change needs a secret, document the environment variable name instead of
  committing a value.

## License And Monetization
- The project is licensed under the Elastic License 2.0 (source-available,
  not OSI open source).
- Never change `LICENSE` or remove the copyright and modification notices in the README and in Help.
- The licence does not allow offering the software to third parties as a hosted or managed service.
- Do not change the license to MIT, Apache, GPL, or another open-source license
  unless the owner explicitly requests that.

## Supabase Local Development
- Uses Docker or Podman for local services.
- Start local Supabase with:
  - `supabase start`
  - `supabase migration up --local`
- Verify local services after startup:
  - API gateway: `curl -I http://127.0.0.1:54321`
  - Studio: `curl -I http://127.0.0.1:54323`
- Edge Function secrets belong in local env files only and must not be
  committed.

## Configuration
- Local Flutter defaults point at `http://127.0.0.1:54321`.
- Non-local builds should pass explicit values:
  - `--dart-define=ENV=prod`
  - `--dart-define=SUPABASE_URL=https://api.example.com`
  - `--dart-define=SUPABASE_ANON_KEY=your-anon-key`
  - `--dart-define=SITE_URL=https://app.example.com`
- Optional provider keys such as `OPENROUTER_API_KEY`, `WEATHER_API_KEY`,
  `RESEND_API_KEY`, `STRIPE_SECRET_KEY`, and `STRIPE_WEBHOOK_SECRET` must come
  from environment/secret stores.

## Secret Scanning
Before pushing, run a quick scan for obvious leaks:

```bash
rg -n --hidden \
  -g '!.git/**' \
  -g '!build/**' \
  -g '!.dart_tool/**' \
  "(sk_live_|sk_test_|whsec_|re_[A-Za-z0-9_]{20,}|sk-or-v1-|SERVICE_ROLE|JWT_SECRET|POSTGRES_PASSWORD|PRIVATE KEY)"
```

If possible, also run a dedicated scanner such as Gitleaks before publishing.

## UI Testing
After adding or changing a UI feature, exercise it end-to-end before considering
the work done.

- Prefer a local dev URL for testing this public checkout.
- The portal is a Flutter web app that renders to canvas. Enable semantics once
  per page load by clicking:
  - `document.querySelector('flt-semantics-placeholder').click()`
- Use accessibility refs when available rather than coordinate clicks.
- After major actions, check browser console errors and capture screenshots for
  visual confirmation.
- Test login only with credentials provided in-session; never store them.


## Mantenimiento Red / Fibraport — Project Context and Persistent Knowledge

This fork has its own internal infrastructure-maintenance project. The upstream rules above remain in force, including source-available license, attribution, public-repository safeguards and secret handling. No unrelated company integration is implied.

**Required session bootstrap:**
1. Read [BLUEPRINT.md](BLUEPRINT.md) for scope, decisions, current state and NEXT.
2. Read [docs/KNOWLEDGE_BASE_001.md](docs/KNOWLEDGE_BASE_001.md) for business processes, requirements, pending information and decision records.
3. Follow [docs/KNOWLEDGE_BASE_PROJECT_INSTRUCTIONS.md](docs/KNOWLEDGE_BASE_PROJECT_INSTRUCTIONS.md) for documentation, evidence, change governance and Definition of Done.
4. Check [roadmap.md](roadmap.md), [CHANGELOG.md](CHANGELOG.md) and relevant [ADRs](docs/adr/).
5. Inspect current code, branch, environment and tests. Verify actual local Supabase config/ports before running commands (example ports in documentation may differ).

For every material decision or change, maintain the canonical documents in Git with the relevant evidence and state; do not rely solely on conversation history. Do not copy confidential audit findings, operational credentials, actual tickets, customer or supplier data, private network details or real pricing into this public fork. Work in a protected environment for sensitive material.

The application is intended for independent internal use by Fibraport; infrastructure maintenance first. The exact user-facing commercial name is MantenimientoRed (no spaces). All enabled UI, transactional messages and own reports must be localized in Spanish (es-ES) and use the new commercial identity, with all required upstream licensing/copyright/attribution/modification notices preserved and visible as required. Preserve external data/contracts and technical identifiers unless compatibility and migration have been validated; see MR-014 and MR-051. Subscriber installation and subscriber faults are separate possible later modules, not MVP. Do not integrate other companies' systems without an explicit decision.

The engineering assistant's operational knowledge is separate from this public development knowledge base. Implement the authorized document/FAQ contribution workflow and proposed versioned functional prompt editor in F4 per [ADR-0003](docs/adr/0003-agent-knowledge.md), MR-052–057. Keep source files/indexes/private prompts private, verify server-side access and source citations, treat retrieved material as untrusted data, enforce immutable security rules and explicit publish/rollback permissions. No external provider, cost, data transfer, autonomous transaction or MCP activation without approval; keep feature disabled until its gate passes.

DEC-014 (2026-12-22): the owner confirms the final VPS is activated and empty and Fibraport operates it for internal use. Use that single final installation in restricted pre-operational mode; no separate LAB/staging/preproduction or pilot infrastructure. Initial installation is authorized only after host identity and empty state are verified via dedicated Claude Code/SSH MCP access. CI, synthetic acceptance, security, backups/restore and rollback remain required. Do not enable actual users or import real data until final acceptance. Never reuse credentials/access of unrelated companies or store secrets in Git.

Plan → implement → test → integrate → deploy only with authorization and verified prechecks → verify → document. Preserve originals, avoid speculative implementation of unconfirmed business schemas, and distinguish implemented from tested, integrated and deployed. Never report success without evidence.


## UI design and review

Before implementing or changing a user interface, read [DESIGN.md](DESIGN.md) and follow its project-specific conventions, accessibility criteria and review steps. Report tests and actual browser or device checks separately; state any checks that could not be run.
