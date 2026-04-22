# Zig fetching `odin-http`

This proof of concept shows one workable pattern:

1. `zig build` clones `https://github.com/laytan/odin-http.git`.
2. Zig installs that checkout under `zig-out/deps/odin-http`.
3. `odin build` compiles the app using `-collection:deps=zig-out/deps`.
4. The app imports the package as `import http "deps:odin-http"`.

## Run it

```sh
cd poc/zig-fetch-odin-dep
zig build run
```

To inspect the built output without running it:

```sh
zig build
```

The binary is installed into `zig-out/bin/zig-odin-http-poc`.

## Notes

- The default branch is `main`.
- The default pinned commit is `112c49b5bcee31308a695cc3f05d156d314a61a6`, which is the `main` head seen on April 22, 2026.
- Override the branch with `zig build -Ddep-branch=<branch>`.
- Override the pinned commit with `zig build -Ddep-rev=<commit>`.
- Override the source repo with `zig build -Ddep-url=<git-url>`.
