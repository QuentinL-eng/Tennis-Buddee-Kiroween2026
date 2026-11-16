# Kiro powers

Survey for KW-20, 2026-11-12. Source: the registry data on [kiro.dev/powers](https://kiro.dev/powers/) (158 powers
listed). Each candidate's own `mcp.json` was read before deciding. Powers install per user (`~/.kiro/powers/`), not
per repo, so this file is the project's record of them.

## Installed
| Power | Why it fits | What it needs | Evidence |
|---|---|---|---|
| `context7` | Current docs for the libraries this repo pins: ESP-IDF 6.1, NimBLE, bleak 3.1, Hypothesis, MCP Python SDK 2.3 | Remote MCP `https://mcp.context7.com/mcp`, no key (rate-limited without one). Sends library names and doc queries only, never project code. | `kiro-cli powers install context7` -> `Installed power "context7"`. `resolve-library-id` for the MCP Python SDK lists v2.3.0. That version renamed `FastMCP` to `MCPServer`, which racket-mcp hit by trial in task 7. |

## Waiting on you
| Power | Fits for | Why not installed yet |
|---|---|---|
| `supabase-hosted` (Build a backend with Supabase) | The sharing backend (`backend/`, Supabase schema + tests) | Needs a Supabase account and an OAuth sign-in. Your call; the backend is a later phase. |
| `supabase-local` | The same backend, developed offline | No account, but it needs the local Supabase stack (Docker). Docker is not installed here. Worth it when the backend phase starts. |
| `markdownlint` | Specs, steering and docs are most of this repo's text | Its server runs `npx -y @ducks-project/markdownlint-mcpserver@latest`: unpinned, from a small publisher, fetched and run on every start. Against the pinned-dependency rule; install only if you accept that, or pin a version. |
| `ggshield` (GitGuardian) | Secret scanning before push (hooks already keep tokens out of `mcp.json`) | Needs a GitGuardian account and API key. |

## Considered and left out
| Power | Why not |
|---|---|
| Apple Foundation Models Development | The coach is a local LFM2.5 model (product decision), not Apple's on-device model. |
| Build with Firebase | The backend is Supabase (structure.md). |
| Local Long-Term Memory | Duplicates the session memory this work already runs with; would add a second memory store to the repo. |
| Design to Code with Figma | No Figma designs exist; needs a Figma account. |
| API Testing with Postman, Swagger Contract Testing | The racket speaks BLE with a YAML-defined protocol, not HTTP/OpenAPI. |
| AWS, observability, payments, CI vendors (about 120 more) | No cloud service, payments or hosted CI in scope; "no cloud AI" is a project rule. |
