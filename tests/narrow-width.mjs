// At a phone's width every screen of the app is one column that scrolls down,
// and nothing on it reaches past the view's right edge; widened again, the
// sections and the log are side by side. Every test file shares one window
// size, so this narrows the view itself. Run with `nix run .#ui-tests`.
import { createPrivateKey, createPublicKey, generateKeyPairSync, randomBytes } from "node:crypto";
import { mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";

process.env.LOGOS_ACCOUNTS_STORE_URL = "memory";

// One account with no password, so the account screen is what opens.
const vault = join(mkdtempSync(join(tmpdir(), "accounts-narrow-")), "vault");
mkdirSync(vault, { recursive: true });
process.env.LOGOS_ACCOUNTS_VAULT_DIR = vault;
const seed = randomBytes(32);
const pkcs8 = Buffer.concat([Buffer.from("302e020100300506032b657004220420", "hex"), seed]);
const ADDRESS = createPublicKey(createPrivateKey({ key: pkcs8, format: "der", type: "pkcs8" }))
  .export({ format: "der", type: "spki" }).subarray(-32).toString("hex");
writeFileSync(join(vault, `${ADDRESS}.open.json`), JSON.stringify({
  logos_account_vault: 1, address: ADDRESS, protection: "none", key: seed.toString("hex"),
  warning: "test key",
}), { mode: 0o600 });

const root = process.env.LOGOS_QT_MCP || new URL("../result-mcp", import.meta.url).pathname;
const { test, run } = await import(resolve(root, "test-framework/framework.mjs"));

// What the app gets in a 390 px window beside Basecamp's sidebar: narrower
// than any phone.
const PHONE = 290;

// Evaluated in the context of the object, so the view's ids resolve.
async function evalOn(app, objectName, expression) {
  const match = ((await app.findByProperty("objectName", objectName)).matches ?? [])[0];
  if (!match) throw new Error(`no ${objectName}`);
  const res = await app.inspector.send("evaluate", { objectId: match.id, expression });
  if (res.error) throw new Error(res.error);
  return res.result;
}

// The outermost visible items whose right edge passes the view's, or the
// right edge of the bordered box they sit in: a card, the store strip, a
// field. A sideways scroller's content is its own.
const PAST_THE_EDGE = `(function () {
  var out = [];
  function name(it) { return String(it).replace(/\\(0x.*$/, "").replace(/_QMLTYPE_\\d+/, ""); }
  function walk(it, limit, box) {
    if (!it || !it.visible || it.width <= 0) return;
    var right = it.mapToItem(view, 0, 0).x + it.width;
    if (right > limit + 1) {
      out.push(name(it) + " to " + Math.round(right) + " past " + box + " at " + Math.round(limit));
      return;
    }
    if (it.contentWidth !== undefined && it.flickableDirection !== undefined && it.contentWidth > it.width + 1)
      return;
    var bordered = it.border !== undefined && it.border.width > 0;
    for (var i = 0; i < it.children.length; i++)
      walk(it.children[i], bordered ? right : limit, bordered ? name(it) : box);
  }
  walk(view, view.width, "the view");
  return JSON.stringify(out);
})()`;

// Laid out again after a change, then nothing past the edge.
async function nothingPastTheEdge(app, what) {
  let past = [];
  await app.waitFor(async () => {
    past = JSON.parse(await evalOn(app, "managePane", PAST_THE_EDGE));
    if (past.length) throw new Error(past.join(", "));
  }, { timeout: 5000, interval: 250, description: `${what} inside the view` });
}

test("narrow width: the account screen opens, its log read", async (app) => {
  await app.waitFor(async () => {
    if (await evalOn(app, "managePane", "managePane.visible") !== true) throw new Error("not yet");
  }, { timeout: 60000, interval: 500, description: "the account screen" });
  // Nothing is staged on a log the store has not answered for.
  await app.waitFor(async () => {
    if (await evalOn(app, "managePane", "store.resolved && !store.loading && !store.busy") !== true)
      throw new Error("not yet");
  }, { timeout: 30000, interval: 250, description: "the log read" });
});

test("narrow width: a name and an installation are staged, so the log has rows", async (app) => {
  const state = `JSON.stringify({ pending: store.pending.length, busy: store.busy,
                                  status: store.backend.statusText, notice: store.backend.noticeBody })`;
  await evalOn(app, "managePane", `store.backend.stageSetDisplayName("Alice")`);
  await app.waitFor(async () => {
    if (await evalOn(app, "managePane", "store.pending.length") < 1)
      throw new Error(await evalOn(app, "managePane", state));
  }, { timeout: 10000, interval: 250, description: "the name staged" });
  await app.waitFor(async () => {
    if (await evalOn(app, "managePane", "store.busy") !== false) throw new Error("busy");
  }, { timeout: 10000, interval: 250, description: "the name's call done" });
  // A real Ed25519 public key: not every 32 bytes is one, and the core refuses those.
  const installation = generateKeyPairSync("ed25519").publicKey
    .export({ format: "der", type: "spki" }).subarray(-32).toString("hex");
  await evalOn(app, "managePane", `store.backend.stageAddInstallation("${installation}")`);
  await app.waitFor(async () => {
    if (await evalOn(app, "managePane", "store.pending.length") < 2)
      throw new Error(await evalOn(app, "managePane", state));
  }, { timeout: 10000, interval: 250, description: "the installation staged" });
});

// The account switcher is a design-system menu: a dropdown beside a wide page,
// a sheet across the bottom of a phone-wide window. A menu measures its
// window's overlay, so that is what is narrowed here.
test("narrow width: beside a wide page the account switcher is a dropdown", async (app) => {
  await app.inspector.send("click", { objectId: (await app.findByProperty("objectName", "switcherBar")).matches[0].id });
  await app.waitFor(async () => {
    if (await evalOn(app, "accountSwitcherMenu", "visible") !== true) throw new Error("not open");
  }, { timeout: 5000, interval: 100, description: "the switcher open" });
  if (await evalOn(app, "accountSwitcherMenu", "sheet") !== false) throw new Error("a sheet beside a wide page");
  if (await evalOn(app, "accountSwitcherMenu", "width") > 420) throw new Error("wider than 420");
  await evalOn(app, "accountSwitcherMenu", "close()");
});

test("narrow width: in a phone-wide window the account switcher is a sheet", async (app) => {
  const full = await evalOn(app, "accountSwitcherMenu", "Overlay.overlay.width");
  await evalOn(app, "accountSwitcherMenu", "Overlay.overlay.width = 360");
  try {
    await app.inspector.send("click", { objectId: (await app.findByProperty("objectName", "switcherBar")).matches[0].id });
    await app.waitFor(async () => {
      if (await evalOn(app, "accountSwitcherMenu", "visible && sheet") !== true) throw new Error("not a sheet");
    }, { timeout: 5000, interval: 100, description: "the switcher as a sheet" });
    if (await evalOn(app, "accountSwitcherMenu", "width") !== 360) throw new Error("not the window's width");
    // Its actions still work from the sheet.
    await app.inspector.send("click", { objectId: (await app.findByProperty("objectName", "addAccountButton")).matches[0].id });
    await app.waitFor(async () => {
      if (await evalOn(app, "addAccountScreen", "visible") !== true) throw new Error("not the add screen");
    }, { timeout: 5000, interval: 100, description: "Add an account opened" });
    await evalOn(app, "managePane", `view.screen = "manage"`);
  } finally {
    await evalOn(app, "accountSwitcherMenu", `close(); Overlay.overlay.width = ${full}`);
  }
});

test("narrow width: at a phone's width the account screen is one column", async (app) => {
  await evalOn(app, "managePane", `view.width = ${PHONE}`);
  await app.waitFor(async () => {
    if (await evalOn(app, "managePair", "sideBySide") !== false) throw new Error("still side by side");
  }, { timeout: 5000, interval: 250, description: "the sections above the log" });
  await nothingPastTheEdge(app, "the account screen");
});

test("narrow width: the sheets fit a phone", async (app) => {
  for (const sheet of ["publishSheet", "displayNameSheet", "addInstallationSheet", "forgetAccountSheet"]) {
    await evalOn(app, "managePane", `${sheet}.open()`);
    await nothingPastTheEdge(app, sheet);
    await evalOn(app, "managePane", `${sheet}.close()`);
  }
});

test("narrow width: adding an account fits a phone", async (app) => {
  for (const screen of ["add", "create", "import"]) {
    await evalOn(app, "managePane", `view.screen = "${screen}"`);
    await nothingPastTheEdge(app, `the ${screen} screen`);
  }
  await evalOn(app, "managePane", `view.screen = "manage"`);
});

// Wide enough that the log is a table: every cell sits on its row's middle.
test("narrow width: a log wide enough to be a table has its cells on one line", async (app) => {
  await evalOn(app, "managePane", "view.width = 2400");
  try {
    await app.waitFor(async () => {
      if (await evalOn(app, "logTable", "showingCards") !== false) throw new Error("still cards");
    }, { timeout: 5000, interval: 250, description: "the log as a table" });
    const off = JSON.parse(await evalOn(app, "logTable", `(function () {
      var out = [], row = view.itemAtIndex(0).item;
      function walk(it) {
        if (!it || !it.visible || it.height <= 0) return;
        var y = it.mapToItem(row, 0, 0).y, mid;
        if (it.contentHeight !== undefined && it.verticalAlignment !== undefined && it.text) {
          var lead = it.verticalAlignment === Text.AlignVCenter ? (it.height - it.contentHeight) / 2
                   : it.verticalAlignment === Text.AlignBottom ? it.height - it.contentHeight : 0;
          mid = y + lead + it.contentHeight / 2;
          if (Math.abs(mid - row.height / 2) > 2)
            out.push("'" + it.text + "' at " + Math.round(mid) + " of " + Math.round(row.height));
          return;
        }
        for (var i = 0; i < it.children.length; i++) walk(it.children[i]);
      }
      walk(row);
      return JSON.stringify(out);
    })()`));
    if (off.length) throw new Error("off the row's middle: " + off.join(", "));
  } finally {
    await evalOn(app, "managePane", "view.width = 1100");
  }
});

test("narrow width: widened again, the sections and the log are side by side", async (app) => {
  await evalOn(app, "managePane", "view.width = 1100");
  await app.waitFor(async () => {
    if (await evalOn(app, "managePair", "sideBySide") !== true) throw new Error("still stacked");
  }, { timeout: 5000, interval: 250, description: "the sections beside the log" });
  await nothingPastTheEdge(app, "the account screen");
});

// The room past what the sections read at goes to the log.
test("narrow width: side by side, the log is the wider", async (app) => {
  await evalOn(app, "managePane", "view.width = 1280");
  try {
    await app.waitFor(async () => {
      const sections = await evalOn(app, "manageSections", "width");
      const log = await evalOn(app, "manageLog", "width");
      if (sections > 520) throw new Error(`sections ${sections} wide`);
      if (log <= sections) throw new Error(`log ${log} beside sections ${sections}`);
    }, { timeout: 5000, interval: 250, description: "the log wider than the sections" });
  } finally {
    await evalOn(app, "managePane", "view.width = 1100");
  }
});

run();
