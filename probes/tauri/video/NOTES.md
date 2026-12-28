# Video under CEF: what was checked (2026-12-26 locked console, 2026-12-28 open console)

- H.264: `canPlayType` says no, `VideoDecoder.isConfigSupported` says false, the demuxer answers
  `DEMUXER_ERROR_NO_SUPPORTED_STREAMS`. That is the codec set of the CEF build, not the window.
- VP9: `VideoDecoder` says supported, the element stays at `readyState 0` in the CEF window. The same `clip.webm`
  reaches `readyState 4` in headless Chromium, and wry plays it in the same place. `document.visibilityState` is
  `visible`. No change with `--disable-background-media-suspend`, `--disable-backgrounding-occluded-windows`,
  `--disable-renderer-backgrounding`, `--disable-gpu`, `--disable-gpu-compositing`, `--in-process-gpu`,
  `--disable-accelerated-video-decode`, `--disable-audio-output`.
- Settled on 2026-12-28: on an unlocked console the same `probes/tauri/run.sh cef video` plays `clip.webm` in the CEF
  window (`proof-cef.txt`). The lock had stalled the pipeline; H.264 still fails.
