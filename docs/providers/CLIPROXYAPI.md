# CLIProxyAPI

How CoCo talks to a [CLIProxyAPI](https://github.com/router-for-me/CLIProxyAPI) server, and what is ready in the engine
but not yet offered in Settings.

## In use today

Settings → Providers takes an address, an optional API key and the tool that runs the chats. Claude or Codex is started
with that server as its only one (`CLIProxyConfiguration+Launch.swift`).

- The address must be `https`, or `http` on this Mac. User names, queries and fragments in it are refused, and so are
  redirects.
- The key is in the macOS Keychain under the server it was given for (`scheme://host:port`). It is not sent to another
  one until the person confirms it.
- `cli-proxy.json` holds the settings and never a key.

## In the engine, with no control yet

Nothing here runs until something sets it: each is off or empty by default.

| Part | Where | Turned on by |
| --- | --- | --- |
| Chats over HTTP, without a tool | `CLIProxyDirectClient`, `CLIProxyClient+Chat` | `CLIProxyStore.setConnectsDirectly` |
| Several accounts and how they share chats | `CLIProxyAccountRouter`, `CLIProxyAccount` | `addAccount`, `setRoutingStrategy` |
| Limits of the accounts behind the server | `CLIProxyLimitsReader`, `CLIProxyLimitsParser` | `saveManagementKey`, `startLimitsPolling` |
| The key for the person's own Claude and Codex, as `CLIPROXY_API_KEY` | `ProviderRegistry` | `setExportEnvKeyToCLIs` |

### Chats over HTTP

`POST /v1/chat/completions`, as a stream unless `prefersStreaming` is off. There are no tools, files or MCP servers: it
is a chat with a model. The history is kept in memory for as long as the connection lasts.

A request is tried again only while nothing of the answer was shown. A wait the server asks for is respected up to 5
seconds; a longer one ends the turn, or moves it to the next account. An answer that stops without `[DONE]` or a finish
reason is an error.

An account that failed is left aside while another works. When none is known to work all are asked again, so one error
never shuts a server out.

### Keychain scopes

| Scope | Holds |
| --- | --- |
| `cliproxy` | the API key of the server, also used by the primary account |
| `cliproxy-acct-<id>` | the API key of another account |
| `cliproxy-mgmt` | the management key |

### Limits

The management API is asked at `/v8/management`, then at `/v0/management` when the first is not there. Codex, Claude,
Grok and Gemini accounts are looked up through the server's own `api-call` route, so their tokens never reach CoCo.

- CLIProxyAPI shuts an address out for 30 minutes after 5 wrong management keys. Polling therefore stops at the first
  refusal, until the person saves another key or asks again.
- The lookups use usage endpoints the providers do not document, and name themselves as the providers' own tools do.
  They can stop working at any time.

## Live tests

`LiveCLIProxyTests` is skipped unless `TEST_RUNNER_LIVE_CLIPROXY_URL` is set. `.env.example` lists the variables. Two of
its checks send a wrong key on purpose, one of them to the management API.
