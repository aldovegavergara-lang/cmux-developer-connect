# Telarmux contributor notes

Read [the developer guide](docs/telarmux-development.md), [privacy boundaries](Native/Telarmux/SECURITY.md)
and [writing style](STYLE.md). Check the working tree and existing pull requests before editing.
The app lives in Native/Telarmux and the local Rust service in Native/AgentMemory.

## Verification

- Run `python3 scripts/verify-local.py` from a trusted checkout before building or committing.
  Follow the developer guide for the Rust tests, tagged UI runs and disk image checks.
  For bug fixes, commit a failing behavioral regression first and rerun it after the fix.
- Use Swift 6 compatible code. Keep English copy and update all nine columns in strings.tsv.
  Keep CLI and UI behavior consistent. Test each affected entrypoint.
- Use a fresh absolute output directory and a unique telarcheck tag for UI checks.
  Run the test runner with synthetic data and a separate home. Never launch, replace,
  profile or stop a user's running cmux or Telarmux, or target their tmux server.
- Build the pinned Ghostty source with the repository script. Keep crash reporting disabled.
  Do not add telemetry, analytics, background exporters or automatic context injection.
  Keep local status and opt-in agent events separate from model prompts.
- Never commit credentials, machine paths, user profiles, personal screenshots or real transcripts.
  Verify the staged tree and the mounted image before distribution. Keep license notices.

## Publication

Open a pull request with the scope, relevant test results, gaps and a changelog entry.
Review the exact diff with a read-only review subagent before merging. Verify the head
and relevant checks. App, runtime and UI merges need the user's explicit approval after
testing or a direct merge instruction. Do not force-push, rewrite release tags or publish
artifacts without authorization.
