// Browser/JS target environment and URL query parameter accessors for `exwin`.
//
// In browsers there is no POSIX `argv` or `process.env`, so `exwin` reads
// `globalThis.__tycho_env[key]` first and falls back to URL query parameters
// (e.g. `?screenshot=/capture.png&backend=webgpu&window=1&size=800x600&frames=1`).

extern "js" fn js_get_env(key : String) -> String =
  "(k) => { const g = globalThis.__tycho_env; if (g && g[k] != null) return String(g[k]); if (typeof process !== 'undefined' && process.env && process.env[k] != null) return String(process.env[k]); try { if (typeof location !== 'undefined' && location.search) { const sp = new URLSearchParams(location.search); const lower = k.replace(/^TYCHO_/, '').toLowerCase(); if (sp.has(k)) return sp.get(k) || ''; if (sp.has(lower)) return sp.get(lower) || ''; } } catch (e) {} return ''; }"

///|
fn platform_args() -> Array[String] {
  // Keep `moon test --target js` and Node invocations working while letting
  // browser runs configure everything through `globalThis.__tycho_env` or query params.
  let out = @env.args()
  if out.length() > 0 {
    out
  } else {
    ["tycho_js"]
  }
}

///|
fn platform_env_var(key : String) -> String {
  let v = js_get_env(key)
  if v != "" {
    return v
  }
  match @env.get_env_var(key) {
    Some(s) => s
    None => ""
  }
}

///|
fn platform_exit(_code : Int) -> Unit {
  ()
}
