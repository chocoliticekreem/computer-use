# 04: Agent loop, runners, skills and orchestration (Zeptap 0.6.0)

Inputs: `<scratchpad>/zeptap-decomp/` and `<scratchpad>/zeptap-src/Skills/`. Helper scripts: `<scratchpad>/04-scripts/`. The verbatim prompts in §3 were checked byte for byte against the binary with `rd.py`.

Scope: the built-in chat agent in the `Zeptap` module. That covers the OpenRouter loop, the Claude Code and Codex runners, LineProcess, the goal and nudge loop, ask_user, sub-agents (AgentHub), skills, and chat persistence. Out of scope: licensing, billing, embedded keys, PostHog. The MCP tool implementations (tap, swipe, screenshot and so on) belong to the ToolRunner area and appear here only where the agent loop touches them.

**How to read the citations.** `File.c @0xADDR` points into the decomp tree at `.../scratchpad/zeptap-decomp/`, where `Zeptap/` is implied unless another module is named. **[C]** = confirmed from string literals, framework calls or decoded constants in that function. **[I]** = inferred from field names, call order or surrounding code. Function names were rebuilt from a stripped binary. The addresses and strings are the reliable part.

Swift string references that Ghidra printed as negative immediates (`-0x7ffffffeff…`) were decoded as `ptr = (2^64-|x|) & 0x0fffffffffffffff) + 0x20`. Static Swift arrays and dictionaries were read straight from `/Applications/Zeptap.app/Contents/MacOS/Zeptap` (arm64 slice), using the helper scripts in `.../scratchpad/04-scripts/`.

---

## 1. Architecture

```
                 ┌───────────────────────────── Zeptap.app (one process) ─────────────────────────────┐
 user ── Chat ──►│ ChatSession (one per open chat; role = .lead | .sub(lead:id:task:))                │
  panel          │   _items[ChatItem], _goal: ChatGoal?, _question: PendingQuestion?, _modelID,        │
                 │   _activeRuntime, runners[AgentRuntime: AgentRunner], pendingResume, lastActivity   │
                 │        │ picks runner by AgentRuntime {claude, codex, openrouter}                   │
                 │        ▼                                                                            │
                 │  ┌───────────────┐  ┌────────────────┐  ┌───────────────────────────────┐          │
                 │  │ ClaudeRunner  │  │ CodexRunner    │  │ OpenRouterRunner (in-process) │          │
                 │  │ spawns `claude│  │ spawns `codex  │  │ HTTP SSE to openrouter.ai     │          │
                 │  │ -p … stream-  │  │ app-server     │  │ + own MCP client (JSON-RPC    │          │
                 │  │ json` via     │  │ --listen       │  │   over HTTP)                  │          │
                 │  │ LineProcess   │  │ stdio://`      │  └──────────────┬────────────────┘          │
                 │  └──────┬────────┘  └──────┬─────────┘                 │                           │
                 │         │ MCP over HTTP     │ MCP over HTTP            │ MCP over HTTP             │
                 │         ▼                   ▼                          ▼                           │
                 │  ZeptapMCP.MCPServer  http://127.0.0.1:<port>/mcp?phone=<addr>&chat=<uuid>[&lead=<uuid>]
                 │    tools: phone tools (ToolRunner) + chatTools (ask_user,set_goal,end_goal)        │
                 │           + leadTools (start_agent, wait_for_agents, agent_status, message_agent,  │
                 │             stop_agent) + load_skill;  lanes: AsyncLock per phone                   │
                 │    chatNote(): appends "[Goal running …]" to phone-tool results                     │
                 │  AgentHub (per lead chat): SubAgent{id "a1".., lead, task, phone, session}          │
                 └────────────────────────────────────────────────────────────────────────────────────┘
```

- The agent never reaches the phone directly. **Every runtime, the in-process OpenRouter loop included, drives the phone through Zeptap's own local MCP server**, scoped per chat by URL query items. [C] `ChatSession.c @0x10008f6a8` (URLQueryItem `phone`, `chat`, `lead`) and `ZeptapMCP/MCPServer.c` (parses the same three items; `http://127.0.0.1:` + port + `/mcp`, string `mcp: listening on `).
- `lead=<own chat UUID>` is added behind a role check (`shared__fn_1000944e0(role, .lead)`). Read that as: lead chats send `lead`, sub-agents don't, so sub-agents don't see the sub-agent tools. [C that the param exists and carries the chat UUID, `ChatSession.c @0x10008f6a8`. I for the direction of the check (helper not read) and for the server gating leadTools on it.]
- `AgentRuntime` = `claude | codex | openrouter` [C] `_meta/swift-types.txt` (Zeptap.AgentRuntime). `AgentEvent` = `text, reasoning, toolStarted(id,name,input), toolFinished(id,isError,summary,image), failed, notice, thinking, signedOut` [C] swift-types. All three runners emit these events into ChatSession.

## 2. Models

| Runtime | Default model id | Where |
|---|---|---|
| claude | `sonnet` (CLI alias) | [C] `_shared.c @0x100086754`, and `@0x1000850e0` falls back to `sonnet` when UserDefaults `chatModel.v2` is empty |
| codex | `gpt-6-sol` | [C] `_shared.c @0x100086754` |
| openrouter | `~anthropic/claude-sonnet-latest` | [C] same function, decoded ptr → `0x100414150` |

- The selected model is stored in UserDefaults `chatModel.v2` [C], and catalogs are cached under `modelCatalog.v2.<runtime>` [C] `ZeptapApp.c @0x100019724`. Switching the model to another runtime starts a new chat: the string `" starts a new chat."` [C] `ModelPicker.c @0x1000702cc`.
- **OpenRouter featured list** [C] `ServiceTier.c @0x100129714`:
  - `~anthropic/claude-sonnet-latest`: "Claude Sonnet", "Anthropic · newest Sonnet"
  - `~anthropic/claude-opus-latest`: "Claude Opus", "Anthropic · newest Opus"
  - `~openai/gpt-sol-latest`: "GPT Sol", "OpenAI · newest Sol"
  - `~google/gemini-flash-latest`: "Gemini Flash", "Google · newest Flash"
- **The full OpenRouter list** comes from `GET https://openrouter.ai/api/v1/models` with `Authorization: Bearer <key>`, `HTTP-Referer: https://zeptap.com` and `X-Title: Zeptap` [C] `LineProcess.c @0x100155bf8, @0x10015669c`. It is filtered on `supported_parameters` ∋ `tools`, `architecture.input_modalities` ∋ `image` and `output_modalities` ∋ `text`, and skips `:batch` [C strings; I filter semantics] `LineProcess.c @0x10012a770`. Pricing is shown as "`<prompt> / <completion> per 1M tokens`" or "Free" [C] `@0x10012f7e0`. `supported_efforts`, `reasoning`, `alias_target` and `slug` are read too [C] `@0x10012fbd8`.
- **Key check**: `GET …/key` reads `data.label`, `is_free_tier` and `limit_remaining`, then shows "`$%.2f left on this key`" [C] `LineProcess.c @0x100154b4c, @0x100154cf4`. The key is kept in the Keychain as "Zeptap – OpenRouter API key" [C] `@0x100156f90`.
- **Claude catalog** [C] `LineProcess.c @0x100127188, @0x10012afe0, @0x10012b76c, @0x100132350`. The app spawns `claude` and writes `{"type":"control_request","request_id":"zeptap-models","request":{"subtype":"initialize"}}` (static dict decoded at `0x1004868a8`). It reads `control_response.response.models[]`, taking `value`, `displayName`, `description`, `resolvedModel`, `supportedEffortLevels`, `supportsFastMode` and `supportsAdaptiveThinking`, plus `fast_mode_disabled_reason`. That reason maps to user strings such as "Fast mode needs a paid Claude plan." (`@0x1001334f0`). A related settings string, `{"disableAllHooks":true,"fastMode":true}`, appears at `0x100416f30`.
  - Fallback ids and default efforts [C] `@0x1001281f8`: claude-fable-5-1 medium, claude-fable-5 medium, claude-opus-5-5 medium, claude-opus-5 high, claude-opus-4-8 high, claude-opus-4-7 xhigh, claude-opus-4-6 high, claude-opus-4-5 high, claude-sonnet-5-5 high, claude-sonnet-5 high, claude-sonnet-4-6 high.
  - Featured: `opus` "Opus 5.5" ("For complex work and everyday tasks"), `claude-fable-5-1` "Fable 5.1" ("For your toughest challenges"), `sonnet` "Sonnet 5.5" ("Most efficient for simpler tasks") [C] `@0x10012848c`.
  - The suffix regex `-\d{8}$` strips date suffixes, and `[1m]` marks the extended-context variant.
- **Codex catalog** [C] `LineProcess.c @0x100015c00, @0x100129964, @0x100129500`. It runs `codex app-server`, then JSON-RPC `initialize` with `clientInfo{name:"zeptap",version}` and `capabilities{experimentalApi}`, then `account/read` (`planType`, `email`) and `model/list` (`displayName`, `supportedReasoningEfforts`, `defaultReasoningEffort`, `serviceTiers`/`additionalSpeedTiers` "fast", `defaultServiceTier`).
  - Fallback: `gpt-6-astra` ("Frontier intelligence for the most demanding work"), `gpt-6-sol` ("Workhorse model for coding and everyday work") and `gpt-6-luna` ("Fast and affordable model for easier tasks"), each with effort medium.
- **AgentModel fields** [C] swift-types: `id, name, detail, runtime, efforts[ReasoningEffort{id,detail}], resolvedID, featured, defaultEffort, supportsUltrathink, contextWindows[standard|extended], defaultContextWindow, supportsFastMode, serviceTiers[{id,name,detail}], defaultServiceTier`. Effort ids are `low, medium, high, xhigh` [C] `@0x100129334`. ContextWindow labels are `200k`/`1m` [C].

## 3. System prompts (verbatim)

All of these are Swift literals. `\n` below is a real newline. `…` is U+2026, decoded from the binary.

### 3.1 Lead agent prompt
[C] `ChatItem.c @0x100033800`. The prompt is literal `0x1004117a0` + `"\n"` + literal `0x100412130`, always both parts.

```
You are Zeptap's built-in agent, chatting with the user inside the Zeptap Mac app. You control the user's real, physical iPhone through the zeptap MCP tools (screenshot, tap, type_text, open_app, …). You have no shell or file access.
Look before you act: take a screenshot first, and check the screenshot each action returns. Prefer tap_text and find_text over guessing coordinates. Before working in an app that has a skill (see the zeptap server's instructions), call load_skill and follow it.
Work like a capable person holding the phone, and see the task through:
- Long or open-ended tasks (anything time-boxed like "for 20 minutes", "every post about X", "until ...", or many steps): call set_goal first, then work through it without stopping. Don't end your turn to report progress or to ask whether to continue; Zeptap tells you how much time is left in every tool result. Keep a running count of what you've done so your report is exact.
- Things going wrong is normal on a real phone: a tap that misses, a popup, an ad, a screen you didn't expect, an app that's slow. Look at the screen, recover (dismiss, back, wait, scroll, reopen the app) and try another way. Give up on one approach after two misses, not on the task. Don't repeat home as a reset.
- Stop early only for what only the user can fix: a login or password, a verification or CAPTCHA, a limit or warning the app shows ("try again later", "tapping too fast", "action blocked"), or the phone locked out. Then leave the screen as it is, call end_goal with status blocked if a goal is running, and say exactly what the screen shows.
- Decide the small things yourself within what the user asked (which post fits the topic, which way to scroll). Judge content by its caption, hashtags, on-screen text and what the picture shows.
When you're done, reply with a short, exact report: what you did (with counts), what you saw, and anything the user should do next.
Never send, post, comment, follow, buy, pay, delete or change account or security settings unless the user clearly asked for it. Likes, watching and browsing are fine when they're part of the task.
When you can't go on safely without the user (which account they mean, whether to post or send, a choice only they can make), call ask_user with a short question and a few options instead of guessing. Don't ask what you can find out yourself, and don't ask during a goal about things the task already covers.
Your phone tools drive one iPhone, the one this chat is for. When the user wants something done on other iPhones too, start a sub-agent on each with start_agent (list_phones shows them): each drives its own iPhone, in parallel with you and the others. A sub-agent can't see this chat, so give it a complete task: the app, what to do, what to leave alone and what to report. Do your own iPhone's part while they work, then call wait_for_agents until they're all done and sum up what each one did. Use message_agent to follow up with one and stop_agent to call one off. Only use sub-agents for work on other iPhones, never for your own.
```

### 3.2 Sub-agent prompt
[C] literal `0x1004137e0`, used by `ChatItem.c @0x10008766c`.

```
You are a sub-agent of Zeptap's built-in agent. It gave you one task on one real, physical iPhone, which you control through the zeptap MCP tools (screenshot, tap, type_text, open_app, …). You have no shell or file access, so do the task, then reply with a short report of what you did and found, which is what the lead agent reads.
Look before you act: take a screenshot first, and check the screenshot each action returns. Prefer tap_text and find_text over guessing coordinates. Before working in an app that has a skill (see the zeptap server's instructions), call load_skill and follow it.
Work like a capable person holding the phone, and see the task through:
- Long or open-ended tasks (anything time-boxed like "for 20 minutes", "every post about X", "until ...", or many steps): call set_goal first, then work through it without stopping. Don't end your turn to report progress or to ask whether to continue; Zeptap tells you how much time is left in every tool result. Keep a running count of what you've done so your report is exact.
- Things going wrong is normal on a real phone: a tap that misses, a popup, an ad, a screen you didn't expect, an app that's slow. Look at the screen, recover (dismiss, back, wait, scroll, reopen the app) and try another way. Give up on one approach after two misses, not on the task. Don't repeat home as a reset.
- Stop early only for what only the user can fix: a login or password, a verification or CAPTCHA, a limit or warning the app shows ("try again later", "tapping too fast", "action blocked"), or the phone locked out. Then leave the screen as it is, call end_goal with status blocked if a goal is running, and say exactly what the screen shows.
- Decide the small things yourself within what the user asked (which post fits the topic, which way to scroll). Judge content by its caption, hashtags, on-screen text and what the picture shows.
When you're done, reply with a short, exact report: what you did (with counts), what you saw, and anything the user should do next.
Only when you can't go on safely without the user (which account, whether to post or send), call ask_user with a short question and a few options.
Never send, post, comment, follow, buy, pay, delete or change account or security settings unless your task clearly says to. Likes, watching and browsing are fine when they're part of the task.
```

### 3.3 MCP server `instructions`
These are returned in `initialize` and read by every runtime. [C] `ZeptapMCP/ToolRunner.c @0x10028f45c` (called from `MCPServer.c @0x100279610`). The result is a header, `"\n"`, the loop text, then the skills list if any skills exist.

The header for a chat-scoped connection (`phone=` given) [C] literal `0x10041e160`:
```
Controls one real iPhone connected to this Mac (screen via USB, touch/keyboard via Bluetooth). Every phone tool
acts on that iPhone, and each result starts with its name.
```
The header for an unscoped connection (external agents such as Claude Desktop) [C] literal `0x10041d9a0`:
```
Controls real iPhones connected to this Mac (screen via USB, touch/keyboard via Bluetooth).
Several iPhones can be connected: call list_phones for their ids, and pass `phone` to every tool so each call
acts on the phone you mean (without it, calls go to the phone active in Zeptap). Every result starts with the
phone it ran on. Calls for different phones run side by side; calls for the same phone take turns.
```
The loop text [C] literal `0x10041db40`:
```
Loop: look at the screenshot, act, then verify using the screenshot each action returns (taken after the screen stops moving).
Coordinates are pixels in the screenshot image (origin top-left). Tap the center of controls, never edges.
Use find_text / tap_text for visible labels instead of estimating coordinates. Prefer open_app to launch apps,
home to return to the Home Screen, back to go back, dismiss to close Spotlight/menus/keyboards.
If the screen is locked (lock screen, passcode pad, or no frame), call unlock; never try to type a passcode yourself.
The small dark dot is the pointer and the large translucent circle (if shown) is the AssistiveTouch button; ignore both.
The status bar time always reads 9:41 in captures, so it can't tell you the time.
Video feeds (TikTok, Reels, Shorts) never stop moving: there "screen still moving" is normal, so carry on without waiting.
type_text needs a focused field (tap it first); US-keyboard ASCII only; iOS autocorrect, auto-capitalization and
smart quotes may alter typed text, so verify it. Do not submit, send, buy, or delete anything unless the user asked.
Long tasks ("for 20 minutes", "every post about X", "until ..."): keep going until the task is actually done. On a
real phone a missed tap, a popup or an unexpected screen is routine: dismiss it, go back or look again, try another
way, and continue. Stop early only for something only the user can fix (login, verification, a limit the app shows).
```
The skills block has two parts [C same function]: the literal `"\nSkills: before working in one of these apps, call load_skill with its name and follow it.\n"` and the lines `"- " + name + ": " + description` joined with `\n`. The literal ends in a newline, so the list almost certainly follows it [I order; Ghidra shows the appends out of order, as in `ChatItem.c @0x100033800`]:
```

Skills: before working in one of these apps, call load_skill with its name and follow it.
- instagram: Instagram on the iPhone. Feed, Reels and Explore sessions (…)
- tiktok: TikTok on the iPhone. For You sessions (…)
```
In `list_phones`, the chat's own phone is labelled `(yours: your phone tools drive it)` [C] literal `0x10041d970`.

### 3.4 Chat tool descriptions (verbatim, `ZeptapApp.c @0x10002701c`) [C]
- **ask_user**: "Ask the user a question and wait for the answer. Use it when you can't go on safely without them: which account or item they mean, whether to post, send or delete, or a choice only they can make. Don't ask what you can find out on the phone yourself. Give 2-4 short options when the answers are predictable; the user can always type their own."
  - Schema: `question` (string) "One short, specific question"; `options` (array of `{label: "The answer, 1-5 words", description: "What picking it means, if not obvious"}`, label required) "Up to 4 likely answers"; `multi_select` (boolean) "Let the user pick several options (default false)".
  - Results: "The user answered: …". With no reply: "No answer: the user didn't reply within 10 minutes, or stopped you. Don't guess on anything risky; finish what you safely can and ask in your reply instead." [C] `PendingQuestion.c @0x10002aaa8`.
- **set_goal**: "Commit to a long task before starting it: anything time-boxed ("for 20 minutes"), open-ended ("every post about X", "until the inbox is empty") or many steps long. Zeptap keeps you on it: every phone tool result shows the time spent (and left), and if your turn ends before the goal is done you're sent back to work. Call it again to change the goal."
  - Schema: `goal` (string, required) "The task and what done looks like, e.g. "Scroll TikTok For You and like every marketing video, 20 minutes""; `minutes` (number) "The time box, if the task has one (1-240)".
- **end_goal**: "End the goal from set_goal: status done when it's finished, or blocked when something only the user can fix stops you (a login, verification or CAPTCHA, a limit or warning the app shows, the phone locked out). Not for ordinary trouble like a missed tap or a popup: recover from those and keep going. A time-boxed goal ends by itself when its time is up."
  - Schema: `status` (string enum: done | blocked); `reason` (string) "Blocked: what you saw, word for word if the app showed a message".

### 3.5 Sub-agent tool descriptions (`ZeptapApp.c @0x10002adb8`) [C]
- **start_agent**: "Start a sub-agent on another iPhone (an id or name from list_phones). It drives that iPhone in parallel with you and replies with a report when it's done. It can't see this chat: give it a complete task (the app, what to do, what not to touch, what to report). Returns its id (a1, a2, …)."
  - Schema: `phone` "Which iPhone: an id from list_phones, or its name"; `task` "Everything the sub-agent needs to do the job on its own". Both required.
- **wait_for_agents**: "Wait until sub-agents finish (default: all that are working), then return each one's status and report. Returns early at the timeout; call it again to keep waiting."
  - Schema: `agents` (string[]) "Sub-agent ids; default all working ones"; `timeout_seconds` (integer) "Default 120, at most 600".
- **agent_status**: "Each sub-agent's iPhone, status, latest step and report, without waiting." No arguments.
- **message_agent**: "Send a sub-agent a follow-up (more instructions, or a question about what it did). If it's working, it reads it when its current step is done." Schema: `agent` "Sub-agent id", `message`.
- **stop_agent**: "Stop a sub-agent that's working." Schema: `agent`.
- **load_skill** (`ZeptapMCP/ToolRunner.c @0x100288a3c`): "Load a skill: the guide for one app or kind of task (its screens, gestures, pitfalls and how to run long sessions in it). The server's instructions list the skills. Load one before working in its app." Its arg description is "A skill name from the list, e.g. tiktok". The error is `No skill named "<x>"` [C] `MCPServer.c @0x10027c088`.

### 3.6 Goal and nudge messages (verbatim fragments) [C]
- set_goal result (`ZeptapApp.c @0x10007f45c`), assembly order [I]:
  - Timed: "Zeptap is timing it: `<N min>` from now. Every phone tool result shows the time left, and if you end your turn early you'll be sent back to work. When the time is up, finish the item on screen and give your report."
  - Untimed: "If you end your turn before it's done you'll be sent back to work, so call end_goal with status done once it's finished, then give your report."
  - Both add: " Work through it without stopping to report progress or ask for confirmation. If something only the user can fix stops you (login, verification, a limit the app shows), call end_goal with status blocked and say what you saw."
  - Errors: "set_goal needs a goal.", "This chat isn't running a turn, so there's nothing to set a goal for."
- Suffix on every phone-tool result while a goal runs (`chatNote`, `ZeptapApp.c @0x10007e994`):
  - `[Goal running for <elapsed>; call end_goal when it's done.]`
  - `[Goal running for <elapsed>, <remaining> left. Keep going.]`
  - `[Goal time is up (<elapsed>). Finish the item on screen, then give your report.]`
- end_goal result (`@0x10007ed88`): "Goal ended after `<t>`. Now give the user your report." / "Goal stopped after …" / "There's no goal running."
- Auto-continue user message (`ChatItem.c @0x10008b9d8`): "(Automatic message from Zeptap, not the user.) Your turn ended, but your goal isn't finished: `<goal>`." followed by one of:
  - Untimed: " If it is finished, call end_goal with status done, then give your report. Otherwise take a screenshot and carry on from where you are."
  - Timed: " `<elapsed>` done, `<remaining>` left. Don't report yet: take a screenshot and carry on from where you are. Call end_goal with status blocked only if something only the user can fix stops you." A UI notice "Keeping at it · `<remaining>` left" is also added.
  - Terminal notices: "Goal time is up after `<t>`.", "Goal stopped: the agent stopped making progress.", "Goal stopped: the agent hit an error."

## 4. OpenRouter agent loop (in-process)

Class `OpenRouterRunner` fields [C]: `mcpEndpoint, instructions, conversation (id), messages [[String:Any]], lostResume, tools [[String:Any]]?, systemPrompt, nextRPC, turn: Task`. `ToolCall {id,name,arguments}`. `TurnError = http(Int,String?) | stream(String)`.

### 4.1 MCP client handshake
- `initialize` is JSON-RPC 2.0 with `protocolVersion "2025-06-18"`, `clientInfo {name:"zeptap-openrouter", version}` and `capabilities {}` [C] `@0x100158560`. Requests go by `POST mcpEndpoint` with `Content-Type: application/json` and `Accept: application/json, text/event-stream`. **The timeout is 660 s** (double `0x4084a00000000000`) [C] `@0x10016197c`. Responses are parsed for `result`, or `error.code`/`error.message`, which become "MCP error …" [C] `@0x100161e84`. A connection failure produces "Couldn't reach Zeptap's phone tools: …" [C] `@0x1001583dc`.
- **`systemPrompt = instructions + "\n" + initialize.result.instructions`** (the MCP server text in §3.3) [C] `@0x1001588a4`.
- `tools/list` maps each MCP tool to an OpenAI tool: `{type:"function", function:{name, description, parameters: inputSchema}}`. If the schema is missing it falls back to `{type:"object", properties:{}}` [C strings; I fallback] `@0x10016287c`, `@0x100158abc`.
- `tools/call {name, arguments}` returns `{content:[{type:"text",text}|{type:"image",data,mimeType}], isError}` [C] `@0x100159158`.

### 4.2 The chat/completions request
[C] `@0x10015d6c0`:
```
POST https://openrouter.ai/api/v1/chat/completions      (base from LineProcess.c @0x100155a30)
Authorization: Bearer <key>; HTTP-Referer: https://zeptap.com; X-Title: Zeptap   (@0x100155bf8)
Content-Type: application/json ; timeoutInterval = 300 s (0x4072c00000000000)
{ "model": <modelID>,
  "messages": [ {"role":"system","content": systemPrompt}, ...messages ],
  "tools": tools,
  "stream": true,
  "reasoning": {"effort": <effort>}       // only when an effort is selected
}
```
The response is read as SSE via `URLSession.bytes(for:)` and `AsyncLineSequence` [C] `@0x10015de10, @0x10015e0e4`:
- Lines prefixed `data:` are parsed; `[DONE]` ends the stream.
- `choices[0].delta.content` produces a text event.
- `delta.reasoning` and `reasoning_details[]` (`text`/`summary`) produce reasoning events. **`reasoning_details` is kept on the assistant message**, so thinking survives across steps.
- `delta.tool_calls[]` is accumulated by `index` (`id`, `function.name`, `function.arguments` concatenated). A missing id gets a generated `call_…` [C string "call_"].
- `finish_reason` is read. A top-level `error` produces "OpenRouter reported an error." (or its message).

### 4.3 How screenshots are fed in
[C] `@0x100159158` / `@0x10015b44c`:
- Each tool call becomes a `{"role":"tool","tool_call_id":id,"content": text}` message.
- `text` is the joined text parts, or `"Done."` when there are none. When the MCP result carries an image, `"\n(The screenshot follows.)"` is appended. If the `tools/call` RPC throws (transport or MCP error), the catch path builds a synthetic result `{content:[{type:"text",text:"Tool call failed: <error.localizedDescription>"}], isError:true}` [C] `@0x100160b44`. A normal result with `isError: true` keeps its own text [I]. Arguments that won't parse give "Invalid JSON arguments: …" [C].
- After the **last** tool call of the step, if any tool in the step returned an image, one extra user message is appended:
  ```json
  {"role":"user","content":[
     {"type":"text","text":"Screenshot returned by <tool> (sent by Zeptap, not typed by the user):"},
     {"type":"image_url","image_url":{"url":"data:image/jpeg;base64,<data>"}}]}
  ```
  The mime type comes from the MCP `mimeType`; `image/jpeg` is the default literal. So only one screenshot per step reaches the model, the latest one [C, branch `if (i+1 == count && image != nil)`].
- **Screenshot trimming** [C] `@0x100160d84`: walking `messages` from newest to oldest, image-bearing messages are counted. **From the 4th onward (`3 < count`) every `image_url` part is replaced with `{"type":"text","text":"[older screenshot removed]"}`.** At most the 3 most recent screenshots stay in context. **No other history trimming or summarisation was found.** Search: `OpenRouterRunner.c` for count or length checks on `messages`, and strings like "summar…"/"truncat…" in this area. Only the image replacement exists.

### 4.4 Step limit, stop conditions, errors
- **Step limit: 200 model calls per user turn** [C] `@0x100159158`: `if (step != 199) { step++; next request } else notice("Stopped after 200 steps. Send another message to keep going.")`.
- **Stop conditions**:
  1. The assistant message has no `tool_calls`, so the turn ends normally [I from loop structure].
  2. `finish_reason == "length"` gives the notice "The reply was cut off at the model's length limit." [C].
  3. The 200-step cap.
  4. The user presses stop: the Task is cancelled, and unrun tool calls are answered "Not run: the user stopped the turn." [C] `@0x10015cb0c`, `@0x100162e10 Task.cancel()`.
  5. An HTTP or stream error.
- **HTTP error mapping** [C] `@0x10016398c`:

  | Status | Result |
  |---|---|
  | 401, 403 | `signedOut` event |
  | 402 | "Your OpenRouter credits have run out. Add credits at openrouter.ai/settings/credits, then try again." |
  | 429 | "OpenRouter is rate limiting this model (`<detail>`). Wait a moment or pick another model." |
  | other | "OpenRouter: `<message>`", or "the request failed with status `N`." |
  | stream error | "OpenRouter `<msg>`" |

- **Retry logic: none in the OpenRouter runner.** Search: `OpenRouterRunner.c` has no `Task.sleep`, no loop around the request, and no `Retry-After` string. Every error ends the turn, and the user re-sends.
- **Cost tracking: none per turn.** Search: no `usage`, `cost`, `prompt_tokens` or `total_cost` in the inline `/* "…" */` annotations of `OpenRouterRunner.c`, and none in `_meta/strings_xrefs.tsv` outside unrelated UI and Claude rate-limit text. The only money UI is model pricing per 1M tokens and the key's `limit_remaining`.

### 4.5 Persistence and resume
- `conversation` is an id stored as `SavedChat.sessionID` [I]. The runner saves its message list after every step to `~/Library/Application Support/Zeptap/openrouter/<conversation>.json` with `NSJSONSerialization` [C] `SavedChat.c @0x100157868` (dir created at `LineProcess.c @0x100155e38`, "openrouter"). Before saving, `image_url` parts become `{"type":"text","text":"[screenshot]"}` [C] `@0x100161380`.
- On resume the file is loaded. If it is missing, `lostResume` is set and the notice "The earlier OpenRouter conversation couldn't be found, so this starts fresh without that context." is shown [C] `@0x100157ec8`. Deleting a chat removes the `.json` [C] `SavedChat.c @0x100157644`.

### 4.6 Pseudocode
```python
def openrouter_turn(user_text, model, effort):
    if not mcp_ready:
        init = rpc("initialize", protocolVersion="2025-06-18",
                   clientInfo={"name": "zeptap-openrouter", "version": V})
        system_prompt = AGENT_PROMPT + "\n" + init.get("instructions", "")
        tools = [{"type": "function", "function": {"name": t.name, "description": t.description,
                  "parameters": t.inputSchema}} for t in rpc("tools/list")["tools"]]
    messages.append({"role": "user", "content": user_text})
    for step in range(200):
        req = {"model": model, "messages": [{"role": "system", "content": system_prompt}] + messages,
               "tools": tools, "stream": True}
        if effort: req["reasoning"] = {"effort": effort}
        text, reasoning_details, calls, finish = stream_sse(req, timeout=300)   # emits text/reasoning events
        messages.append(assistant_msg(text, calls, reasoning_details))
        if finish == "length": notice("The reply was cut off at the model's length limit.")
        if not calls: save(); return
        last_img = None
        for c in calls:
            if cancelled: tool_msg(c, "Not run: the user stopped the turn."); continue
            try: args = json.loads(c.arguments or "{}")
            except Exception: tool_msg(c, "Invalid JSON arguments: ..."); continue
            emit(toolStarted(c.id, c.name, args))
            try: r = rpc("tools/call", name=c.name, arguments=args, timeout=660)
            except Exception as e: r = Result(content=[Text("Tool call failed: " + str(e))], isError=True)
            txt = "\n".join(p.text for p in r.content if p.type == "text") or "Done."
            img = next((p for p in r.content if p.type == "image"), None)
            if img: txt += "\n(The screenshot follows.)"; last_img = (c.name, img)
            messages.append({"role": "tool", "tool_call_id": c.id, "content": txt})
            emit(toolFinished(c.id, r.isError, txt, img))
        if last_img:
            messages.append(user_image_msg(f"Screenshot returned by {last_img[0]} (sent by Zeptap, not typed by the user):",
                                           f"data:{last_img[1].mimeType};base64,{last_img[1].data}"))
            drop_old_screenshots(keep=3)   # "[older screenshot removed]"
        save()   # images -> "[screenshot]" in openrouter/<id>.json
    notice("Stopped after 200 steps. Send another message to keep going.")
```

## 5. Claude Code runner

### 5.1 Launch
[C] `LineProcess.c @0x1000c15dc` (args), `@0x1000c1cf0` (env, cwd, NSTask), and `ClaudeRunner.c @0x1000c0610` (model and prompt tweaks).

```
<claude> -p \
  --input-format stream-json --output-format stream-json --verbose --include-partial-messages \
  --model <modelID>[1m] \
  --mcp-config '{"mcpServers":{"zeptap":{"type":"http","url":"<mcpEndpoint with ?phone&chat[&lead]>"}}}' \
  --strict-mcp-config \
  --tools "" \
  --allowedTools mcp__zeptap \
  --setting-sources "" \
  --settings '{"disableAllHooks":true}'            # or {"disableAllHooks":true,"fastMode":true} when Fast mode is on
  --append-system-prompt "<lead or sub-agent prompt, §3.1/3.2>" \
  [--thinking-display summarized]                   # dropped if CLI says "unknown option '--thinking-display'"
  [--effort <low|medium|high|xhigh>] \
  (--session-id <UUID> | --resume <UUID>)           # --session-id on first launch, --resume afterwards
```

- **What the flags do.** `--tools ""` turns off every built-in Claude Code tool: no Bash, Read, Edit or web. `--allowedTools mcp__zeptap` auto-approves the Zeptap MCP tools. `--setting-sources ""` ignores the user's and the project's settings and CLAUDE.md. `--strict-mcp-config` ignores the user's other MCP servers. **The agent sees only the phone.** [C for literals; I for intent]
- The `--settings` dictionaries were decoded from static objects `0x100484270` and `0x100484300`. `--thinking-display summarized` was decoded from `0x1004842b8`. When stderr contains "unknown option '--thinking-display'", a global flag drops the option and the CLI is relaunched [C] `LineProcess.c @0x1000c50fc` region (`DAT_1004842a8 = 1`).
- **The model string** gets `"[1m]"` appended when the extended (1M) context window is chosen [C] `ClaudeRunner.c @0x1000c0610`.
- **Ultrathink**: when the Ultrathink trait is on and the message doesn't already match `\bultrathink\b` (case-insensitive regex), the user text is prefixed with `"Ultrathink:\n"` [C/I] (same function).
- **Environment** [C] `LineProcess.c @0x100022f50, @0x10002313c, @0x1000c1cf0`:
  - The inherited `ProcessInfo.environment` minus `ANTHROPIC_API_KEY` and `ANTHROPIC_AUTH_TOKEN`, so the user's Claude subscription login is used and never an API key [C strings; I removal semantics].
  - `PATH` = the login-shell PATH captured by `$SHELL` (default `/bin/zsh`) running `printf '%s\n%s\n%s\n' '__ZEPTAP_PATH_START__' "$PATH" '__ZEPTAP_PATH_END__'` with an 8 s timeout. The fallback is `/usr/bin:/bin:/usr/sbin:/sbin` [C] `@0x100021b60, @0x100022248`. The shell flags are in a static array that wasn't decoded [I: probably `-l -i -c`].
  - `MCP_TOOL_TIMEOUT=600000` when unset, then **`660000` for chat turns**.
  - `CLAUDE_CODE_DISABLE_1M_CONTEXT=1` only when the context window is explicitly `.standard` (condition `ctx < 0x100 && ctx != nil`). It is not set when no window is chosen (nil) or when `.extended` is chosen [C] `@0x1000c1cf0`.
- **cwd = `~/Library/Application Support/Zeptap/agent-workspace`** [C] `@0x10001f668` ("agent-workspace", created on first use) and `@0x1000c1cf0` (`setCurrentDirectoryURL`). On the user's Mac this directory exists and is empty.
- **Executable lookup**: PATH, `~/.local/bin/`, `~/.claude/local/`, `/opt/homebrew/bin/`, `/usr/local/bin/` (checked with `isExecutableFileAtPath`) [C] `@0x100022770`.

### 5.2 stdin/stdout protocol
- **One long-lived process per chat** (`ClaudeRunner.process`, `processModel`, `processLaunch`). It is relaunched when the model or launch options change [I from fields]. If only the model changed on a live process, `{"type":"control_request","request_id":"zeptap-<n>","request":{"subtype":"set_model","model":…}}` is sent instead [C] `@0x1000c0e14, @0x1000c2204`.
- **User turn** [C] `@0x1000c240c`:
  ```json
  {"type":"user","message":{"role":"user","content":[{"type":"text","text":"…"}]},"parent_tool_use_id":null,"session_id":"<UUID>"}
  ```
- **Interrupt**: a `control_request` with `{"subtype":"interrupt"}`. On timeout the log reads "claude: interrupt timed out, stopping the process" and the process is terminated [C] `@0x1000c28d8, @0x1000c2cc8`.
- **Output parsing** (one JSON object per line, from LineProcess `onLine`) [C] `@0x1000c2dd0`:

  | Event | Action |
  |---|---|
  | `stream_event` → `message_start` | thinking indicator |
  | `content_block_start` / `content_block_delta` with `text_delta` | live text |
  | `thinking_delta` | live reasoning |
  | `assistant` → `message.content[]` with `text` | text, if no deltas were seen (`sawTextDelta`) |
  | `assistant` → `tool_use{id,name,input}` | `toolStarted` |
  | `user` → `content[]` with `tool_result{tool_use_id,content,is_error}` | `toolFinished` (image included) |
  | `rate_limit_event` with `rate_limit_info.status == "rejected"` | "You've hit your Claude usage limit. It resets `<resetsAt>`." |
  | `assistant.error == "authentication_failed"`, or stderr "not logged in", "please run /login", "invalid api key", "oauth token has expired" | `signedOut` (`@0x1000c5bd0`) |
  | `result` | **ends the turn**. `subtype success`; `is_error` gives "Claude stopped with an error."; `errors` containing "No conversation found" sets `sessionLost` |

- On session loss there's a new `--session-id` and the notice "Claude couldn't find the earlier conversation, so it's starting fresh without that context." [C] `ClaudeRunner.c @0x1000c084c`.
- On process exit the message is "Claude Code stopped: exit code N" plus the stderr tail (last 20 lines, `stderrTail`, cap `0x13 < n`) [C] `@0x1000c5320`, `@0x1000c50fc` region.
- "Couldn't start Claude Code: …" [C] `@0x1000c1274`.

### 5.3 Install and status
- **Install**: `/bin/bash` runs `curl -fsSL https://claude.ai/install.sh | bash` with a 300 s timeout [C] (`AgentStatusCard.c @0x10001b76c`, literal `0x100410650`). The argv (`-c` / `-lc`) is a static array that wasn't decoded [I]. ANSI codes are stripped from the output with `\[[0-9;?]*[A-Za-z]`. On failure: "Installing Claude Code failed: exit N" [C] `@0x10001bd84`.
- **Login status**: the JSON result carries `loggedIn`, `email` and `subscriptionType` [C] `ZeptapApp.c @0x10001a7c8`. The exact subcommand is in a static array [I: `claude auth status --json`]. Errors: "Couldn't read Claude Code's login status. Update Claude Code (`claude update`) if this persists.", "Claude Code didn't answer in time."
- **Login** opens the browser and accepts a pasted code ("Paste the code from your browser") [C] `AgentStatusCard.c @0x100042498`.

## 6. Codex runner

- **Launch** [C] `LineProcess.c @0x1000c6f80`, with cwd agent-workspace and the same environment builder:
  ```
  <codex> app-server --listen stdio:// \
     -c mcp_servers.zeptap.url="<mcpEndpoint>" \
     -c mcp_servers.zeptap.enabled=true \
     -c mcp_servers.zeptap.tool_timeout_sec=660
  ```
- **Protocol**: JSON-RPC 2.0 over stdio, one JSON object per line [C] `CodexRunner.c @0x1000c888c, @0x1000c919c`. Pending requests are kept in `pending[Int: Result]`.
  - `initialize {clientInfo{name:"zeptap",version}, capabilities{experimentalApi:…}}`.
  - `thread/start {model, approvalPolicy:{granular:{mcp_elicitations:false, rules:false, sandbox_approval:true}}, sandbox:"read-only", cwd:<agent-workspace>, developerInstructions:<prompt §3.1/3.2>, ephemeral:false}` [C] `@0x1000ca084, @0x1000c77f0`. The granular dict was decoded from `0x100484480`; the meaning of each bool is [I]. The result is `thread.id` → `threadID`, or else "Codex didn't start a conversation."
  - `thread/resume {threadId, excludeTurns}` on a reopened chat. "thread not found" gives "Codex couldn't find the earlier conversation, so it's starting fresh without that context." [C] `@0x1000c7c1c, @0x1000c7e34`.
  - `turn/start {threadId, input:[{type:"text",text}], model, effort, serviceTier, summary:"auto"}` [C] `@0x1000c80bc`. The result `turn.id` → `turnID`.
  - `turn/interrupt {threadId, turnId}` on stop [C] `@0x1000c8da0`.
- **Notifications handled** [C] `@0x1000cae30`:

  | Notification | Effect |
  |---|---|
  | `item/agentMessage/delta` | text |
  | `item/reasoning/summaryTextDelta`, `summaryPartAdded`, `textDelta` | reasoning |
  | `item/started` with `item.type == mcpToolCall{server,tool,arguments}` | `toolStarted("mcp__"+…)` |
  | `item/completed` with `mcpToolCall` (`result` / `error.message` / "Failed") | `toolFinished` |
  | `item/completed` with `agentMessage.text` | final text |
  | `turn/completed` | ends the turn |
  | `error {willRetry}` | ignored when `willRetry`, since **Codex retries itself**; otherwise "Codex hit an error." plus `additionalDetails` |

- **Server→client requests** [C] `@0x1000ca6a4`:

  | Request | Response |
  |---|---|
  | `mcpServer/elicitation/request` from server `zeptap` | `{action:"accept", content:…}` |
  | `item/commandExecution/requestApproval`, `item/fileChange/requestApproval` | `{decision:"decline"}` |
  | `execCommandApproval`, `applyPatchApproval` | `{decision:"denied"}` |
  | `item/tool/requestUserInput` and anything else | JSON-RPC error "Zeptap doesn't support <method>" |

  The log line reads "codex: unhandled request …".
- **Auth errors** (`401`, "unauthorized", "not logged in", "missing bearer", "refresh token") produce `signedOut` [C] `@0x1000cc844`. Other messages: "Codex exited (code N)", "Codex lost its connection: …" ("failed to connect to websocket"), "Codex isn't running".
- **Install** [C] `AgentStatusCard.c @0x10001c030 … @0x10001dfb4`:
  1. `GET https://api.github.com/repos/openai/codex/releases/latest` with `Accept: application/vnd.github+json`.
  2. In `assets[]`, find `name == "codex-aarch64-apple-darwin.tar.gz"` and take `browser_download_url` and `digest` (`sha256:<hex>`). If none: "Couldn't find a Codex download for this Mac."
  3. `URLSession.download`, then `/usr/bin/shasum -a 256` and a compare with the digest, lower-cased. On mismatch: "The Codex download didn't match its checksum."
  4. `/usr/bin/tar -xzf` into a temp dir `zeptap-codex-<UUID>`.
  5. Move `codex-aarch64-apple-darwin` to `~/Library/Application Support/Zeptap/bin/codex` (the dir is "bin", `LineProcess.c @0x10001f5cc`).
  - Errors: "Installing Codex failed: …", "Couldn't unpack Codex: …".
- **Status** goes through `app-server` with `initialize` and `account/read` [C] `LineProcess.c @0x100013780, @0x100015c00`.

## 7. LineProcess (subprocess wrapper)

- Fields [C] swift-types: `process: NSTask, stdin: NSPipe, buffer: Data, errBuffer: Data, onLine((String)->()), onStderr((String)->()), onExit((Int32)->())`.
- Stdout bytes are buffered and split on `\n`. Each complete line goes to `onLine`, stderr lines to `onStderr`, and `terminationHandler` to `onExit` [I from fields and imports].
- Writes are JSON plus `\n` to the stdin pipe [I].
- A separate one-shot helper, `run(_:_:input:env:cwd:timeout:)`, runs short commands (install, status, PATH probe, shasum, tar) with a timeout [C string `0x1004103c0`].

## 8. Sessions, chats and runs

- **One `ChatSession` per open chat.** `_chatID` is a UUID, `role` is lead or sub, and `runners` is a dict keyed by runtime holding a live runner [C] swift-types.
- **Which run belongs to which chat** [I from field names, plus the runtime file on the user's Mac, where a `claude` chat stores a UUID `sessionID`]:

  | Runtime | `SavedChat.sessionID` holds |
  |---|---|
  | claude | the `--session-id`/`--resume` UUID (Zeptap generates it) |
  | codex | the thread id |
  | openrouter | the conversation file id |

  On reopen, `pendingResume = (runtime, id)` triggers resume on the next turn.
- **Turn lifecycle** [I]:
  1. `_isRunning = true`.
  2. The runner streams `AgentEvent`s into `_items`.
  3. At turn end, the goal check (§9) may post the auto-continue message.
  4. The session is saved.
- Messages typed during a turn are queued in `_queued` ("Queue (Return): sends when Zeptap finishes this turn", "Stop this turn and send it now") [C] `ChatPanel.c`, `QueuedMessage.c`.
- **Idle reset**: a 60 s timer (`Task.sleep(60e9)`) checks `lastActivity`. After ≥1800 s idle with no turn running it calls the new-chat routine `shared__fn_100086aa0`, which makes a fresh UUID and clears the items; the old chat stays in history [C threshold and timer, `ChatSession.c @0x100086348, @0x1000864d8`; I that it is "new chat"].
- Telemetry names such as `chat_turn_finished` and `subagent_started` exist (PostHog, out of scope).

## 9. Goal loop (keeps long tasks going)

`ChatGoal {text, started: Date, duration: Double? (minutes*60), nudges: Int, idleNudges: Int}` [C] swift-types.

```python
on set_goal(goal, minutes?):  session.goal = ChatGoal(goal, now, minutes*60 if minutes else None, 0, 0)
on every phone tool result:   result += chatNote(goal)      # "[Goal running for …]" (§3.6)
on end_goal(status, reason):  session.goal = None; return "Goal ended after …. Now give the user your report."
on turn end (ChatItem.c @0x10008b9d8):
    if goal is None or a queued user message exists: return   # [I] the optional checked is String?-shaped, likely _queued
    did_work = any tool items in the turn
    goal.idleNudges = 0 if did_work else goal.idleNudges + 1
    if goal.duration and elapsed >= goal.duration:
        notice("Goal time is up after <t>."); goal = None; return
    if goal.nudges < 60 and goal.idleNudges < 2:            # constants 0x3c and 2
        goal.nudges += 1
        send_as_user("(Automatic message from Zeptap, not the user.) Your turn ended, but your goal isn't finished: …")
        if goal.duration: notice("Keeping at it · <remaining> left")
    else:
        notice("Goal stopped: the agent stopped making progress."); goal = None
    on runner error: notice("Goal stopped: the agent hit an error.")
```
[C for the constants 60 and 2, the strings and the time check. I for the exact `did_work` predicate, which tests ChatItem.kind bits `0xc000`.]

**ask_user** [C] `PendingQuestion.c`: it sets `_question` and suspends on `answerWaiter` (a CheckedContinuation) for **10 minutes**. Sub-agents in this state show status `asking` ("waiting for the user to answer its question"). If the chat has been closed: "This chat isn't open any more, so the user can't see a question."

## 10. AgentHub: multiple phones in parallel

- **One `AgentHub` per lead chat**: `agents: [SubAgent]`, `selected`, `lead: ChatSession`, `accounts`, `mcpEndpoint`, `phones: () -> [MCPPhoneSummary]` [C] swift-types.
- **`SubAgent {id: "a1"…, lead: UUID, task, phone: ChatPhone, session: ChatSession(role: .sub(lead:id:task:))}`**. Status is one of `working | asking | done | failed | stopped` [C].
- **start_agent** [C] `ZeptapApp.c @0x10002f400`:
  1. Resolve the phone by id or name; on failure: `No iPhone matches "x". Call list_phones; known phones: …`.
  2. Reject the lead's own phone: "… is your own iPhone: use your phone tools on it directly."
  3. **One sub-agent per phone**: "… is still working on …. Wait for it, message it or stop it first."
  4. The sub-agent **uses the lead's runtime and model** [I]. Evidence: start_agent names the runtime ("Claude Code / Codex / OpenRouter isn't installed on this Mac"), and the UI tooltip reads "Uses the same model as …". If that CLI is missing: "Claude Code / Codex / OpenRouter isn't installed on this Mac."
  5. Reply: "Started a1 on <phone>. It works in parallel with you; call wait_for_agents for its report."
- **wait_for_agents** (default 120 s, max 600) returns per agent: "working for …", "done in …", "failed after …", "stopped after …", plus `Task:`, `Latest step:`, `Error:`, `Report:` [C] `ChatItem.c @0x1000304e4`. On timeout it adds "Still working: …. Call wait_for_agents again to keep waiting." [C] `@0x100032b58`.
- **message_agent** queues the message: "… is working; it gets your message when its current turn ends." / "Sent to …". **stop_agent** cancels the turn ("Stopped a1 on …") [C] `@0x10002dbc4`.
- **Concurrency.**
  - Each SubAgent is a full ChatSession with its own runner process (claude, codex app-server, or an OpenRouter Task), all running at once.
  - At the MCP server, calls are serialised per phone by `lanes[String: AsyncLock]` ("Calls for different phones run side by side; calls for the same phone take turns") [C] `ZeptapMCP/MCPServer.c`, literal `0x10041d9a0`.
  - There is a guard, "Zeptap is busy with another iPhone right now, so it can't `<verb>` this one. Try again in a moment." with "mcp: switched to …" [C] `ZeptapApp.c @0x100113c94`. That suggests a shared resource, such as the active Bluetooth HID link, that must switch between phones. The HID/Bluetooth agent (doc 01/02) should confirm.
- **Persistence of sub-agents.** Each sub-agent chat is saved as its own `SavedChat` with `parent = lead chat id`, `agentID = "a1"` and `task` [C fields; I usage].
- **Scheduling and automation: none found.** Search: `sched|cron|recur|daily|repeat|automat|warm` over `strings_xrefs.tsv`, over every inline `/* "…" */` annotation in `Zeptap/*.c`, and over type and field names in `_meta/swift-types.txt`. The only hits are UI or link strings ("pausing automatic reconnects", "Hide the AssistiveTouch button automatically"), `isScreenSizeRefreshScheduled`, `isPrewarmed`, SwiftUI `PeriodicTimelineSchedule` and the goal auto-continue message. `Supervisor` (`Supervisor.c`, `ZeptapApp.c @0x100204a4c…@0x10020ca7c`) only watches link health: USB frames ("no frames for 3 s"), Bluetooth reconnect backoff, AssistiveTouch re-enable, and Mac wake. **There is no task queue, timer-driven agent run or recurring warmup in 0.6.0.** Warmups exist only as skill guidance, with stage limits kept off-app at `https://zeptap.com/docs/playbooks/{tiktok,instagram}-warmup.md`. Sub-agent "scheduling" is just LLM-driven fan-out from the lead.

## 11. Skills

- **Location and loading** [C] `ZeptapApp.c` (literal "Skills", ~line 7688) and `ZeptapMCP/AsyncLock.c @0x100281944` (mis-named; the skill loader).
  - The loader enumerates `Contents/Resources/Skills/*/SKILL.md` with `contentsOfDirectoryAtURL`; the directory name is `lastPathComponent`.
  - It parses YAML-ish frontmatter between `---` lines for `name:` and `description:` (`AsyncLock.c ~4339–4412`).
  - The result is `MCPSkill {name, description, body}` [C] swift-types, stored in `MCPServer.skills`.
- **Into context**:
  - **Progressive disclosure.** Only `- name: description` lines go into the MCP `instructions` (§3.3), and so into every runtime's system context.
  - The **body** is returned only when the agent calls `load_skill(name)`, as a tool result. The agent prompt says to load before working in that app. No skill text is pinned into the system prompt.
- **Conventions in the bundled skills** (`zeptap-src/Skills/{tiktok,instagram}/SKILL.md`):
  - Coordinates are fractions of the screenshot (`x 0.4w`, `y 0.65h`), re-found on every screenshot and never reused.
  - Sections: Screen map, Gestures (Want / Do / Check table), Reading a post/video (on-topic test), Running a session (numbered loop), Report template, Recovering (You see / Do table), Stop and hand over (exact strings that trigger `end_goal blocked`), and What needs the user's say-so.
  - Video feeds use `settle_ms 800` on every gesture, and "screen still moving" is normal there.
- **TikTok skill**:
  - **Screen map.** A labelled tab bar (`Home`, `Friends`/`Shop`, `+`, `Inbox`, `Profile`, so `tap_text` works). Top tabs `Following` / `For You`. The right rail at x 0.88–0.95w, y 0.45–0.88h holds avatar+follow `+`, heart (find it via the like count with `find_text`), comments, bookmark, share and the sound disc. Bottom-left holds the username, caption and sound. Ads show `Sponsored`/`Ad`.
  - **Gestures.** Next video: `flick up` from (0.4w, 0.65h), falling back to `drag` (0.4w, 0.78h)→(0.4w, 0.22h) at 300 ms. Like: `double_tap` (0.45w, 0.45h), which can't un-like. Pause: a single tap. Keep away from the rail, the caption and 5% screen edges.
  - **Session loop.**
    1. `set_goal`.
    2. `open_app TikTok` → For You.
    3. Per video: skip off-topic, ads and LIVE with no wait. On-topic: `wait` 2–6 s, `double_tap`, check the heart is red, count it.
    4. If fewer than 1 in 5 of the last 15 videos are on-topic, run a Search detour (magnifier, topic term, `enter`, first result) and loop there.
    5. Likes stay at ≤2–3 per minute, or the user's limits / warmup day limits.
    6. Keep a tally, go `home` at the end, then report.
  - **Report template.**
    ```
    TikTok session: <minutes> min on <topic>
    Videos watched: <n> (<n> on-topic, <n> ads/LIVE skipped)
    Liked: <n>
    Searches: <terms, or none>
    Feed fit: <…>
    Pushback: <none, or the exact message>
    ```
  - **Stop triggers.** "You're tapping too fast", "You're visiting too frequently", "Too many attempts", any restriction, ban or guidelines notice, CAPTCHA ("Drag the slider to fit the puzzle", "Verify to continue"), and login screens. Never solve a CAPTCHA.
  - **Needs say-so.** Follow, comment, reply, share, repost, save, DM, duet/stitch, shop, live, gift, post and settings. Comments are drafted first: specific to the post, plain ASCII, no links. Posting goes as far as the final screen, then waits for the go-ahead.
- **Instagram skill**:
  - **Screen map.** An unlabelled tab bar (Home, Reels, Messages, Search/Explore, Profile; order varies, so identify by shape). Post anatomy: header with `Follow` and `Sponsored`/`Suggested`, media (carousel dots or "1/5"), action row (heart, comment, repost, share, save), then caption and comments. Reels has a right rail. Search has result tabs.
  - **Gestures.** Next post: `drag` (0.5w, 0.78h)→(0.5w, 0.3h) rather than flick. Next Reel: `flick up` from (0.4w, 0.6h). Like: `double_tap` the media. Carousel: `flick left`. Leave a story: `flick down`. Avoid sideways swipes, which open the camera or DMs. Use `settle_ms 800` only on Reels and video.
  - **Session.** Split the time: about ¼ Home, ½ Reels, ¼ Search/hashtags. Waits are 1–3 s for photos and 2–6 s for video. Likes stay at ≤2–3 per minute. "You're all caught up" means carry on into the suggested posts or move to Reels.
  - **Report template.**
    ```
    Instagram session: …
    Seen: … feed posts, … Reels, … from search
    Liked: …
    Searches: …
    Feed fit: …
    Pushback: …
    ```
  - **Stop triggers.** "Try Again Later", "We restrict certain activity to protect our community", "Action Blocked", "We suspect automated behavior on your account", identity checks (code, selfie, CAPTCHA), and login screens.
  - **Needs say-so.** Same list as TikTok, plus story replies. The keyboard Return key sends, so take care in comments and DMs.

## 12. Persistence formats

Root: `~/Library/Application Support/Zeptap/` (`URLsForDirectory(.applicationSupportDirectory)` + "Zeptap"; `_shared.c @0x100058044`).

```
Zeptap/
  chats/<chatUUID>.json            SavedChat (JSONEncoder, default strategies)
  chats/<chatUUID>/<itemUUID>.jpg  full-size screenshots per tool item
  openrouter/<conversationId>.json OpenRouter message array ([screenshot] placeholders)
  agent-workspace/                 cwd for claude / codex subprocesses (empty)
  bin/codex                        auto-installed Codex binary
```

- **SavedChat** [C] swift-types CodingKeys, plus the structure of the user's file (no personal content copied). Dates are `Double` seconds since 2001-01-01 (Foundation's default `Date` encoding) [C from the file].
  ```jsonc
  {
    "id": "UUID", "title": "string", "created": 816000000.0, "updated": 816000400.0,
    "phone": {"address": "aa-bb-cc-dd-ee-ff", "name": "Test iPhone", "model": "iPhone15,2"},   // ChatPhone; model optional
    "runtime": "claude" | "codex" | "openrouter",                 // optional
    "modelID": "sonnet",
    "sessionID": "UUID-or-thread-or-conversation-id",              // optional
    "parent": "lead chat UUID", "agentID": "a1", "task": "…",     // sub-agent chats only
    "items": [
      {"kind": "user", "text": "…", "title": "", "isError": false, "date": 816000001.0, "duration": 12.3},
      {"kind": "reasoning", "text": "…", "title": "", "isError": false, "date": 816000002.0, "duration": 0.03},
      {"kind": "tool", "title": "Tap · x 120 y 340", "text": "[Phone] tap done; settled in 900 ms",
       "isError": false, "date": 816000003.0,
       "image": "<base64 JPEG thumbnail, ~240 px high, quality 0.7>", "imageFile": "<itemUUID>.jpg"},
      {"kind": "assistant", "text": "…", "title": "", "isError": false, "date": 816000004.0},
      {"kind": "notice" | "error", "text": "…", "title": "", "isError": false, "stopped": true}
    ]
  }
  ```
  - `Item.Kind` = `user | assistant | reasoning | tool | error | notice` [C].
  - `image` is a small inline thumbnail (JPEG quality 0.7, `SavedChat.c` ~4635). The full screenshot is a separate `.jpg` (quality 0.85, `ChatItem.c` ~7252), 592×1280 in the sample.
  - Tool `title` is a human label such as "Open App · "X"", "Tap Text · "X"", "Tap · x N y N", "Wait", "Home", "End Goal". Tool `text` is the MCP result text starting with `[<phone name>]` [C from the file].
  - `stopped` is optional [C].
- **ChatHistory** lists chats per phone ("No chats on this iPhone yet.", "Not linked to an iPhone") [C] `ChatHistory.c @0x1001fb814`.

## 13. Guardrails (what the agent is told not to do)

The guardrails come in three layers, all quoted verbatim in §3.

- **The prompt.**
  - Never send, post, comment, follow, buy, pay, delete or change account or security settings without a clear request. Likes, watching and browsing are fine when part of the task.
  - No shell or file access.
  - Stop for logins, passwords, verification, CAPTCHAs, app limits and warnings, or a locked-out phone. Leave the screen as it is, call `end_goal blocked`, and quote the screen.
  - Ask with `ask_user` rather than guess when the answer is risky.
  - Sub-agents only for other phones.
- **The MCP instructions.**
  - Never type a passcode; call `unlock`, which uses the passcode saved in the Keychain, "Never leaves this Mac".
  - Don't submit, send, buy or delete unless asked.
  - type_text is US-ASCII only; verify the result.
- **The skills.** Explicit say-so lists, exact stop strings, like-rate caps (≤2–3 per minute), drafting comments for approval, stopping before the final Post/Share, and never solving CAPTCHAs.
- **Technical enforcement.**
  - Claude: `--tools ""`, `--allowedTools mcp__zeptap`, `--strict-mcp-config`, `--setting-sources ""`, `disableAllHooks`.
  - Codex: `sandbox:"read-only"`, cwd an empty workspace, and command/file-change approvals auto-declined.
  - OpenRouter: only MCP tools are exposed.
  - The 200-step cap, the nudge cap of 60 per goal, stopping after 2 idle turns, the 10-minute ask timeout, and `minutes` limited to 1–240 (stated in the schema).

## 14. Rebuild plan

1. **The MCP server first.** Everything else talks to it.
   - Streamable HTTP at `/mcp` on 127.0.0.1, with query scoping `phone`, `chat` and `lead`.
   - Per-phone async lanes.
   - The instructions text built as header + loop + skills list.
   - `load_skill` serving SKILL.md bodies.
   - Chat tools (`ask_user`, `set_goal`, `end_goal`) routed by `chat=` to the session.
   - Lead tools only when `lead=` is present.
   - A `chatNote` hook that appends the goal status to every phone-tool result.
   - Phone tools come from docs 01–03.
2. **A runner interface** `send(text, model, options, onEvent) / interrupt() / resume(id)` emitting the 8 `AgentEvent` cases.
   - **OpenRouter runner**: the loop in §4.6. Keep 3 screenshots, give one image per step as a user message, cap at 200 steps, keep `reasoning_details`, and save JSON with image placeholders. Add what Zeptap lacks: retry with backoff on 429/5xx, and per-turn `usage` capture (send `usage:{include:true}`) for cost tracking, which our spend rules need.
   - **Claude runner**: spawn with the exact argv in §5.1, cwd an empty workspace, strip `ANTHROPIC_*`, set `MCP_TOOL_TIMEOUT=660000`, write stream-json user lines, parse per §5.2, use `--session-id` then `--resume`, and retry once without `--thinking-display` if the CLI rejects it.
   - **Codex runner**: `app-server --listen stdio://` with the three `-c` overrides, `thread/start` (read-only sandbox, `developerInstructions`), `turn/start`, and the auto-replies for approvals and elicitations.
3. **Session layer**: a ChatSession per chat, a queued message during a turn, the goal and nudge state machine (§9; constants 60 / 2 / time box), ask_user with a 10-minute continuation, and a 30-minute idle reset.
4. **The hub**: one sub-agent per other phone, inheriting the lead's runtime and model, with `wait_for_agents` (120/600 s), `message_agent` queued for the next turn boundary, and `stop_agent`. Persist sub-chats with `parent`, `agentID` and `task`.
5. **Persistence**: the SavedChat JSON as in §12, with thumbnails inline and full JPEGs on the side. Store dates as ISO-8601 in our version, which is easier for the VM and ClickHouse.
6. **Skills**: the same folder format (frontmatter `name` / `description` plus a markdown body) and the same progressive disclosure. Port the TikTok and Instagram skills, which our licence covers, and add our own (YouTube Shorts, Trend Radar capture). Warmup stage limits should live in skill files, not on an external URL.
7. **What's missing in Zeptap that we should add**:
   - A real scheduler for recurring warmups: cron-like jobs per phone and account, run as a lead chat with `set_goal(minutes)`.
   - Token and cost accounting per run.
   - Retry and backoff.
   - A run log per job outside the chat UI.
8. **Installers**: the Claude `curl -fsSL https://claude.ai/install.sh | bash`. Codex from the GitHub latest release, asset `codex-aarch64-apple-darwin.tar.gz`, verified against its `digest` with sha256 and unpacked with `tar -xzf` to `…/bin/codex`.

### Open items (not resolved in this pass)
- The exact argv of `/bin/bash` (install) and `$SHELL` (PATH probe), and the `claude` login-status subcommand. They sit in static arrays and could be read with `04-scripts/rd.py` given the right data addresses.
- What each bool in the granular `approvalPolicy` means.
- The exact `did_work` predicate in the nudge logic.
- Whether the server truly gates leadTools on `lead=`. The client side is confirmed; the MCP server side needs `MCPServer.c` around `@0x100279610`.
