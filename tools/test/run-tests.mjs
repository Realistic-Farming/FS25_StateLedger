// run-tests.mjs: offline logic tests for FS25_StateLedger.
//
// For each tools/test/lua/*_test.lua, builds one Lua program of
//   prelude.lua + the src modules the test declares + the test file + T.summary()
// and runs it in a fresh fengari (Lua) state. The test declares which real src files to
// load with a header line:   --!load: src/Logger.lua, src/StateLedgerXML.lua
//
// Usage: node tools/test/run-tests.mjs      Exit 0 = all pass, 1 = any failure or load error.
import { readFileSync, readdirSync } from "node:fs";
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import fengari from "fengari";

const { lua, lauxlib, lualib, to_luastring } = fengari;
const HERE = fileURLToPath(new URL(".", import.meta.url));
const LUA_DIR = join(HERE, "lua");
const REPO_ROOT = resolve(HERE, "..", "..");
const prelude = readFileSync(join(LUA_DIR, "prelude.lua"), "utf8");

function parseDeps(src) {
  const m = src.match(/--!load:\s*(.+)/);
  return m ? m[1].split(",").map((s) => s.trim()).filter(Boolean) : [];
}

function runLua(program) {
  let out = "";
  const orig = process.stdout.write.bind(process.stdout);
  process.stdout.write = (s) => { out += s; return true; };
  let rc, errMsg = "";
  try {
    const L = lauxlib.luaL_newstate();
    lualib.luaL_openlibs(L);
    rc = lauxlib.luaL_dostring(L, to_luastring(program));
    if (rc !== lua.LUA_OK) errMsg = lua.lua_tojsstring(L, -1);
  } finally {
    process.stdout.write = orig;
  }
  return { rc, out, errMsg };
}

const only = process.argv[2];
const testFiles = readdirSync(LUA_DIR).filter((f) => f.endsWith("_test.lua") && (!only || f.includes(only))).sort();
let totalPass = 0, totalFail = 0, hadError = false;

for (const tf of testFiles) {
  const testSrc = readFileSync(join(LUA_DIR, tf), "utf8");
  const parts = [prelude];
  for (const d of parseDeps(testSrc)) {
    try {
      // each module is its own block, as the engine loads each file as its own chunk
      parts.push(`-- <<< ${d} >>>\ndo\n` + readFileSync(join(REPO_ROOT, d), "utf8") + "\nend");
    } catch {
      console.log(`FAIL ${tf}: cannot read declared dependency '${d}'`);
      hadError = true;
    }
  }
  parts.push(`-- <<< test: ${tf} >>>\n` + testSrc, "\nT.summary()\n");

  const { rc, out, errMsg } = runLua(parts.join("\n"));
  if (rc !== 0) {
    hadError = true;
    console.log(`FAIL ${tf}: Lua error: ${errMsg}`);
    continue;
  }
  let pass = 0, fail = 0;
  for (const line of out.split("\n")) {
    if (line.startsWith("##TEST_FAIL")) { fail++; console.log("  " + line.replace("##TEST_FAIL ", "FAIL ")); }
    else if (line.startsWith("##TEST_PASS")) pass++;
  }
  totalPass += pass; totalFail += fail;
  console.log(`${fail === 0 ? "ok  " : "FAIL"} ${tf}: ${pass} passed, ${fail} failed`);
}

console.log(`\nTOTAL ${totalPass} passed, ${totalFail} failed`);
process.exit(hadError || totalFail > 0 || totalPass === 0 ? 1 : 0);
