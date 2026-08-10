# Codex Luna kit for macOS (optional smart compact)

This kit creates one independent Luna-enabled Codex desktop app alongside the official app. It does not redistribute ChatGPT.app or a compiled Codex binary.

Created by [Denis Zabozhanov](https://github.com/z0rgoyok) (`@z0rgoyok`). This is an independent community project, not an official OpenAI distribution.

## What is isolated and what is shared

- Official app: `/Applications/ChatGPT.app`
- Custom app: `~/Applications/ChatGPT-Ultra-Luna.app`
- Separate bundle identifier, Chromium profile, cookies, singleton lock, and ChatGPT/Codex authentication.
- Shared `~/.codex` by default, so local tasks, projects, configuration, skills, and session history remain visible in both apps.
- Separate custom-app credentials under `~/Library/Application Support/Codex-Ultra-Luna/CodexHome`.

To isolate tasks and configuration as well, pass a different absolute directory through `--codex-home` when creating the custom app.

## Included files

- `patches/codex-luna-base.patch`: required Luna/Ultra and separate `CODEX_AUTH_HOME` changes.
- `patches/codex-smart-compact.patch`: optional context-budget reporting and model-initiated compaction.
- `scripts/apply-and-build.sh`: validates the upstream revision, applies the patch, builds Codex, and ad-hoc signs the binary.
- `scripts/create-luna-app.sh`: copies the locally installed official app, injects the custom Codex binary, creates an independent profile, and signs the new bundle.
- `scripts/ultra-luna-launcher.m`: early native launcher required by Chromium 151+ to set a distinct `--user-data-dir` before Electron starts.
- `skills/manage-context-handoff`: the complete checkpoint, phase-boundary, compaction, recovery, and CodeGraph resume-query protocol.
- `docs/AGENTS.compaction.example.md`: the minimal global/project bootstrap that makes loading the skill mandatory.
- `CREDITS.md`: project authorship and upstream attribution.

## Requirements

- Apple Silicon Mac.
- A working `/Applications/ChatGPT.app` installed by the recipient.
- Xcode Command Line Tools (`xcode-select --install`).
- Rust toolchain and Cargo.
- Git.
- Server-side access to the referenced model. This kit cannot grant model entitlement or alter account billing/limits.

## Build the custom Codex binary

The patch is based on official `openai/codex` commit:

```text
fa5d5ae047d1891a2f816c22d9ed926a0728ba47
```

```bash
git clone https://github.com/openai/codex.git ~/src/codex-luna
git -C ~/src/codex-luna checkout fa5d5ae047d1891a2f816c22d9ed926a0728ba47
./scripts/apply-and-build.sh "$HOME/src/codex-luna"
```

That command builds Luna with separate authorization and leaves smart compact disabled. To include smart compact:

```bash
./scripts/apply-and-build.sh \
  --with-smart-compact \
  "$HOME/src/codex-luna"
```

The script is repeatable: it detects already-applied components. A repository first built without smart compact can later be upgraded by rerunning it with `--with-smart-compact`.

The resulting executable is:

```text
~/src/codex-luna/codex-rs/target/release/codex
```

## Create the second app

The destination parent must already exist:

```bash
mkdir -p "$HOME/Applications"
./scripts/create-luna-app.sh \
  --codex "$HOME/src/codex-luna/codex-rs/target/release/codex"
```

The script performs staging and strict signature checks before publishing:

```text
~/Applications/ChatGPT-Ultra-Luna.app
```

It does not launch, stop, or modify the official app. The copied app has no runtime dependency on the official app or another custom app.

## First launch and authentication

```bash
open -n "$HOME/Applications/ChatGPT-Ultra-Luna.app"
```

macOS may request permissions again because this is a separately signed bundle. Sign in with the account intended for the custom copy. Choosing the same account as the official app will naturally produce the same account identity even though credential stores remain separate.

## Optional: enable and verify model-managed compaction

This section applies only when the binary was built with `--with-smart-compact`. That patch enables `token_budget` by default. It can also be made explicit in `~/.codex/config.toml`:

```toml
[features]
token_budget = true
```

Install the bundled skill into the Codex home used by the Luna app:

```bash
LUNA_CODEX_HOME="${CODEX_HOME:-$HOME/.codex}"
mkdir -p "$LUNA_CODEX_HOME/skills"
ditto skills/manage-context-handoff "$LUNA_CODEX_HOME/skills/manage-context-handoff"
```

Then merge `docs/AGENTS.compaction.example.md` into either the global `AGENTS.md` in that Codex home or a project's `AGENTS.md`. The AGENTS fragment intentionally contains only bootstrap guardrails; the full procedure lives in the skill and is loaded when needed. Do not install the skill or those instructions when using the base-only build because its compact tools are intentionally absent.

Runtime smoke checks:

1. Select `gpt-5.6-luna` in a new task.
2. Ask the model to call `get_context_remaining` and report its exact result.
3. Confirm the tool reports token and percentage values.
4. Test `compact_context` only in a disposable task after loading `manage-context-handoff` and writing its required checkpoint.
5. Confirm the task resumes from the checkpoint and publishes its post-compact plan.

## Updating after ChatGPT.app changes

Rebuild the source patch when upstream Codex changes. After rebuilding the custom Codex binary, quit only the custom app and run:

```bash
./scripts/create-luna-app.sh \
  --codex "$HOME/src/codex-luna/codex-rs/target/release/codex" \
  --replace
```

`--replace` creates a timestamped backup and refuses to touch a running destination. The official app is used only as the fresh shell source during packaging.

## Rollback

The updater prints the timestamped backup path. Quit the custom app, move the current bundle aside, and restore that backup. Removing the custom app does not remove the official app or shared `~/.codex` data.

To remove only the custom account/browser state, remove its profile after quitting the custom app:

```text
~/Library/Application Support/Codex-Ultra-Luna
```

Review the target carefully before deleting any profile directory.
