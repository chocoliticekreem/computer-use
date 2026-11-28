# 03: Zeptap 0.6.0 MCP server, tool surface and connector installers

Scope: the `ZeptapMCP` module (MCPServer, HTTPRequest, AsyncLock, ToolRunner, MCPPhone*, MCPSkill), the `--stdio` bridge, and the agent-config installers (`Zeptap.Connector`). Licensing, billing and keys are out of scope, so they're only named as hooks.

Sources: the decompiled pseudo-C at `<scratchpad>/zeptap-decomp/`. Static Swift arrays and dictionaries (the JSON-schema fragments, argv arrays and headers) were decoded straight from `Zeptap-arm64` with a small reader, `<scratchpad>/zeptap-work/03scripts/rd2.py`.

Labels:
- **[C] confirmed** means it was read directly from code, string literals or decoded static data. Citations give the file and function address.
- **[I] inferred** means it was reasoned from the call shape, constants or neighbouring code.

Many function names are misattributed by address, so citations give the address plus the real role. For example, `TextRecognizer__fn_100275008` is really the HTTP response writer, and `AsyncLock__fn_10027cdf4` is really the lane and dispatch step.

---

## 1. Transport

| Item | Finding | Evidence |
|---|---|---|
| Listener | Uses `NWListener` with `NWParameters.tcp`, and `requiredLocalEndpoint = 127.0.0.1:<port>`, so it only binds loopback. It logs `mcp: listening on http://127.0.0.1:<port>/mcp`. | [C] `ZeptapMCP/MCPServer.c` `0x100276a48` |
| Port | **Fixed at 47801** (`0xbab9`), passed to `MCPServer.init(..., port:)` from `AppModel.lazy mcp`. It isn't configurable and isn't dynamic. The `--stdio` bridge also hardcodes 47801. | [C] `Zeptap/_shared.c` `0x1000470a4` (`MCPServer__helper_1002768a4(uVar3,uVar6,0xbab9)`); [C] `Zeptap/ChatHistory.c` `0x1002039a0` (`local_a8 = 0xbab9`) |
| URL | `http://127.0.0.1:47801/mcp`. The router uses `path.hasPrefix("/mcp")`, so query strings are allowed. | [C] `0x10027811c`, `shared__fn_1002769a8` |
| Protocol | **Streamable HTTP, JSON responses only** (it never streams SSE). `POST /mcp` takes a JSON-RPC object or batch array. `DELETE /mcp` returns 200 with an empty body. Any other method returns `405 Method Not Allowed` with `Allow: POST, DELETE`, so `GET` (an SSE stream) is refused. A path other than `/mcp` returns `404` with body `not found`. | [C] `0x10027811c`; the `Allow` header was decoded from `DAT_10048d310` |
| HTTP framing | Uses HTTP/1.1. Header names are lower-cased and the body is read by `content-length`. Every response carries `Content-Length` and **`Connection: close`**, so each request needs a new TCP connection. Receive chunks are up to 1 MiB (`0x100000`). | [C] request parser at `TextRecognizer__fn_100273d50` (it has the strings `content-length` and `\r\n\r\n`); response writer at `TextRecognizer__fn_100275008` (`HTTP/1.1`, `\r\nContent-Length: `, `\r\nConnection: close\r\n`); `MCPServer.c` `0x100277018` and `0x100277a48` (`receive(1, 0x100000)`) |
| Response headers | `Content-Type: application/json` and `Mcp-Session-Id: <sessionID>`. | [C] `0x10027811c`, `0x100278d84`, `0x1002792b8` |
| Session | `sessionID = UUID().uuidString` is created once per server instance, not per client. It's echoed on every response. **The incoming `Mcp-Session-Id` is never read or validated** (there's no lower-case `mcp-session-id` literal in the module). | [C] `MCPServer__helper_1002768a4` (UUID at `+0x30`); [I] the absence of any check |
| Auth | **None.** There is no Authorization, Origin or Content-Type check, and no token. The only protection is the loopback bind. The UI says "Any MCP client that supports Streamable HTTP can connect to this address. It only accepts connections from this Mac." | [C] strings (`ConnectorList__helper_1001e9284`); [I] no auth strings in ZeptapMCP |
| Batches | A JSON array is handled element by element (`0x100278cf4` loop). If any responses exist, it returns 200 with an array. If none do (all notifications, or an empty array), it returns **202**. | [C] `0x10027811c` (empty array gives `0xca`), `0x100278d84` (no responses gives `0xca`, else 200) |
| Notifications | A message with no `id` is never answered (the dispatcher returns nil), so a single notification gets **202** with an empty body. | [C] `0x100279610` (the no-`id` path returns 0); `0x1002792b8` (`0xca` when nil) |
| Errors | `-32700 "parse error"` (bad JSON, HTTP 200). `-32600 "invalid request"` (the body is neither an object nor an array). `-32601 "method not found: <m>"`. | [C] `0x10027811c` (`0xffff…8044`, `0xffff…80a8`), `0x100279610` (`0xffff…80a7`); error envelope at `ToolRunner__fn_10027fb38` |
| Result envelope | `{"jsonrpc":"2.0","id":<id>,"result":{...}}` | [C] `MCPServer__fn_10027f410` |

### 1.1 Methods handled (`MCPServer__fn_100279610`) [C]

- **`initialize`** returns:
  ```json
  {"protocolVersion": <client's params.protocolVersion, else "2025-06-18">,
   "capabilities": {"tools": {"listChanged": false}},
   "serverInfo": {"name": "zeptap", "version": "0.1.0"},
   "instructions": <built text, see §4>}
  ```
  The default version is decoded from `0x2d36302d35323032` plus `"18"`. The capabilities are `DAT_10048d3b8` and serverInfo is `DAT_10048d418`. The server echoes whatever version the client sends.
- **`ping`** returns `{}`.
- **`tools/list`** returns `{"tools": [...]}`. See §2 and §3.4 for filtering.
- **`tools/call`** returns a CallToolResult, described in §3.
- Anything else returns -32601. There are **no `resources/*` and no `prompts/*`** handlers. Skills are exposed through the `load_skill` tool and listed in the server instructions instead (§4).

### 1.2 URL query parameters (per-connection role) [C]

`MCPServer__fn_10027f298` reads three query items from the request path: `phone`, `chat` and `lead`. They're used as follows.

- **`?phone=<id>`** pins the connection to one iPhone. In `tools/call` it **overwrites `arguments.phone`** (`shared__fn_100282040(..., "phone")` in `0x100279610`). In `tools/list` the `phone` property is stripped from every schema, and `list_phones` is hidden unless `?lead=` is also set (`ToolRunner__fn_10027df94`). It also switches `instructions` to the single-phone intro (`ToolRunner__fn_10028f45c(param_1 = phone != nil)`), and in `list_phones` output that phone's line gets `(yours: your phone tools drive it)` (`ToolRunner__fn_10027e3b8`).
- **`?chat=<uuid>`** appends the in-app chat tools (`MCPServer.chatTools`, e.g. `ask_user`, `set_goal`, `end_goal`) to `tools/list` and routes calls to them through `callChatTool(chat, name, args)`. Those calls are logged as `mcp: <name> <args> (chat <id>)`. For `list_phones` with a chat id, `chatNote(chat)` is appended to the text (`ToolRunner__fn_10027f718`).
- **`?lead=<uuid>`** appends lead (orchestrator) tools (`start_agent`, `wait_for_agents`, `agent_status`, `message_agent`, `stop_agent`) and routes them through `callLeadTool`.
- The built-in agents build this URL in `ChatSession_Role__fn_10008f6a8` (`URLQueryItem(name:"phone"|"chat"|"lead")`) [C]. External connectors use the bare URL.

### 1.3 Concurrency: lanes and AsyncLock [C]

`MCPServer.lanes: [String: AsyncLock]`. `AsyncLock` has `busy: Bool` and `waiters: [CheckedContinuation]`, so it's a FIFO async mutex (`AsyncLock.c` `0x10027fe4c`/`0x10027ffc4`, continuation name `"acquire()"`).

For each phone tool call (`MCPServer__fn_10027cd2c` then `AsyncLock__fn_10027cdf4`, all on `MainActor`):
1. Read `args.phone` and trim whitespace. An empty value is treated as nil.
2. `laneKey = server.lane?(phone) ?? "main"`. In the app, the `lane` closure is `ZeptapApp__helper_100057168` → `0x10004bd18` → `0x10011332c`. It resolves the phone (by id or name, falling back to the active phone) and returns **that phone's id**. If the app model is gone it returns `"main"`.
3. Get or create `lanes[laneKey]`, then `await acquire()`.
4. Run the tool (§3) and release the lock, which resumes the next waiter (`ToolRunner__helper_100281674`, `CheckedContinuation.resume`).

The result is that **calls for different phones run in parallel, and calls for the same phone are serialised in FIFO order.** The instructions text says so too (§4). Every tool body runs on the MainActor; the waits are async sleeps, so they don't block other lanes.

The exceptions are as follows.
- `lock` and `unlock` act on the app's **active phone**. If the target isn't active, the app tries to **switch the active phone** to the target (`shared__fn_1001949ac`) and logs `mcp: switched to <name> to <lock|unlock> it`. It then runs `AppModel.LockTask` (`0x100187df8` to unlock, `0x100187380` to lock). If it can't switch, the result is `"Zeptap is busy with another iPhone right now, so it can't <lock|unlock> this one. Try again in a moment."` [C] `ZeptapApp__fn_100113c94`. [I] The switch is refused while the current active phone is busy. Side effect: the switch changes the default target for every client that omits `phone`.
- Codex is launched with `tool_timeout_sec=660`, so `wait` can run for up to 120 s and lead `wait_for_agents` for up to 600 s [C] (`LineProcess__fn_1000c6f80`).

### 1.4 Per-call flow inside `tools/call` [C] (`0x100279610`)

1. Parse `params.name` and `params.arguments` (missing arguments default to `{}`).
2. If `?chat=` is set and the name is in `chatTools`, call `callChatTool` and return. The same applies for `?lead=` and `leadTools`.
3. **`load_skill`** is handled in the server (§4.2), with no lane or phone.
4. Otherwise inject `phone` from `?phone=` and log `mcp: <name> <args>`.
5. Call `accessCheck()`. If it returns a message, the result is `{content:[{type:text,text:msg}], isError:true}`. This is the licence and plan gate; it's out of scope beyond naming the hook.
6. **`list_phones`** is answered from `server.listPhones()` without taking a lane (`0x10027c780`).
7. Anything else goes through lane acquire, then `resolvePhone(phone)`, which returns `.ready(MCPPhoneTarget)` or `.failed(msg)` (`ToolRunner__fn_10027d110`/`0x10027d4c4`).
   - `.failed(msg)` returns isError text. The app's message is `No iPhone matches "<x>". Call list_phones; known phones: <a, b | none>` (`ZeptapApp__fn_100111a90`).
   - If the phone isn't connected over Bluetooth, the resolver connects it on demand and logs `mcp: connecting <name> for a tool call`.
   - Otherwise a `ToolRunner(target, imageSize: imageSizes[target.id] ?? (591, 1280))` is built and the tool body runs (`ToolRunner__helper_1002851b4`).
8. After the tool runs (`ToolRunner__helper_10027d954`):
   - `imageSizes[target.id]` is updated with the size of the last screenshot.
   - **The first text content is prefixed with `"[" + target.name + "]" + (target.note ?? "") + " "`**. `note` explains degraded states, e.g. `" (<name> isn't plugged in over USB, so Zeptap can't see its screen: no screenshots or text search.)"` (`ZeptapApp__helper_100113668`).
9. `onToolCall(name, args, resultText, isError, durationSeconds)` feeds the UI activity log. Then the JSON-RPC result is returned.

`MCPPhoneTarget` = `{id, name, input: InputEngine, screen: ScreenStream?, screenOff: (() -> Bool)?, lock, unlock: (() async -> (Bool, String))?, note: String?}` [C, metadata]. **Each phone has its own `InputEngine` (Bluetooth HID peer) and its own `ScreenStream` (USB camera).** `screen == nil` means there's no USB, so the phone can be driven without visual verification.

---

## 2. Tool list (verbatim from `ToolRunner__fn_100288a3c`, built once via `swift_once`)

Every tool except `list_phones` and `load_skill` gets the `phone` property; it's never required (`ToolRunner__fn_10028b00c`). The six pointer tools also get `settle_ms` (`ToolRunner__fn_10028b238`). Tool order is as listed. No tool is called `swipe` or `press`: those jobs are `drag`/`flick` and `press_key`.

Shared property schemas [C, decoded static objects]:
```json
"phone":     {"type":"string","description":"Which iPhone: an id from list_phones (or its name). Defaults to the phone active in Zeptap."}
"x":         {"type":"integer","description":"X in screenshot pixels"}
"y":         {"type":"integer","description":"Y in screenshot pixels"}
"settle_ms": {"type":"integer","description":"Longest wait for the screen to settle before the screenshot, default 3000. In video feeds, where the screen never settles, pass ~800 to save time"}
```

| # | name | description (verbatim) | inputSchema properties (required) |
|---|---|---|---|
| 1 | `list_phones` | The iPhones connected to this Mac: id (pass it as `phone` to other tools), name, model, iOS version, whether it's the active phone, and whether it can be driven right now. | `{}` (none) |
| 2 | `screenshot` | Capture the iPhone screen (after it settles). Coordinates for other tools are pixels in this image. | phone |
| 3 | `find_text` | On-device OCR of the current screen. Returns each text line with its center (x,y) and box in screenshot pixels. Optional query filters lines (case-insensitive substring, or whole line with exact=true). | phone, `query` {type:string}, `exact` {type:boolean} |
| 4 | `tap` | Tap a point. Returns a settled screenshot. | phone, x, y, settle_ms (**x, y**) |
| 5 | `tap_text` | Find visible text via OCR and tap its center. Errors (no tap) if not found. Multiple matches: topmost unless index is given. | phone, settle_ms, `text` {string}, `exact` {boolean, "Whole-line match, default true"}, `index` {integer, "0-based among matches, top to bottom"} (**text**) |
| 6 | `double_tap` | Double tap a point (zoom, select a word, like a post). | phone, x, y, settle_ms (**x, y**) |
| 7 | `long_press` | Press and hold (context menus). | phone, x, y, settle_ms, `duration_ms` {integer, "Default 800"} (**x, y**) |
| 8 | `drag` | Press at (from_x, from_y), move to (to_x, to_y), release. Default 800 ms has no momentum (content moves ~0.85x the drag). Use for precise scrolling, sliders, picker wheels (~50 px per step). To reveal content further down, drag from a lower point to a higher one. | phone, settle_ms, `from_x`,`from_y`,`to_x`,`to_y` {integer}, `duration_ms` {integer, "Default 800; below ~500 ms content keeps coasting"} (**from_x, from_y, to_x, to_y**) |
| 9 | `flick` | Fast swipe with momentum from a point in the finger's direction. 'up' scrolls far down a list. Use drag for precise scrolling. | phone, x, y, settle_ms, `direction` {type:string, enum:[up,down,left,right]} (**x, y, direction**) |
| 10 | `type_text` | Type into the focused field. US-keyboard ASCII only: if any character is unsupported nothing is typed and an error is returned. Verify the result. | phone, `text` {string} (**text**) |
| 11 | `press_key` | Press a key, optionally with modifiers (e.g. key a + command = select all). | phone, `key` {string, enum:[enter,escape,backspace,tab,space,arrow_up,arrow_down,arrow_left,arrow_right,a,c,v,x,z]}, `modifiers` {array, items {string, enum:[command,shift,control,alternate]}}, `repeat` {integer, "Default 1"} (**key**) |
| 12 | `home` | Go to the Home Screen (also closes Spotlight, Control Center and overlays). | phone |
| 13 | `back` | Go back one screen (edge swipe from the left). | phone |
| 14 | `dismiss` | Close Spotlight, menus, sheets or the keyboard (Escape twice). | phone |
| 15 | `open_app` | Open an installed app by exact name via Spotlight (taps the matching result). Errors if no such app is found. | phone, `name` {string} (**name**) |
| 16 | `lock` | Lock the iPhone (screen off). Needs the phone on USB. | phone |
| 17 | `unlock` | Unlock the iPhone with the passcode the user saved in Zeptap on this Mac. You never see or send the passcode. Makes one attempt; if it fails, tell the user instead of retrying. Returns a screenshot. | phone |
| 18 | `wait` | Wait, then return a settled screenshot. Also how to let a video play for a while. | phone, `ms` {integer, "Default 1000, at most 120000"} |
| 19 | `load_skill` | Load a skill: the guide for one app or kind of task (its screens, gestures, pitfalls and how to run long sessions in it). The server's instructions list the skills. Load one before working in its app. | `name` {type:string, "A skill name from the list, e.g. tiktok"} (**name**). It has no phone property. |

Each schema is `{"type":"object","properties":{...},"required":[...]}`. Evidence [C]: `ToolRunner.c` `0x100288a3c`, `0x10028b00c`, `0x10028b238`, and the static objects decoded at `0x10048d6e8` to `0x10048e1c8`. The `exact` property on `find_text` has no description; it's `{type:boolean}` (`DAT_10048d800`).

Filtering in `tools/list` (`MCPServer__fn_10027baf0`) [C]:
- `load_skill` is removed when no skills are loaded.
- With `?phone=`, `phone` is stripped and `list_phones` is dropped unless `?lead=` is set.
- With `?chat=` or `?lead=`, the chat and lead tools are appended.

In-app-only tools (only appear with `?chat=` or `?lead=`; defined in `ZeptapApp__helper_10002701c` and `0x10002adb8`) [C]:
- **chat**:
  - `ask_user` {question, options[{label, description}], multi_select} (required: question)
  - `set_goal` {goal, minutes (number, "The time box, if the task has one (1-240)")} (required: goal)
  - `end_goal` {status enum [done, blocked], reason} (required: status)
- **lead**:
  - `start_agent` {phone, task} (required: phone, task)
  - `wait_for_agents` {agents[], timeout_seconds ("Default 120, at most 600")}
  - `agent_status` {}
  - `message_agent` {agent, message} (required: agent, message)
  - `stop_agent` {agent} (required: agent)

  Full description of `start_agent`: "Start a sub-agent on another iPhone (an id or name from list_phones). It drives that iPhone in parallel with you and replies with a report when it's done. It can't see this chat: give it a complete task (the app, what to do, what not to touch, what to report). Returns its id (a1, a2, …)."

---

## 3. What each tool does (`ToolRunner__helper_1002851b4` and its continuations)

### 3.1 Common result shapes [C]

- **Text-only result** (`ToolRunner__helper_10028f958`): `{"content":[{"type":"text","text":T}],"isError":B}`.
- **Screenshot result** (`ToolRunner__helper_10028b600`): `{"content":[{"type":"text","text": SUMMARY + "\nScreenshot <W>x<H> px."},{"type":"image","data":<base64 JPEG>,"mimeType":"image/jpeg"}],"isError":B}`.
  - The JPEG comes from `ScreenStream__fn_1002706d0(1280.0, 0.8)`, which [I] means a 1280 px longest side at quality 0.8 (`0x4094000000000000` = 1280.0, `0x3fe999999999999a` = 0.8).
  - W and H are stored as the phone's image size and used to convert coordinates.
  - When there's no screen, the result is text only, with one of these appended (verbatim):
    - `\nNo screenshot: Zeptap can't see this iPhone's screen (it isn't plugged in over USB). Plug it in to verify actions.` (screen == nil)
    - `\nNo screenshot: the iPhone's screen is off or locked (call unlock to use it).` (screenOff() == true)
    - `\nNo screen frame available (is the iPhone connected by USB and unlocked?)` (no frame; forced isError=true)
- The server then prefixes the first text with `[<phone name>]<note> ` (§1.4).

**Coordinate model [C]** (`ToolRunner__helper_10028b3d8`, `0x10028b558`): `x` and `y` are read as NSNumber doubles and **divided by the last screenshot's W and H**, giving normalised 0..1 points that go to `InputEngine`. The default size before any screenshot is 591×1280. OCR boxes, which are normalised, are converted back to pixels by multiplying by W and H.

**Settle wait [C]** (`ToolRunner__fn_10028bb5c` … `0x10028be48`):
1. Wait for the HID queue to drain (`shared__fn_10025bc60`, used when the input engine is busy).
2. If there's no screen, sleep 600 ms and return `screen not visible`.
3. Otherwise call `ScreenStream` wait-for-still `shared__fn_10026f834(250, 400, timeoutMs)`. [I] The 250 and 400 are probably the stable-window and poll parameters.
4. The summary is `settled in <n> ms` or `screen still moving after <n> ms (normal while a video plays; otherwise call wait)`.

`settle_ms` defaults to 3000 and is clamped to 300–5000 for action tools.

**Pre-checks [C]**:
- `screenshot`, `wait`, `find_text`, `lock` and `unlock` are dispatched **before** the Bluetooth check.
- Every other tool first checks that the InputEngine sink is connected. If it isn't, it fails with `Not connected to the iPhone over Bluetooth. Open Zeptap on the Mac and connect the phone.` (length-verified, 0x59).
- Unknown names return `unknown tool <name>` (isError).

### 3.2 Per tool

| Tool | Internals (HID/screen calls, waits, verification) | Output summary text |
|---|---|---|
| list_phones | `listPhones()` returns `[MCPPhoneSummary{id,name,model?,osVersion?,isActive,bluetoothConnected,onUSB,unavailable?}]`. It takes no lane. [C] `0x10027c780`, `0x10027e3b8` | `<N> iPhone(s):\n` then one line per phone: `id=<id> name="<name>" model="<m>" ios=<v> active=true\|false bluetooth=connected\|not connected usb=plugged in\|not plugged in ready=yes\|ready=no (<reason>)`, plus ` (yours: your phone tools drive it)` for the pinned phone. With no phones: `No iPhones are paired with this Mac. Pair one in Zeptap.` (isError). The app's reasons include `not connected over Bluetooth; Zeptap tries to connect when a call names it` and a licence-coverage reason. |
| screenshot | Settle (1500 ms), then capture. [C] `0x1002851b4` and `0x100286adc`/`0x100286b30` | `<settle text>\nScreenshot WxH px.` plus the image |
| wait | `ms` defaults to 1000 and is clamped to 0–120000. `Task.sleep(ms)`, then settle 3000, then a screenshot. [C] | `waited; <settle text>` plus the image |
| find_text | Settle 1500. Needs a screen; if there isn't one, it returns isError with `Zeptap can't see this iPhone's screen (it isn't plugged in over USB), so it can't read text on it. Plug it in, or use coordinate tools without verification.` It then grabs a frame, runs Vision OCR (`ToolRunner__helper_10028c0d8`), filters with `ScreenStream__fn_10027270c(lines, query, exact)` (folded case and diacritics; substring or whole-line), and sorts top to bottom. [C] `0x100286df8`. [I] `exact` defaults to false here. | `screenshot WxH, N lines:\n` then lines `"<text>" center=(x,y) box=(x,y,w,h)` in pixels, or `no matching text (screenshot WxH)`. The text result has **no image**. |
| tap / double_tap | Normalise x,y, then `shared__fn_100258f60(nx, ny, count)` with count 1 for tap and 2 for double_tap. Then settle (settle_ms) and a screenshot. A missing x or y gives `x and y are required`. [C] | `tap done; <settle>` plus the image |
| tap_text | Needs a screen. Settle 1500, OCR, match `text` (`exact` defaults to true), sort top to bottom, then pick `index`, defaulting to 0. If nothing matches **or `index >= count`**: `text "<t>" not found on screen (<n> matches); nothing tapped` with a screenshot and isError. If it matches: tap the OCR centre (`shared__fn_100258f60(cx, cy, 1)`), then settle (settle_ms) and a screenshot. **Bug: a negative `index` hits a Swift bounds trap and crashes the app** (`SoftwareBreakpoint` at `0x100287d38`). [C] `0x100287970`/`0x100287d84` | `tapped "<t>" at (x, y); <settle>` plus the image |
| long_press | `InputEngine__fn_100259bc8(nx, ny, duration_ms = 800)`, then settle and a screenshot. [C] | `long_press done; …` |
| drag | `shared__fn_10025a1a8(from, to, duration_ms = 800, 0, 60)`, then settle and a screenshot. A missing argument gives `from_x, from_y, to_x, to_y are required`. [C] [I] The last two arguments are probably hold and step parameters. | `drag done; …` |
| flick | End point = start ± **0.3** normalised in the finger's direction (up gives y−0.3, down y+0.3, left x−0.3, right x+0.3), clamped to [0,1]. `shared__fn_10025ae68(start, end)` makes a fast flick with momentum. A missing argument gives `x, y, direction are required`. [C] | `flick done; …` |
| back | Flick from (0.005, 0.5) to (0.45, 0.5), a left-edge swipe. [C] (`0x3f747ae147ae147b` = 0.005) | `back done; …` |
| dismiss | Keycode `0x29` (Escape), sleep 150 ms, Escape again, then settle and a screenshot. [C] `0x100288184`…`0x100288338` | `dismiss done; …` |
| type_text | `InputEngine__fn_10025ebb4(text)` returns the unsupported characters. If there are any: `Nothing typed: unsupported characters 'é' '…'. Only US-keyboard ASCII can be typed.` (isError, nothing typed). Otherwise `shared__fn_10025ebb8(text)` types it, then settle 3000 and a screenshot. [C] | `typed <n> chars; verify the field (autocorrect may alter text). <settle>` plus the image |
| press_key | Key name to HID usage via `Modifier__fn_1002575c4`; an unknown name gives `unknown key`. Modifiers to HID bits via `KeyboardReport__fn_100256cd8`: ctrl/control 0x01, shift 0x02, alt/option/alternate 0x04, command/cmd 0x08 (the bit is `0x8040201 >> (idx*8)`). `repeat` is at least 1. Each press is `shared__fn_10025e300(usage, modByte)`. Then settle (settle_ms) and a screenshot. [C] | `press_key done; …` |
| home | Take a screen fingerprint first (`ScreenStream__fn_10026f7e8`). Escape, 150 ms, Escape, 150 ms, then **Cmd+H** (usage `0x0b`, mod `0x08`), then settle 1500. If the fingerprint distance is below 40 (`ScreenStream__fn_10026f758`), meaning the screen barely changed, fall back to a drag from (0.5, 0.998) to (0.5, 0.5) over 250 ms (the swipe-up home gesture), then settle 1500. Later continuations issue another Escape, **a second Cmd+H**, and more Escape/150 ms/settle-1500 passes. Then a screenshot. [C] key calls and constants; [I] exact branch order, which isn't fully traced (`0x10028c140`…`0x10028ce08`) | `home done; …` |
| open_app | Needs a screen; without one it returns the same no-USB error as `tap_text`. The name must be non-empty US-ASCII, or the result is `app name must be non-empty US-keyboard ASCII`. The flow is `home`, then **Cmd+Space** (`0x2c`+8), settle 1500, **Cmd+A** (`0x04`+8), Backspace (`0x2a`), type the name, sleep 600 ms, then settle 2000 (two settle-2000 call sites, [I] probably a retry branch). Then OCR, looking for the exact app name with centre y **< 0.78** (above the keyboard), topmost first. If nothing is found: Escape, settle 1500, then `No app named "<n>" found in Spotlight results; nothing opened.` (isError plus a screenshot). If found: tap it, settle 3000, then re-OCR. If Spotlight is gone: `opened "<n>" (tapped Spotlight result at (x, y)); `. Otherwise: `Tapped "<n>" at (x, y) but Spotlight still appears open; verify.` Both include a screenshot. [C] strings and keycodes; [I] exact ordering (`0x10028d2ac`…`0x10028e464`) | as described |
| lock | Calls `target.lock()`, which returns (ok, message), as a text result with isError = !ok. With no handler: `Locking isn't available.` [C] `0x1002851b4`, `0x1002874b4`. [I] In the app it probably goes through the lockdown/USB path (MDDevice `lockScreen(udid:)`), hence "Needs the phone on USB". | the handler's message |
| unlock | Calls `target.unlock()`, which types the stored passcode over Bluetooth HID. The model never sees the passcode. If a screen frame exists, the result is the message plus settle 3000 plus a screenshot; otherwise text. With no handler: `Unlocking isn't available.` [C] `0x100287598` | the handler's message |

---

## 4. Server instructions and skills

### 4.1 `initialize.instructions` (verbatim, `ToolRunner__fn_10028f45c`) [C]

The text is built as: intro, then `"\n"`, then the loop block, then (if there are skills) the skills block. [I] The exact join order of the skills block is a best reading of the decompiled code.

**Intro, multi-phone** (default, no `?phone=`):
```
Controls real iPhones connected to this Mac (screen via USB, touch/keyboard via Bluetooth).
Several iPhones can be connected: call list_phones for their ids, and pass `phone` to every tool so each call
acts on the phone you mean (without it, calls go to the phone active in Zeptap). Every result starts with the
phone it ran on. Calls for different phones run side by side; calls for the same phone take turns.
```
**Intro, pinned** (`?phone=` set):
```
Controls one real iPhone connected to this Mac (screen via USB, touch/keyboard via Bluetooth). Every phone tool
acts on that iPhone, and each result starts with its name.
```
**Loop block** (always included):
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
**Skills block** (only when there are skills):
```

Skills: before working in one of these apps, call load_skill with its name and follow it.
- instagram: <description from front matter>
- tiktok: <description from front matter>
```

### 4.2 Skills

- **Loading** [C/I]: `AsyncLock__fn_100281944` (called from app start-up, `ZeptapApp__helper_1000492f0`) enumerates the bundle's `Resources/Skills/<dir>/SKILL.md` (the `SKILL.md` literal). It parses YAML front matter between `---` lines for `name:` and `description:` (`AsyncLock__fn_100284790`, literals `---`, `name`, `description`), sorts the skills, and stores `MCPSkill{name, description, body}` in `server.skills`. [I] It's unverified whether `body` excludes the front matter.
- The 0.6.0 bundle ships two skills: `tiktok` and `instagram`. Their files are at `<scratchpad>/zeptap-src/Skills/tiktok/SKILL.md` and `<scratchpad>/zeptap-src/Skills/instagram/SKILL.md`, about 110 lines each. Positions in them are written as screenshot fractions, e.g. `x 0.4w`.
- **Exposure**: there are no MCP resources or prompts. Skills reach the model only as names and descriptions in `instructions`, plus the `load_skill` tool.
- **`load_skill` handler** [C] (`MCPServer__fn_10027c088`): it trims and lower-cases the name, then compares it case-insensitively against `skill.name`.
  - Hit: `{content:[{type:text,text:"Skill <name>:\n\n<body>"}],isError:false}`.
  - Miss: `No skill named "<x>". Skills: <a, b | none>.` with isError:true.
  - It doesn't take a lane or a phone, but `onToolCall` still fires.

---

## 5. `--stdio` bridge (used for Claude Desktop) [C]

`entry` (`Zeptap/ChatHistory.c` `0x1000024a0`): if `CommandLine.arguments` contains `--stdio`, the binary runs `ChatHistory__fn_1002039a0` instead of `App.main()`. That function works as follows.
1. `setvbuf(stdout, NULL, _IOLBF /*1*/, 0)` (line-buffered stdout), then a `readLine()` loop. Each non-empty line is one JSON-RPC message.
2. Each line is POSTed synchronously (semaphore) to `http://127.0.0.1:47801/mcp` with `Content-Type: application/json`, `Accept: application/json, text/event-stream`, and a 120 s timeout (`0x405e000000000000`) (`0x1002030e8`). It doesn't forward `Mcp-Session-Id`.
3. If the connection fails, it launches the Zeptap app via `NSWorkspace.openApplication(at: Bundle.main.bundleURL)` (`0x1002033d4`), then retries up to 20 times, 0.5 s apart.
4. If it still fails and the message had an `id`, it writes `{"jsonrpc":"2.0","id":<id>,"error":{"code":-32000,"message":"Zeptap isn't running. Open the Zeptap app on this Mac and try again."}}` (`0x1002035a4`).
5. Non-empty response bodies are written to stdout plus `\n`; empty bodies (202) are skipped [I]. EOF ends the loop with `exit(0)`.

---

## 6. Connector installers (`Zeptap/Connector.c`)

`enum Connector: String { claudeCode, claudeDesktop, codex, cursor, hermes, openclaw }`, with `State { notInstalled, available, added }` [C]. The URL is always `http://127.0.0.1:47801/mcp` (`Connector__fn_1000ce498`). CLIs are run through `LineProcess` `run(_:_:input:env:cwd:timeout:)` (`Connector__fn_1000d1b14`), with the binary located by `LineProcess__fn_100022678`. [I] That lookup is a PATH search; the code has a `/opt/homebrew/bin/` literal. Analytics events are `connector_added`, `connector_add_failed`, `connector_removed` and `connector_write`.

| Connector | Detect (`0x1000cd13c`) | Add (`0x1000cf100`) | Remove (`0x1000d053c`) |
|---|---|---|---|
| **Claude Code** | Needs the `claude` binary. `claude mcp get zeptap` (`DAT_1004846d0`) succeeding means added [C] | `claude mcp remove --scope user zeptap` (cleanup, `DAT_1004847f8`; [I] failure ignored), then **`claude mcp add --transport http --scope user zeptap http://127.0.0.1:47801/mcp`** (`0x1000cf7a4`). Errors: `Couldn't find the claude command.`, `claude mcp add failed` | `claude mcp remove --scope user zeptap` (`DAT_100484968`); error `claude mcp remove failed` |
| **Claude Desktop** | `/Applications/Claude.app` exists, or the config exists. Added if `mcpServers.zeptap` is present [C] | Edits JSON at `~/Library/Application Support/Claude/claude_desktop_config.json` (`0x1000d1260`, `0x1000d2dd8`) to set `mcpServers.zeptap = {"command": Bundle.main.executablePath, "args": ["--stdio"]}` (`helper_1000d0ec0`, `DAT_100484870`). Error if the executable can't be found: `Can't locate the Zeptap app.` | `0x1000d4294` deletes `mcpServers.zeptap` |
| **Codex** | `~/.codex/config.toml` (`0x1000d1358`); [I] added if it contains `[mcp_servers.zeptap]` | Text edit: read the file, strip any existing `[mcp_servers.zeptap]` section and `[mcp_servers.zeptap.*]` subtables (`0x1000d35c0`), ensure a trailing `\n`, then append the block below [C] | Strip the section via `0x1000d35c0`, then write |
| **Cursor** | `/Applications/Cursor.app` exists, or `~/.cursor/mcp.json` exists; checks `mcpServers.zeptap` [C] | JSON at `~/.cursor/mcp.json` (`0x1000d1450`, `0x1000d3abc`) sets `mcpServers.zeptap = {"url": "http://127.0.0.1:47801/mcp"}` (`helper_1000d101c`) | `0x1000d4294` |
| **Hermes** | `hermes` binary; `~/.hermes/config.yaml` (`0x1000d1548`) is parsed for a `mcp_servers:` mapping with a `zeptap:` key (`0x1000d21a4`, `0x1000ce060`) [C/I] | `hermes mcp remove zeptap` (`DAT_1004847a0`), then **`hermes mcp add zeptap --url http://127.0.0.1:47801/mcp`** (`0x1000cfb70`/`0x1000cfda8`). Errors: `Couldn't find the hermes command.`, `hermes mcp add failed` | `hermes mcp remove zeptap`; error `hermes mcp remove failed` |
| **OpenClaw** | `openclaw mcp show zeptap --json` (`DAT_100484660`) [C] | `openclaw mcp unset zeptap` (`DAT_100484748`), then **`openclaw mcp add zeptap --url http://127.0.0.1:47801/mcp --transport streamable-http`** (`0x1000d01f0`). Errors: `Couldn't find the openclaw command.`, `openclaw mcp add failed` | `openclaw mcp unset zeptap`; error `openclaw mcp unset failed` |

**File-write safety** [C] (`Connector__fn_1000d2920`):
- It creates the parent directory.
- The first time it touches an existing file, it copies the original to `<file>.zeptap-backup`, and only if no backup exists yet.
- It writes atomically (UTF-8).
- JSON is re-serialised with options `0xb` (prettyPrinted | sortedKeys | withoutEscapingSlashes).
- Invalid existing JSON aborts with `<file> isn't valid JSON; fix it by hand first.`
- A write failure gives `Couldn't write <file>: <error>.`

**Templates**

`~/.cursor/mcp.json`:
```json
{
  "mcpServers" : {
    "zeptap" : {
      "url" : "http://127.0.0.1:47801/mcp"
    }
  }
}
```
`~/Library/Application Support/Claude/claude_desktop_config.json`:
```json
{
  "mcpServers" : {
    "zeptap" : {
      "args" : ["--stdio"],
      "command" : "/Applications/Zeptap.app/Contents/MacOS/Zeptap"
    }
  }
}
```
`~/.codex/config.toml` (appended block):
```toml
[mcp_servers.zeptap]
url = "http://127.0.0.1:47801/mcp"
```

Copy-paste commands shown in the UI (`TerminalIntegration__helper_100042c0c`) [C]:
- `claude mcp add --transport http --scope user zeptap http://127.0.0.1:47801/mcp`
- `codex mcp add zeptap --url http://127.0.0.1:47801/mcp`

**`--strict-mcp-config` is not used by the installers.** It belongs to the built-in agent runners [C]:
- **Claude Code runner** (`LineProcess__fn_1000c15dc`): `claude --input-format stream-json --output-format stream-json --verbose --include-partial-messages --model <m> --mcp-config '{"mcpServers":{"zeptap":{"type":"http","url":"http://127.0.0.1:47801/mcp?[phone=…&]chat=…[&lead=…]"}}}' --strict-mcp-config --tools … --allowedTools mcp__zeptap … --setting-sources … --settings … --append-system-prompt … [--effort …] [--resume|--session-id …]`. [I] Exact values for `--tools`, `--setting-sources` and `--settings` were not decoded.
- **Codex runner** (`LineProcess__fn_1000c6f80`): `codex app-server --listen stdio://` with `-c mcp_servers.zeptap.url="<url with query>" -c mcp_servers.zeptap.enabled=true -c mcp_servers.zeptap.tool_timeout_sec=660`, and `clientInfo {name: "zeptap"}` on initialize.

---

## 7. Rebuild plan

Goal: a drop-in, compatible MCP server for our own iPhone-driver backend, built so it can later sit in front of the existing phone-farm tooling.

1. **Transport.** Implement MCP Streamable HTTP (2025-06-18) properly; Zeptap's own version is minimal.
   - `POST /mcp` returns `application/json`, with batch support. Notifications get 202. `DELETE` ends the session; `GET` returns 405 (or add SSE later for progress notifications on long `wait`/`wait_for_agents`).
   - Fix their gaps:
     - Issue a **per-client** `Mcp-Session-Id` on `initialize` and validate it.
     - Check the **`Origin`** header and bind to loopback by default (this blocks DNS rebinding).
     - Add an optional bearer token for anything that isn't on loopback; a farm controller is needed over the LAN.
     - Keep connections alive.
   - Keep port 47801 configurable and default to a different port, so we don't collide if Zeptap is installed.
   - Ship a `--stdio` shim equivalent for stdio-only clients, which auto-launches the daemon and retries.
2. **Tool surface.** Re-use the 19 tool names, schemas and descriptions in §2 nearly verbatim. They're tuned prompt text, and keeping them makes existing skills and prompts portable.
   - Keep the pixel-coordinate contract: coordinates are pixels of the **last screenshot sent to that client for that phone**, normalised server-side. Store the image size per (session, phone), not just per phone, since Zeptap's per-phone cache can mix sizes across clients.
   - Keep the settle-then-screenshot return on every action, plus the `settled in / still moving` text and the `[phone]` prefix.
   - Keep the hard validation errors (ASCII-only typing, required args).
3. **Multi-device: the important part for the phone farm.**
   - Keep the `phone` parameter on every tool, `list_phones`, and **per-phone FIFO lanes**. Use one async mutex per device id; different devices run in parallel. This maps one-to-one onto a farm.
   - Make `list_phones` return a stable device id (UDID or farm slot id) plus name, model, iOS version, transport status and `ready` reason.
   - Accept an id or a name, and error with the known list when nothing matches.
   - Implement the `?phone=` pinning (it overrides `args.phone`, strips `phone` from schemas and hides `list_phones`). That's how one agent gets bound to one phone without trusting the model. Keep `?lead=` for an orchestrator that sees all phones and can spawn per-phone sub-agents.
   - **Hazard: Zeptap's "active phone" is global mutable state shared by all clients.** Calls without `phone` go to it, and `lock`/`unlock` switch it. On a farm, require `phone` (reject calls without it) or pin by URL. Never fall back to a global default.
   - Don't use Zeptap's global "active phone" fallback for `lock`/`unlock`. It's the one place that serialises across phones ("busy with another iPhone"). Make lock and unlock per-device.
   - Abstract `MCPPhoneTarget` as an interface: `input` (tap, drag, flick, key, type), `screen` (capture, waitForStill, OCR), `lock`, `unlock`, `screenOff`, `note`, backed by BT-HID plus a USB camera as in Zeptap.
   - Add per-device timeouts and cancellation, so a stuck HID or capture call can't hold a lane forever. Add queue-depth and wait-time reporting, so an orchestrator can spread work.
4. **Screen pipeline.** JPEG with a 1280 px longest side at quality 0.8. Run a stillness detector (frame-diff with a timeout clamped to 300–5000 ms) before returning, and on-device OCR (Vision on the Mac; on the farm, our OCR service) that returns centre and box in screenshot pixels, sorted top to bottom, with case- and diacritic-folded matching.
5. **Composite tools.** Re-implement these as host-side macros over the input and screen primitives:
   - **home:** Esc, Esc, Cmd+H, verify that the frame changed, else swipe up from the bottom edge.
   - **back:** edge flick from 0.005 to 0.45 at y 0.5.
   - **dismiss:** Esc twice.
   - **open_app:** Cmd+Space, Cmd+A, Backspace, type the name, OCR the exact name above y 0.78, tap it, then verify Spotlight closed.
   - **flick:** ±0.3 normalised.
   - **drag:** 800 ms default.
   - **long_press:** 800 ms.

   For non-keyboard targets (farm), map these to native home/back actions where the backend has them.
6. **Instructions and skills.** Serve the §4.1 text, with our own wording where needed, and the multi-phone or pinned intro. Load skills from a directory of `SKILL.md` files with `name`/`description` front matter, and list them in `instructions` with a `load_skill` tool. Optionally also expose them as MCP `resources` (`skill://tiktok`) for clients that support resources.
7. **Installers.** Replicate the six connectors with the exact commands and templates in §6. That means the CLI where one exists, and atomic JSON/TOML edits with a one-time `.backup` otherwise. Use our own server name instead of `zeptap`, and remove before re-adding so it stays idempotent.
8. **Hooks to keep.** Keep `accessCheck` (a per-call gate, e.g. entitlements or rate limits), `onToolCall(name, args, text, isError, duration)` for an activity log and metering, `note` for degraded-device hints, and chat and lead tool injection by URL query for our own orchestrator.
