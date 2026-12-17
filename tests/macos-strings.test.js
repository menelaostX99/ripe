// node tests/macos-strings.test.js
// The Mac app's own catalogs (macos/i18n) cover every language the plugin
// has, translate only keys their English has, and keep the shortcut names
// as they are; and every key the Swift code asks for exists somewhere.
const fs = require("fs")
const path = require("path")
const assert = require("assert")

const root = path.join(__dirname, "..")
const read = file => JSON.parse(fs.readFileSync(file, "utf8"))
const shared = path.join(root, "i18n")
const mac = path.join(root, "macos", "i18n")
const en = read(path.join(shared, "en.json"))
const macEn = read(path.join(mac, "en.json"))

const languages = fs.readdirSync(shared).filter(f => f.endsWith(".json")).sort()
assert.deepStrictEqual(fs.readdirSync(mac).filter(f => f.endsWith(".json")).sort(), languages, "macos/i18n languages")

for (const file of languages) {
  const catalog = read(path.join(mac, file))
  assert.deepStrictEqual(Object.keys(catalog).sort(), Object.keys(macEn).sort(), `macos/i18n/${file}: keys`)
  for (const [key, value] of Object.entries(catalog)) {
    assert.ok(typeof value === "string" && value.length > 0, `macos/i18n/${file}: ${key} is empty`)
    assert.ok(!/omarchy/i.test(value), `macos/i18n/${file}: ${key} mentions Omarchy`)
  }
  assert.ok(catalog["dnd.setup"].includes("Ripe Focus On") && catalog["dnd.setup"].includes("Ripe Focus Off"),
    `macos/i18n/${file}: dnd.setup must name the shortcuts exactly`)
}

// Every L.t("…") / L.tn("…") literal in the app, and the families it builds.
const known = Object.assign({}, en, macEn)
const sources = path.join(root, "macos", "Sources", "Ripe")
const used = new Set()
for (const file of fs.readdirSync(sources).filter(f => f.endsWith(".swift"))) {
  const text = fs.readFileSync(path.join(sources, file), "utf8")
  // The first argument of each L.t(…) / L.tn(…): every string literal in
  // it is a key, except one ending in "." (a family, checked below).
  for (const m of text.matchAll(/L\.tn?\(/g)) {
    let depth = 0, i = m.index + m[0].length, arg = ""
    for (; i < text.length; i++) {
      const ch = text[i]
      if (ch === "(") depth++
      else if (ch === ")") { if (depth === 0) break; depth-- }
      else if (ch === "," && depth === 0) break
      arg += ch
    }
    for (const lit of arg.matchAll(/"([^"]+)"/g)) if (!lit[1].endsWith(".")) used.add(lit[1])
  }
}
const phases = ["focus", "break"]
const families = [
  ...phases.map(p => "phase." + p), ...phases.map(p => "state." + p), ...phases.map(p => "action.skip." + p),
  ...phases.map(p => "missed." + p),
  ...["rain", "storm", "wind", "waves", "stream", "birds", "summer-night", "fireplace", "coffee-shop", "city",
    "train", "boat", "white-noise", "pink-noise"].map(s => "sound." + s),
  ...["autoBreaks", "autoFocus", "soundsWithFocus", "focusDnd", "keepAwake", "chime", "overlay"].map(f => "option." + f),
  ...["toggle", "skip", "reset", "phase", "type", "one", "five", "sounds", "mix", "options"].map(k => "key." + k),
]
for (const key of [...used, ...families]) assert.ok(key in known, `the app asks for "${key}", which no catalog has`)
assert.ok(used.size > 40, `only ${used.size} keys found in the Swift sources`)

console.log("macos strings: ok (" + used.size + " keys used)")
