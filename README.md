# Mihomo Alpha builds

[Build Mihomo Alpha](https://github.com/iUser-eX/mihomo/actions/workflows/build.yml) runs from `main` every two hours and when its trigger file changes. Select **Run workflow** on `main` for an immediate rebuild. A push to `build` is picked up at the next scheduled check.

The [reusable workflow](.github/workflows/alpha.yml) resolves [MetaCubeX Alpha](https://github.com/MetaCubeX/mihomo/tree/Alpha) and [vernesong Smart](https://github.com/vernesong/mihomo/tree/Alpha) once per run. It pins the reviewed [SS2022 library](https://github.com/iUser-eX/sing-shadowsocks2) in `SS2022_COMMIT`. Scheduled checks skip compilation when the source revisions, trigger and build workflow match the complete published release.

The [protocol sync](https://github.com/iUser-eX/sing-shadowsocks2/actions/workflows/sync.yml) checks both SS2022 upstreams every two hours. After reviewing and integrating protocol changes, update `SS2022_COMMIT` here to include them in the next build.

- `scripts/prepare.sh` merges Smart into Alpha in the runner workspace and applies `patches/` and `overlay/`.
- `scripts/build.sh` checks dependencies and builds Windows amd64-v3, Linux amd64-v3 and arm64, and Android arm64-v8.
- `scripts/release.sh` verifies the packages. `scripts/publish.py` updates the Alpha mirror and the [rolling release](https://github.com/iUser-eX/mihomo/releases/tag/Prerelease-Alpha).

Each release links the source commits, trigger, build workflow and Actions run. The `Alpha` branch tracks the upstream commit. The combined source is assembled only during the build.
