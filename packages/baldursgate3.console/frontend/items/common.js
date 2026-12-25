import { SurfaceSdkClient, isSurfaceBootstrapMessageV1 } from "./surface-sdk.js";

export const MAX_ROWS = 80;

export function normalizeLocale(raw) {
  if (!raw || typeof raw !== "string") return "en";
  const s = raw.trim().replace(/_/g, "-").toLowerCase();
  if (s === "zh" || s.startsWith("zh-")) return "zh-Hans";
  if (s === "ja" || s.startsWith("ja-")) return "ja";
  if (s === "ko" || s.startsWith("ko-")) return "ko";
  if (s === "de" || s.startsWith("de-")) return "de";
  if (s === "es" || s.startsWith("es-")) return "es";
  return "en";
}

export function el(id) {
  return document.getElementById(id);
}

export function node(tag, className, text) {
  const element = document.createElement(tag);
  if (className) element.className = className;
  if (text !== undefined) element.textContent = text;
  return element;
}

export function fmt(template, vars) {
  let out = String(template || "");
  for (const [k, v] of Object.entries(vars || {})) {
    out = out.replaceAll("{" + k + "}", String(v));
  }
  return out;
}

export function rowLabel(row, locale) {
  if (locale === "zh-Hans" && row.zh) return row.zh;
  return row.en || row.label || "";
}

export function catLabel(textMap, catKey) {
  return (textMap && textMap[catKey]) || catKey;
}

export function connectLocalized(onState, onLocale, doc = window) {
  const initialLocale = normalizeLocale(
    (doc.documentElement && doc.documentElement.lang) ||
    (doc.navigator && doc.navigator.language) ||
    "en"
  );
  const connection = { sdk: null, state: "suspended", locale: initialLocale, text: {} };
  let loadSeq = 0;

  async function loadLocale(rawLoc) {
    const code = normalizeLocale(rawLoc);
    const seq = ++loadSeq;
    try {
      const resp = await fetch("./locales/" + code + ".json");
      if (!resp.ok) throw new Error("HTTP " + resp.status);
      const data = await resp.json();
      if (seq !== loadSeq) return;
      connection.text = data;
      connection.locale = code;
      onLocale(connection.text, connection.locale);
    } catch {
      if (code === "en") return;
      try {
        const resp = await fetch("./locales/en.json");
        const data = await resp.json();
        if (seq !== loadSeq) return;
        connection.text = data;
        connection.locale = "en";
        onLocale(connection.text, connection.locale);
      } catch { /* ignore */ }
    }
  }

  loadLocale(initialLocale);

  doc.addEventListener("message", event => {
    if (connection.sdk || !isSurfaceBootstrapMessageV1(event.data) || !event.ports[0]) return;
    connection.sdk = new SurfaceSdkClient(event.ports[0], event.data.payload);
    connection.sdk.lifecycle.onStateChange(state => {
      connection.state = state;
      onState(state);
    });
    const envSnap = connection.sdk.environment?.getSnapshot?.();
    if (envSnap?.locale) {
      loadLocale(envSnap.locale);
    }
    connection.sdk.environment?.subscribe?.(env => {
      if (env?.locale && normalizeLocale(env.locale) !== connection.locale) {
        loadLocale(env.locale);
      }
    });
    connection.sdk.lifecycle.ready();
  });
  doc.addEventListener("pagehide", () => connection.sdk?.dispose(), { once: true });
  return connection;
}

export function failureText(textMap, action, error) {
  const msg = error?.applicationError?.message || error?.message || "";
  if (/load a saved game/i.test(msg)) return fmt(textMap.errLoadSave || "{action} failed. Load a saved game first.", { action });
  return fmt(textMap.errGeneric || "{action} failed: {msg}", { action, msg: msg || "Unavailable" });
}

export function matches(row, query, locale, textMap) {
  if (!query) return true;
  const q = query.toLowerCase();
  const primary = rowLabel(row, locale).toLowerCase();
  const cat = catLabel(textMap, row.g).toLowerCase();
  if (primary.includes(q) || cat.includes(q)) return true;
  // Also allow silent fallback matching by English/ID in case a player pastes an ID
  if (row.en && row.en.toLowerCase().includes(q)) return true;
  if (row.zh && row.zh.toLowerCase().includes(q)) return true;
  return false;
}
