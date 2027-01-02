import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
export const ROOT_DIR = path.resolve(__dirname, "..");
export const SRC_DIR = path.join(ROOT_DIR, "src");
export const OUT_FILE = path.join(ROOT_DIR, "main.lua");

export const MODULE_ORDER = [
  "core/state",
  "core/json",
  "core/config",
  "readers/stats",
  "readers/world",
  "readers/buffs",
  "readers/beequips",
  "readers/perf",
  "readers/events",
  "readers/telemetry",
  "network/sync",
  "monitor/logger",
  "monitor/scanner",
  "monitor/chat",
  "monitor/webhook",
  "monitor/engine",
  "monitor/lag",
  "monitor/antilag",
  "monitor/rejoin",
  "ui/theme",
  "ui/notify",
  "ui/window",
  "ui/tabs",
  "ui/monitor_tab",
  "ui/webhooks_tab",
  "ui/config_tab",
  "ui/logs_tab",
  "init",
];

const TELEPORT_ALLOWED_MODULES = new Set([
  "monitor/rejoin",
  "monitor/rejoin_watcher.lua",
]);

function toLuaDoubleQuotedString(str) {
  return (
    '"' +
    str
      .replace(/\\/g, "\\\\")
      .replace(/"/g, '\\"')
      .replace(/\r/g, "\\r")
      .replace(/\n/g, "\\n")
      .replace(/\0/g, "\\0") +
    '"'
  );
}

export function validateLuaBundle(src, opts = {}) {
  const allowTeleport = opts.allowTeleport === true;
  const errors = [];
  let codeOnly = "";
  let i = 0;
  let line = 1;
  const tokens = [];

  while (i < src.length) {
    const c = src[i];
    if (c === "\n") {
      line++;
      codeOnly += "\n";
      i++;
      continue;
    }
    if (c === "-" && src[i + 1] === "-") {
      const m = src.slice(i + 2).match(/^\[(=*)\[/);
      if (m) {
        const close = "]" + m[1] + "]";
        const end = src.indexOf(close, i + 2 + m[0].length);
        const chunk = end === -1 ? src.slice(i) : src.slice(i, end + close.length);
        const nlCount = (chunk.match(/\n/g) || []).length;
        line += nlCount;
        codeOnly += "\n".repeat(nlCount);
        i = end === -1 ? src.length : end + close.length;
        continue;
      }
      const nl = src.indexOf("\n", i);
      const comment = nl === -1 ? src.slice(i) : src.slice(i, nl);
      if (/^--\s*!(?:nocheck|strict|nonstrict|native)\b/.test(comment)) {
        errors.push(`Forbidden Luau directive at line ${line}: ${comment}`);
      }
      i = nl === -1 ? src.length : nl;
      continue;
    }
    if (c === "[") {
      const m = src.slice(i).match(/^\[(=*)\[/);
      if (m) {
        const close = "]" + m[1] + "]";
        const end = src.indexOf(close, i + m[0].length);
        const chunk = end === -1 ? src.slice(i) : src.slice(i, end + close.length);
        const nlCount = (chunk.match(/\n/g) || []).length;
        line += nlCount;
        codeOnly += "\n".repeat(nlCount);
        i = end === -1 ? src.length : end + close.length;
        tokens.push({ t: "str", line });
        continue;
      }
    }
    if (c === '"' || c === "'") {
      const q = c;
      const startLine = line;
      i++;
      while (i < src.length && src[i] !== q) {
        if (src[i] === "\\") i += 2;
        else {
          if (src[i] === "\n") line++;
          i++;
        }
      }
      if (i >= src.length) {
        errors.push(`Unterminated string at line ${startLine}`);
        break;
      }
      i++;
      tokens.push({ t: "str", line: startLine });
      codeOnly += '""';
      continue;
    }
    if (/[A-Za-z_]/.test(c)) {
      let j = i;
      while (j < src.length && /[A-Za-z0-9_]/.test(src[j])) j++;
      const word = src.slice(i, j);
      tokens.push({ t: "id", v: word, line });
      codeOnly += word;
      i = j;
      continue;
    }
    tokens.push({ t: "p", v: c, line });
    codeOnly += c;
    i++;
  }

  // Forbidden Luau-only constructs
  if (/(^|[;\n])\s*const\s+/m.test(codeOnly)) {
    errors.push("Forbidden Luau keyword `const` detected.");
  }
  if (/(^|[;\n])\s*export\s+type\b/m.test(codeOnly)) {
    errors.push("Forbidden Luau `export type` detected.");
  }
  if (/[+\-*/%]=(?!=)/.test(codeOnly)) {
    errors.push("Forbidden Luau compound assignment (+=, -=, *=, /=, %=) detected.");
  }

  // Unsafe multi-return select(...) passed directly into Roblox Instance lookup APIs
  if (/(?:FindFirstChild|WaitForChild)\s*\(\s*select\s*\(/.test(codeOnly)) {
    errors.push("Unsafe FindFirstChild/WaitForChild(select(...)) detected — capture single value first!");
  }

  // Read-only safety check: gameplay remotes forbidden EVERYWHERE;
  // TeleportService/ExperienceService permitted only in opt-in monitor/rejoin modules.
  const forbiddenRemotes = /ItemPackageEvent|PlayerActivesCommand|:Equip\(|FireServer|InvokeServer/;
  const hit = src.match(forbiddenRemotes);
  if (hit) {
    errors.push(`Forbidden state-changing API detected: ${hit[0]}`);
  }
  if (!allowTeleport) {
    const tpHit = src.match(/TeleportService|ExperienceService/);
    if (tpHit) {
      errors.push(`Forbidden teleport API outside monitor/rejoin: ${tpHit[0]}`);
    }
  }

  // Public-repo privacy leak check
  const privateLeak = /3108464687|3397552493|a210w|a21_0w|discord\.com\/api\/webhooks\/|hm_[A-Za-z0-9_-]{20,}|privateServerLinkCode=[A-Za-z0-9_-]{8,}/i;
  const leakHit = src.match(privateLeak);
  if (leakHit) {
    errors.push(`Private identifier/URL detected in public bundle: ${leakHit[0]}`);
  }

  // Balanced delimiters & Lua block keywords
  const stack = [];
  let paren = 0;
  let brace = 0;
  let bracket = 0;
  for (let k = 0; k < tokens.length; k++) {
    const tk = tokens[k];
    if (tk.t === "p") {
      if (tk.v === "(") paren++;
      else if (tk.v === ")") paren--;
      else if (tk.v === "{") brace++;
      else if (tk.v === "}") brace--;
      else if (tk.v === "[") bracket++;
      else if (tk.v === "]") bracket--;
      continue;
    }
    if (tk.t !== "id") continue;
    const prev = tokens[k - 1];
    if (prev && prev.t === "p" && (prev.v === "." || prev.v === ":")) continue;
    const v = tk.v;
    if (v === "continue") {
      errors.push(`Forbidden Luau keyword 'continue' at line ${tk.line}`);
      continue;
    }
    if (v === "function" || v === "if" || v === "for" || v === "while" || v === "do" || v === "repeat") {
      if (
        v === "do" &&
        stack.length > 0 &&
        (stack[stack.length - 1].v === "for" || stack[stack.length - 1].v === "while") &&
        !stack[stack.length - 1].hasDo
      ) {
        stack[stack.length - 1].hasDo = true;
        continue;
      }
      stack.push({ v, line: tk.line });
    } else if (v === "end" || v === "until") {
      if (stack.length === 0) errors.push(`Extra '${v}' at line ${tk.line}`);
      else stack.pop();
    }
  }

  if (paren !== 0) errors.push(`Unbalanced parentheses: ${paren}`);
  if (brace !== 0) errors.push(`Unbalanced braces: ${brace}`);
  if (bracket !== 0) errors.push(`Unbalanced brackets: ${bracket}`);
  if (stack.length > 0) {
    errors.push(`Unclosed blocks: ${stack.map((s) => `${s.v}@L${s.line}`).join(", ")}`);
  }

  return {
    ok: errors.length === 0,
    errors,
    bytes: Buffer.byteLength(src, "utf8"),
    lines: src.split(/\r?\n/).length,
  };
}

export function validateWebhookAssets() {
  const errors = [];
  const webhookFile = path.join(SRC_DIR, "monitor", "webhook.lua");
  if (!fs.existsSync(webhookFile)) {
    return { ok: false, errors: ["Missing src/monitor/webhook.lua"], iconCount: 0 };
  }
  const src = fs.readFileSync(webhookFile, "utf8");

  // Strict zero-Unicode-emoji policy across monitor webhook payloads
  const emojiMatch = src.match(/[\p{Extended_Pictographic}\uFE0F]/u);
  if (emojiMatch) {
    const ch = emojiMatch[0];
    const cp = ch.codePointAt(0)?.toString(16).toUpperCase();
    errors.push(`Forbidden Unicode emoji/VS16 detected in src/monitor/webhook.lua: U+${cp}`);
  }

  // Verify every referenced iconUrl("<slug>") exists as a valid PNG under assets/icons/
  const iconsDir = path.join(ROOT_DIR, "assets", "icons");
  const slugs = new Set();
  const re = /iconUrl\(\s*"([a-z0-9-]+)"\s*\)/g;
  let m;
  while ((m = re.exec(src)) !== null) {
    slugs.add(m[1]);
  }
  const makeAuthorRe = /makeAuthor\(\s*"[^"]*"\s*,\s*(?:[^)]*?"([a-z0-9-]+)")/g;
  while ((m = makeAuthorRe.exec(src)) !== null) {
    slugs.add(m[1]);
  }
  // Catch string literals passed as the icon slug inside makeAuthor (e.g. ternaries)
  const monSlugRe = /"(mon-[a-z0-9-]+|brand-hivemind)"/g;
  while ((m = monSlugRe.exec(src)) !== null) {
    slugs.add(m[1]);
  }

  // Also verify StatMonitor Graph webhook icons hosted here on GitHub Raw CDN
  for (const graphSlug of [
    "brand-statmonitor",
    "graph-hourly",
    "graph-healthy",
    "graph-warn",
    "graph-test",
  ]) {
    slugs.add(graphSlug);
  }

  for (const slug of slugs) {
    const pngPath = path.join(iconsDir, `${slug}.png`);
    if (!fs.existsSync(pngPath)) {
      errors.push(`Missing webhook icon PNG: assets/icons/${slug}.png`);
      continue;
    }
    const buf = fs.readFileSync(pngPath);
    if (buf.length === 0 || buf.length >= 256 * 1024) {
      errors.push(`Invalid size for assets/icons/${slug}.png (${buf.length} bytes)`);
      continue;
    }
    if (buf.subarray(0, 8).toString("hex") !== "89504e470d0a1a0a") {
      errors.push(`Invalid PNG header for assets/icons/${slug}.png`);
    }
  }

  return { ok: errors.length === 0, errors, iconCount: slugs.size };
}

export function buildLuaBundle({ writeOutputs = true } = {}) {
  const parts = [];
  parts.push(
    [
      "-- HiveMind — BSS Sync, StatMonitor Recorder & VIP Server Monitor (auto-built from src/)",
      '-- Loader: loadstring(game:HttpGet("https://raw.githubusercontent.com/roja-projects-only/HiveMind/main/main.lua"))()',
      "-- Universal Lua 5.1 / Delta / Roblox · Shared state in _G.BlueHiveSync",
      "",
      'if _G.BlueHiveSync and type(_G.BlueHiveSync.Cleanup) == "function" then',
      "\tpcall(_G.BlueHiveSync.Cleanup)",
      "end",
      "if _G.__BssHiveSyncCleanup then",
      "\tpcall(_G.__BssHiveSyncCleanup)",
      "\t_G.__BssHiveSyncCleanup = nil",
      "end",
      'if _G.BSSMonitor and type(_G.BSSMonitor.cleanup) == "function" then',
      "\tpcall(_G.BSSMonitor.cleanup)",
      "end",
      "",
      "_G.BlueHiveSync = { _mods = {}, _cache = {} }",
      "function _G.BlueHiveSync.Require(name)",
      "\tlocal G = _G.BlueHiveSync",
      "\tif G._cache[name] ~= nil then",
      "\t\treturn G._cache[name]",
      "\tend",
      "\tlocal fn = G._mods[name]",
      '\tif type(fn) ~= "function" then',
      '\t\terror("[HiveMind] Missing module: " .. tostring(name))',
      "\tend",
      "\tlocal res = fn()",
      "\tif res == nil then",
      "\t\tres = true",
      "\tend",
      "\tG._cache[name] = res",
      "\treturn res",
      "end",
      "",
    ].join("\n")
  );

  const watcherPath = path.join(SRC_DIR, "monitor", "rejoin_watcher.lua");
  if (!fs.existsSync(watcherPath)) {
    throw new Error(`Missing rejoin watcher script: ${watcherPath}`);
  }
  const watcherSrc = fs.readFileSync(watcherPath, "utf8").replace(/\r\n/g, "\n").trimEnd();
  const watcherCheck = validateLuaBundle(watcherSrc, { allowTeleport: true });
  if (!watcherCheck.ok) {
    throw new Error(`Rejoin watcher validation failed:\n- ${watcherCheck.errors.join("\n- ")}`);
  }
  const watcherLuaLiteral = toLuaDoubleQuotedString(watcherSrc);

  for (const modName of MODULE_ORDER) {
    const filePath = path.join(SRC_DIR, `${modName}.lua`);
    if (!fs.existsSync(filePath)) {
      throw new Error(`Missing Lua module: ${filePath}`);
    }
    let content = fs.readFileSync(filePath, "utf8").replace(/\r\n/g, "\n").trimEnd();
    const allowTp = TELEPORT_ALLOWED_MODULES.has(modName);
    const modCheck = validateLuaBundle(content, { allowTeleport: allowTp });
    if (!modCheck.ok) {
      throw new Error(`Module ${modName}.lua validation failed:\n- ${modCheck.errors.join("\n- ")}`);
    }
    if (modName === "monitor/rejoin") {
      if (!content.includes('"__REJOIN_WATCHER_SOURCE__"')) {
        throw new Error('monitor/rejoin.lua is missing "__REJOIN_WATCHER_SOURCE__" placeholder.');
      }
      content = content.replace('"__REJOIN_WATCHER_SOURCE__"', () => watcherLuaLiteral);
    }
    parts.push(
      [
        `-- >>> module: ${modName}.lua`,
        `_G.BlueHiveSync._mods["${modName}"] = function()`,
        content
          .split("\n")
          .map((l) => (l.length > 0 ? `\t${l}` : ""))
          .join("\n"),
        "end",
        "",
      ].join("\n")
    );
  }

  parts.push('_G.BlueHiveSync.Require("init")\n');
  const bundle = parts.join("\n");

  const check = validateLuaBundle(bundle, { allowTeleport: true });
  if (!check.ok) {
    throw new Error(`Lua bundle validation failed:\n- ${check.errors.join("\n- ")}`);
  }

  const webhookCheck = validateWebhookAssets();
  if (!webhookCheck.ok) {
    throw new Error(`Webhook asset/emoji validation failed:\n- ${webhookCheck.errors.join("\n- ")}`);
  }

  if (writeOutputs) {
    fs.writeFileSync(OUT_FILE, bundle, "utf8");
  }

  return { bundle, check, webhookCheck, moduleCount: MODULE_ORDER.length };
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const { check, webhookCheck, moduleCount } = buildLuaBundle({ writeOutputs: true });
  console.log(
    `[HiveMind build] Built ${moduleCount} modules -> main.lua (${check.lines} lines, ${(
      check.bytes / 1024
    ).toFixed(1)} KB) — syntax, vararg, read-only, privacy, zero-emoji & ${webhookCheck.iconCount} webhook icon checks OK.`
  );
}
