# Contributing to Kaisha

Kaisha is free and open source, and its repository is public. Outside contributions follow this page.

## Licenses

What you contribute goes out under the same licenses as the rest of the project. You keep your copyright.

| You contribute | It's licensed under |
|---|---|
| Code, scripts, tests, build files | [MIT](LICENSE) |
| Art, sounds, docs | [CC BY 4.0](LICENSE-ASSETS.md) |

Only contribute work you made, or that you have the right to share under these licenses. Don't add the Kaisha name or icon to anything new, or any other project's logos or marks ([TRADEMARKS.md](TRADEMARKS.md)).

## Sign off your commits

Kaisha uses the [Developer Certificate of Origin](https://developercertificate.org/) (DCO). By signing off, you confirm you have the right to submit the work under the project's licenses. Add the sign-off with `-s`:

```bash
git commit -s -m "fix: keep the desk when a session's zone is full"
```

That adds a `Signed-off-by: Your Name <you@example.com>` line, matching your git name and email.

## Art

- Follow the art spec in `docs/art/prompt-guide.md`: frame sizes, names and the `swap-*` palette keys.
- Log every reference image and every generation you keep in `docs/art/references/README.md`: its source, license and prompt.
- Don't use references whose license you haven't checked.

## Before you open a pull request

1. Set up: `scripts/bootstrap.sh`.
2. Run the core tests: `swift test --package-path Packages/KaishaCore`.
3. Build and run the app tests: `xcodebuild -scheme Kaisha -destination 'platform=macOS' test CODE_SIGNING_ALLOWED=NO -only-testing:KaishaTests`.
4. Lint: `scripts/lint.sh`.
5. If you changed `Bridge/`, run the bridge contract and status line wrapper tests against the `kaisha-bridge` from that build (`Kaisha.app/Contents/Helpers/kaisha-bridge` in the Debug products folder):
   ```bash
   scripts/test-bridge-contract.sh path/to/kaisha-bridge
   scripts/test-statusline-wrapper.sh path/to/kaisha-bridge
   ```
6. If you edited a Markdown doc, rebuild the HTML docs with `scripts/build-docs.sh` and include `docs/html/`.

Use [Conventional Commits](https://www.conventionalcommits.org/). Every pull request must pass the gate before it's merged: CI's lint and, when it changes code, CI's macOS checks, both on GitHub. You can run the same checks on your Mac first with `scripts/verify.sh` ([docs/guides/local-verify.md](docs/guides/local-verify.md)).

The `commit-msg` hook (`scripts/commit-msg-check.sh`, installed by `scripts/bootstrap.sh`) rejects a commit when:
- the subject isn't `type(scope)!: description`, where the lowercase scope and the `!` are optional, the type is one of `feat`, `fix`, `docs`, `refactor`, `test`, `chore`, `perf`, `ci`, `build`, `revert` or `style`, and the description is 1–100 characters;
- the message mentions "claude", "anthropic", "co-authored-by" or "generated with" anywhere, in any case. Write "the CLI" or "agents" instead of naming the tool.

**The rules that never bend** are in the "Security boundaries" section of `CLAUDE.md`. The main ones:
- Tests and dev runs never touch your real `~/.claude`.
- `kaisha-bridge hook` never writes to stdout and always exits 0.
- Kaisha never stores or logs transcript content, prompts, tool inputs or commands.

## Security problems

Don't open a public issue. Report it privately through the repository's **Security** tab → **Report a vulnerability**. Reports get a reply within 7 days.
