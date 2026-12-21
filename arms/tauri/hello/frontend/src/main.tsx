import { invoke } from "@tauri-apps/api/core";
import { StrictMode, useEffect, useRef, useState } from "react";
import { createRoot } from "react-dom/client";

type ImageSource = { kind: "url"; url: string; form: string } | { kind: "ipc"; form: string };

type Report = {
  ok: boolean;
  onloadMs: number;
  decodeMs: number;
  form: string;
  error: string | null;
};

const log = (message: string) => void invoke("lab_log", { message }).catch(() => undefined);
window.addEventListener("error", (e) => log("error " + e.message));
log("script start " + location.href);

function App() {
  const [src, setSrc] = useState<string | null>(null);
  const [status, setStatus] = useState("starting");
  const started = useRef({ at: 0, form: "" });

  useEffect(() => {
    let cancelled = false;
    void (async () => {
      const source = await invoke<ImageSource>("lab_image_source");
      if (cancelled) return;
      started.current = { at: performance.now(), form: source.form };
      if (source.kind === "url") {
        setSrc(source.url);
        return;
      }
      const bytes = await invoke<ArrayBuffer>("lab_image_bytes");
      setSrc(URL.createObjectURL(new Blob([bytes], { type: "image/jpeg" })));
    })();
    return () => {
      cancelled = true;
    };
  }, []);

  const report = async (args: { ok: boolean; error: string | null; decodeFrom: number; img?: HTMLImageElement }) => {
    const onloadMs = args.decodeFrom - started.current.at;
    let decodeMs = 0;
    let ok = args.ok;
    let error = args.error;
    if (ok && args.img) {
      try {
        await args.img.decode();
        decodeMs = performance.now() - args.decodeFrom;
      } catch (e) {
        ok = false;
        error = String(e);
      }
    }
    setStatus(ok ? "image ok" : "image failed");
    const payload: Report = { ok, onloadMs, decodeMs, form: started.current.form, error };
    await invoke("lab_report", { report: payload });
  };

  return (
    <>
      {src && (
        <img
          alt="fixture"
          src={src}
          onLoad={(e) => void report({ ok: true, error: null, decodeFrom: performance.now(), img: e.currentTarget })}
          onError={() => void report({ ok: false, error: "img error event", decodeFrom: performance.now() })}
        />
      )}
      <p>{status}</p>
    </>
  );
}

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <App />
  </StrictMode>,
);
