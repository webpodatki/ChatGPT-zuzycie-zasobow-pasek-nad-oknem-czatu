# Codex Usage Desk

Local conversation client for the official Codex app-server, with an always-visible monitor above the conversation: task-plan progress, current and longer account rate-limit windows, thread token totals and context-window usage when available.

## Important distinction

This is a separate Codex client. The official Codex desktop app does not document a supported extension point for inserting a persistent header inside its existing conversation window. This project uses the official Codex app-server to provide its own conversation window and monitor in the same view. It does not modify or inject code into the official app.

## Data shown

- **Task progress:** measured only from explicit plan-step notifications. If the thread has no plan, it says “Brak planu”.
- **Usage limits:** read from app-server `account/rateLimits/read`. If a window is absent, it says “Niedostępne”.
- **Tokens and context:** account/thread usage and `thread/tokenUsage/updated`; usage is labeled as an estimate where the protocol does so. Context percentage is shown only with both token count and window size.
- **Conversation state and elapsed time:** tracked from app-server turn events.

The app-server is experimental and the protocol can change. This initial prototype targets the protocol emitted by the Codex CLI version installed on the development machine. Approvals are shown in the client and require an explicit choice.

## Run locally

Requirements: Node.js 20+ and the official Codex CLI available as `codex` in PATH. Sign in to Codex using the normal Codex CLI/app flow first.

```powershell
node server.mjs
```

Open `http://127.0.0.1:4318`. To use a different CLI executable, set `CODEX_BIN`; to use a different port, set `PORT`.

All web access is bound to `127.0.0.1`. No app-server token or account credential is copied into this project. Do not expose the local server to the network.

## Development

```powershell
node --test
```

Version is maintained in `package.json`; releases use `vMAJOR.MINOR.PATCH` tags. The app-server protocol schemas used during development are generated from the local CLI and are not bundled in the project.
