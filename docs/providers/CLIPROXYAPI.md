# CLIProxyAPI

How CoCo talks to a [CLIProxyAPI](https://github.com/router-for-me/CLIProxyAPI) server, and what of it is set in
Settings → Providers.

## Settings

| Part | Where | Set by |
| --- | --- | --- |
| Address, API key and a test | `CLIProxyClient` | the numbered steps of `APIProfileSection` |
| Chats through Claude or Codex, started with that server as their only one | `CLIProxyConfiguration+Launch` | Routing, `Runs through` |
| Chats over HTTP, without a tool | `CLIProxyDirectClient`, `CLIProxyClient+Chat` | Routing, `Direct mode` (off by default) |
| Several accounts and how they share chats | `CLIProxyAccountRouter`, `CLIProxyAccount` | Routing, `Accounts` and `Share chats by` |
| Limits of the accounts behind the server | `CLIProxyLimitsReader`, `CLIProxyPooledLimits` | `Management Key` |
| The key for the person's own Claude and Codex, as `CLIPROXY_API_KEY` | `ProviderRegistry` | no control: `setExportEnvKeyToCLIs`, off by default |

- The address must be `https`, or `http` on this Mac. User names, queries and fragments in it are refused, and so are
  redirects.
- Each key is in the macOS Keychain under the server it was given for (`scheme://host:port`). It is not sent to another
  one until the person confirms it.
- `cli-proxy.json` holds the settings and never a key.
- How chats are shared is offered only with direct mode on and more than one account enabled.

### Chats over HTTP

`POST /v1/chat/completions`, as a stream unless `prefersStreaming` is off. There are no tools, files or MCP servers: it
is a chat with a model. The history is kept in memory for as long as the connection lasts.

A request is tried again only while nothing of the answer was shown. A wait the server asks for is respected up to 5
seconds; a longer one ends the turn, or moves it to the next account. An answer that stops without `[DONE]` or a finish
reason is an error.

An account that failed is left aside while another works. When none is known to work all are asked again, so one error
never shuts a server out.

### In the model picker

Its models are listed under `Via CLIProxyAPI` in the section of whoever made them (`CLIProxyModelFamily`), after the
agent's own. Only the place changes: the selection keeps `ModelProvider.cliProxy`, so the turn, the limits and the saved
chat are those of CLIProxyAPI.

- GPT models are with Codex and Claude models with Claude, also when that tool is not on this Mac.
- Gemini models are with Gemini, or with Antigravity when that is offered and Gemini is not.
- Mistral and Kimi models join their agent when it is offered.
- Any other name stays in a section of CLIProxyAPI's own, which is there only for those or while no model is listed.

### Keychain scopes

| Scope | Holds |
| --- | --- |
| `cliproxy` | the API key of the server, also used by the primary account |
| `cliproxy-acct-<id>` | the API key of another account |
| `cliproxy-mgmt` | the management key |

### Limits

The management API is asked at `/v8/management`, then at `/v0/management` when the first is not there. Codex, Claude,
Grok and Gemini accounts are looked up through the server's own `api-call` route, so their tokens never reach CoCo.

They are shown in Settings and in `Context & Usage` of a chat that goes through CLIProxyAPI, never in place of the plan of
another agent (`AppServices.pool(for:)`). A bar tells what is **left** of one limit, in equal parts, one for each account.

- Nothing is asked before one of these places is open. Settings then asks every 5 minutes, and the popover once if the
  last answer is older than that. An account that begins to fail makes limits that were read already be read again.
- CLIProxyAPI shuts an address out for 30 minutes after 5 wrong management keys. After the first refusal nothing asks by
  itself (`CLIProxyStore.allowsUnaskedLimits`), until the person saves another key or refreshes.
- The lookups use usage endpoints the providers do not document, and name themselves as the providers' own tools do.
  They can stop working at any time.

## Live tests

`LiveCLIProxyTests` is skipped unless `TEST_RUNNER_LIVE_CLIPROXY_URL` is set. `.env.example` lists the variables. Two of
its checks send a wrong key on purpose, one of them to the management API.
