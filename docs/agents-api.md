# H Agents API: cheat sheet

Source: hub.hcompany.ai/agents-api (also /llms.txt). OpenAPI: https://agp.eu.hcompany.ai/share/openapi.json

## What it is

- Managed computer-use agents: you send an instruction and an H-hosted agent does the task.
- Where it runs: a **cloud browser**, **your own machine** (screen, shell mode, or your signed-in Chrome), or a **Workstation** (a cloud computer with a terminal).
- The **session** is the unit of work.
- Not the **Models API**: that is the raw Holo models, OpenAI-compatible at `https://api.hcompany.ai/v1`. Too much to build on in one day.

## Auth and base URLs

| Region | Base URL |
|-|-|
| EU (SDK default) | `https://agp.eu.hcompany.ai/api/v2` |
| US | `https://agp.hcompany.ai/api/v2` |

- Header: `Authorization: Bearer $HAI_API_KEY`. Keys look like `hk-...`.
- Create a key at platform.hcompany.ai/settings/api-keys. It is shown only once.
- **Keys are region-locked.** An EU key only works against EU URLs.
- To use the US region: `Client(environment=HaiAgentsEnvironment.US)` / `{ environment: HaiAgentsEnvironment.Us }`.

## Install

```bash
pip install hai-agents            # from hai_agents import Client
npm install hai-agents            # import { HaiAgentsClient } from "hai-agents"
pip install "hai-agents[all]"     # holo CLI + desktop + shell mode
holo login
```

## Fastest path

```python
from hai_agents import Client
client = Client()
result = client.run_session(agent="h/web-surfer-flash",
                            messages="Find the price of a Kindle Paperwhite on amazon.com.")
print(result.status, result.answer)
```

```ts
const client = new HaiAgentsClient();
const result = await client.runSession({ agent: "h/web-surfer-flash", messages: "..." });
```

```bash
holo "Find the price of a Kindle Paperwhite on amazon.com."
```

## Raw HTTP

1. `POST /sessions` with `{agent, messages}` returns `201` and an `id`.
2. Poll `GET /sessions/{id}/status` until the status is `completed | idle | failed | timed_out | interrupted`.
3. `GET /sessions/{id}` and read `.latest_answer`.

For live progress, long-poll `GET /sessions/{id}/changes?from_index=N&wait_for_seconds=25`:
- `204` means nothing new.
- Next `from_index` = `first_index` + the number of `new_events`.

Every session has an `agent_view_url` you can show live in the demo (UX and user control are judged).

## Pre-built agents

| Agent | Use |
|-|-|
| `h/web-surfer-flash` | Default, fast |
| `h/web-surfer-pro` | Harder web tasks |
| `h/holo-desktop` | Your desktop |
| `h/holo-code` | Coding on your machine |
| `h/deep-search-pro` | Manager agent that fans out to subagents |

Full list: `GET /agents`.

## Models

| Model | Notes | Price per 1M tokens (in / cached / out) |
|-|-|-|
| `holo4-27b` | Default and most capable. `reasoning_effort`: none / low / medium / xhigh | $0.40 / $0.04 / $3.00 |
| `holo4-35b-a3b` | Fastest | $0.30 / $0.03 / $2.00 |

## `POST /sessions` fields that matter

| Field | What it does |
|-|-|
| `agent` | Catalog ID, `name:N` (a pinned revision), or an inline object `{name, description, environments:[{id, kind:"web", mode:{type:"visual", width, height}, start_url}]}` |
| `messages` | A string, or a list of `{"type":"user_message","message":...}` |
| `max_steps` / `max_time_s` | When hit, the agent is asked for a final answer. Going past `max_time_s` ends in `failed` / `timeout`. |
| `idle_timeout_s` | Makes the session interactive: it goes `idle` after each answer and waits for your next message |
| `overrides` | e.g. `{"agent.environments[kind=web].start_url": "...", "agent.answer_format": {JSON Schema}}` |
| `queue` | Default `true`. At the concurrency limit you get `201 queued`; with `false` you get `429` |

## Steering and control

- `POST /sessions/{id}/messages`: steer the agent mid-run. Sending to a finished session restarts it, and you are billed again.
- Lifecycle: cancel, pause, resume, force-answer.
- **Custom tools** use the `awaiting_tool_results` state plus tool-results and tool-approvals. Use them for human-in-the-loop steps (confirm before paying, hand off to a human).
- **Structured output:** `answer_schema=PydanticModel` / `answerSchema: zod`.
- Also available: vaults (credentials), browser profiles, webhooks (`session.completed`), schedules.

## Limits and gotchas

- Free plan: **3 concurrent sessions**. Ask a mentor with your org ID to raise it to 10+.
- Cloud environments start at most **10/min per user**.
- At capacity, a new session **kills your own sessions that have been idle for 120s or more**.
- `/changes` can report `completed` before the answer page arrives. Read `latest_answer`.
- Branch on `error_code` (`environment_error`, `no_answer`, `timeout`, `insufficient_credit`, ...), not on the error text.
- HTTP bodies use snake_case (`start_url`); the TS SDK uses camelCase (`startUrl`).

## Demos

https://github.com/hcompai/agents-api-demos

## Workstation (hackathon-only preview)

Docs: https://hub.hcompany.ai/agents-api/workstation

A cloud computer the agent can click on, run code on, and send files back from.

**Machine**
- Debian 13 with an XFCE desktop at 1920x1080. User `hai` has sudo. Working directory is `/workspace`. Up to 4 vCPU and 8 GB.
- Apps: Chrome, LibreOffice, a terminal.
- Python 3.11 with pandas, numpy, matplotlib, plotly, openpyxl, python-docx, python-pptx, pypdf, reportlab and Pillow.
- Node 22.
- Tools: git, uv, jq, rg, sqlite3, tmux, pandoc, tesseract, ffmpeg, ImageMagick.
- Open internet. Install more with `sudo apt install`.

**Setup**
- No pre-built agent exists, so define your own:
  ```python
  client.run_session(
      agent={"name": "x", "description": "...",
             "environments": [{"id": "ws", "kind": "workstation", "storage": {"ephemeral": True}}]},
      messages="...",
  )
  ```
- Use `storage.ephemeral: True` for parallel or back-to-back runs. The default persistent disk allows one machine at a time; a second session gets `409`.

**Agent actions**
- Shell: `shell`, `poll_execution`, `read_file`, `write_file`, `search_replace`, `view_image`, `share_files`.
- `web` drives Chrome over CDP.
- `cua` clicks the screen.

**Files**
- **In:** attach `files[]` (base64) to `POST /sessions/{id}/messages`. Max 10 files and 7 MB total. They land in `/workspace/files`.
- **Out:** `share_files` emits an `AttachmentEvent`; download it with `client.session_files.download_file(file_id)`. You can also call `POST /sessions/{id}/files/read_file` with `{path}` (8 MiB max).
- `read_file` on `/workspace` is unconfirmed: another docs page says only `~/Downloads` is reachable. Test it early.

**Limits**
- The machine stops after 30 minutes idle and runs for at most 2 hours.
- No vault, proxy or MCP. For logins, use the cloud browser or the user's own machine.
