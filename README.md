# Mihomo Alpha builds

[Sync Mihomo Alpha](https://github.com/iUser-eX/mihomo/actions/workflows/build.yml) runs from `main` every two hours and when its trigger file changes. Select **Run workflow** on `main` for an immediate rebuild. A push to `build` is picked up at the next scheduled check.

The [reusable workflow](.github/workflows/alpha.yml) resolves [MetaCubeX Alpha](https://github.com/MetaCubeX/mihomo/tree/Alpha) and [vernesong Smart](https://github.com/vernesong/mihomo/tree/Alpha) once per run. It pins the reviewed [SS2022 library](https://github.com/iUser-eX/sing-shadowsocks2) in `SS2022_COMMIT`.

The public version is `alpha-<7 hex digits>`. [version.sh](scripts/version.sh) hashes the three source commits, configured Go and NDK versions, and Git entries for the patches, overlay, preparation and compilation scripts. Automatic checks skip a complete release with the same version. A manual rebuild of the same inputs keeps the same version. Clients check for updates by version alone. SHA256SUMS verifies the actual files.

The [protocol sync](https://github.com/iUser-eX/sing-shadowsocks2/actions/workflows/sync.yml) checks both SS2022 upstreams every two hours. After reviewing and integrating protocol changes, update `SS2022_COMMIT` here to include them in the next build.

- `scripts/prepare.sh` merges Smart into Alpha in the runner workspace and applies `patches/` and `overlay/`.
- `scripts/build.sh` checks dependencies and builds Windows amd64-v3, Linux amd64-v3 and arm64, and Android arm64-v8.
- `scripts/release.sh` verifies the packages. `scripts/publish.py` updates the [rolling release](https://github.com/iUser-eX/mihomo/releases/tag/Prerelease-Alpha).

The build fetches Alpha directly from MetaCubeX and assembles the combined source in the runner. The release and the Actions run summary link each source commit and the build scripts. The publisher checks the previous Alpha link in the release notes to prevent a rollback.

After publication, `scripts/mirror.sh` moves `Alpha` and `Prerelease-Alpha` together to the published MetaCubeX commit. Scheduled checks retry a lagging mirror independently of the build. Divergent history requires review.

The [tag mirror](.github/workflows/stable.yml) copies missing official `vX.Y.Z` tags. [Stable downloads](https://github.com/MetaCubeX/mihomo/releases/latest) stay upstream. The fork publishes custom builds on Alpha only.

For upstream workflow changes, set `ALPHA_WORKFLOW_TOKEN` in the `alpha-mirror` environment restricted to `main`. Scope the fine-grained token to this repository with Contents and Workflows write access. It authorizes the new workflow files on a temporary branch with `[skip ci]`. Only the built-in `GITHUB_TOKEN` pushes the release refs so upstream push workflows stay idle.
