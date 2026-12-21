# Spike: Tauri 3 on CEF and wry (nl-spike-tauri)

Two binaries from one frontend and one image transport, built release under the Apple slot, the CEF bundle Developer ID
signed. Agent lane, one run on 2026-12-21; numbers are build facts and a transport guard, never ranked.

## Result

Result row that came true: **scheme serves on both**. `nl-tauri-shell` registers `lab` once in shared Rust with a URL
helper; `nl-tauri-photos` uses plain `<img src>`. The loopback server and IPC bytes also work on both (fallbacks, not
needed).

```
cef size_mib=343.0
cef zip_mib=160.9
cef clean_build_s=249
cef image_ms=21.5
cef transport=http://lab.localhost
wry size_mib=13.2
wry zip_mib=4.4
wry clean_build_s=76
wry image_ms=24.0
wry transport=lab://localhost
```

- `size_mib`: `du -sk` of the release .app, CEF framework and helper apps included. `zip_mib`: `ditto -c -k --keepParent`.
- `clean_build_s`: empty `target/`, warm registry and a warm CEF download (`~/Library/Caches/tauri-cef`, about 1 GB,
  excluded), `cargo tauri build --bundles app` start to a signed bundle, host load 20 to 30 (other leads building). Not the
  protocol's clean-build number: that is measured by the campaign under load < 1.
- `image_ms`: median of five `SPIKE_EXIT=1` runs after one warm-up. It is `onload + decode` of the 2048 x 1536 JPEG
  (1.4 MiB) from setting `src` to `HTMLImageElement.decode()` resolving. WebKit rounds timers to whole ms.

## Image transport

One shared crate (`arms/tauri/hello/common`) serves the fixture four ways; `SPIKE_TRANSPORT` picks one, the default is the
scheme in the form the runtime can serve. Median of five runs, ms (`onload + decode`):

| transport | cef | wry |
|-|-|-|
| scheme `lab://localhost/` | fails (`<img>` error event) | 27 |
| scheme `http://lab.localhost/` | 21.4 | fails |
| loopback HTTP, random port and token | 30.8 | 33 |
| IPC bytes as a blob URL | 21.2 | 27 |

- CEF serves an app scheme only as `http(s)://<scheme>.localhost/` (tauri-runtime-cef registers a factory per
  `<scheme>.localhost`); wry on macOS only as `<scheme>://localhost/`. The URL helper is one function of the runtime; the
  frontend asks Rust for the URL (`lab_image_source`), so it carries no runtime branch.
- The frontend origin differs as the row said: `http://tauri.localhost` on CEF, `tauri://localhost` on wry.
- Cross-origin `<img>` needs no CORS; the handler sends `Access-Control-Allow-Origin: *` anyway for the fetch-based
  fallbacks.

## CEF finding: the first navigation waits on the login keychain

A release CEF build reads its "Safe Storage" key from the login keychain at startup (`SecretStorage::Auto`). On the dev
host a modal keychain prompt from another process was open, and the window then stayed blank: the placeholder document
loaded, the real navigation never produced a response, and no error was logged. `SecretStorage::Mock` (the lab stores no
cookies or passwords) removed the wait: `arms/tauri/hello/cef/src/main.rs`. Revert: delete that line; the cost is one
keychain read at start that the Report's cold-start number then includes.

## Build, signing

- Pins: tauri 3.0.0-alpha.7, tauri-runtime-wry 3.0.0-alpha.7, tauri-runtime-cef 3.0.0-alpha.8 (CEF 156.6.1+156.0.30),
  tauri-build 3.0.0-alpha.5, cargo-tauri 3.0.0-alpha.7 (installed `--locked`), @tauri-apps/api 3.0.0-alpha.4, React 19.3.1,
  Vite 8.4.4, @vitejs/plugin-react 6.3.1, Bun 1.5.0, rustc 1.97.1, macOS 26.7.3.
- Two Cargo packages with their own `Cargo.lock` and `target/`, one runtime each, over one `frontend/dist`.
- `cargo tauri build` signs the CEF bundle itself when `APPLE_SIGNING_IDENTITY` is set: helper apps, framework
  libraries, framework, then the app, hardened runtime (`flags=0x10000(runtime)`) and the three entitlements CEF needs
  (`arms/tauri/hello/cef/entitlements.plist`: allow-jit, allow-unsigned-executable-memory, disable-library-validation).
  `codesign --verify --deep --strict` exits 0. The authority chain (Developer ID Application, Developer ID Certification
  Authority, Apple Root CA) shows with `codesign -dvv`; plain `codesign -dv` shows the team identifier but no Authority
  lines. Notarization is skipped (no credentials in the build); its time is `nl-spike-delivery`'s.
- The CEF helper executables are compiled by the bundler from the resolved `cef` crate at bundle time, which is most of
  the gap between the two clean-build times.

## Re-run

`make tauri-spike` (inside the Apple slot) prints the ten lines; `KEEP=1` keeps `target/` for an incremental rebuild.
`SPIKE_EXIT=1 <binary>` prints `image ok ms=<n> url=<form>` and quits; a page that never loads ends the run after 45 s
with `image fail`.
