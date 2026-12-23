# AGENTS.md: rules for ios-gocryptfs-vault

iOS app for gocryptfs vaults, built with `swiftc`, without an Xcode project.
`README.md` has the layout and the vault format.

## Code

- `Kit/` is the submodule [ios-app-kit](https://github.com/x8hq/ios-app-kit):
  theme, UI parts, fonts, build script and workflow. Never copy its files into
  this repo; change them there. The commit after the `@` in
  `.github/workflows/build.yml` is always the commit of the submodule.
- `Sources/vault/` has no UI code and also builds on Linux, for the tests.
- Vaults must stay compatible with desktop `gocryptfs`, both ways.
- Server passwords live only in the Keychain. No password or key in logs,
  errors or files.
- Functions: numbered snake_case, e.g. `_02011_list`. Give a new function a
  free number next to the ones it belongs to; never renumber existing ones.
- Types and variables: snake_case. Library names stay as the library writes them.

## Tests

- `swift test` passes. Test names are `_NNNNN_<function>__<what_it_checks>`.
- `Tests/vault_tests/gocryptfs_vault` was made by `gocryptfs` itself; never
  write to it, copy it first.
- The app itself only builds on macOS: the `build` workflow checks it.

## Branches, commits and pull requests

- Branches: `type/topic`, with the types of the commits, in lower case with
  hyphens, e.g. `feat/vault-search`. `main` is the only branch that stays.
- Commits: conventional commits with a scope, e.g.
  `feat(vault): search by name`. No attribution lines.
- Pull request titles: written the same way as commits.
- Never push without being asked.
