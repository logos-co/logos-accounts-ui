// The log's notice says what a publish did, and its ✕ dismisses it every time. The design
// system's hide(), which the ✕ calls, does nothing while the notice's `shown` is false, and the
// app shows the notice through `visible`: the first ✕ left `shown` false, so a later notice's ✕
// did nothing. Run with `nix run .#ui-tests`.
import { createPrivateKey, createPublicKey, randomBytes } from "node:crypto";
import { mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";

process.env.LOGOS_ACCOUNTS_STORE_URL = "memory";

// One account with no password, so the account screen is what opens.
const vault = join(mkdtempSync(join(tmpdir(), "accounts-notice-")), "vault");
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

// Evaluated in the context of the object, so the ids of its file resolve.
async function evalOn(app, objectName, expression) {
  const match = ((await app.findByProperty("objectName", objectName)).matches ?? [])[0];
  if (!match) throw new Error(`no ${objectName}`);
  const res = await app.inspector.send("evaluate", { objectId: match.id, expression });
  if (res.error) throw new Error(res.error);
  return res.result;
}
const onView = (app, expression) => evalOn(app, "managePane", expression);
const STATE = `JSON.stringify({ pending: store.pending.length, busy: store.busy,
                                notice: store.backend.noticeTitle, status: store.backend.statusText })`;

async function until(app, expression, description, timeout = 10000) {
  await app.waitFor(async () => {
    if (await onView(app, expression) !== true) throw new Error(`${description}: ${await onView(app, STATE)}`);
  }, { timeout, interval: 250, description });
}

test("notice: the account screen opens, its log read", async (app) => {
  await until(app, "managePane.visible && store.resolved && !store.loading && !store.busy",
              "the account screen", 60000);
});

for (const round of ["first", "second", "third"]) {
  test(`notice: the ${round} publish's notice is dismissed by its ✕`, async (app) => {
    await onView(app, `store.backend.stageSetDisplayName("Alice, ${round}")`);
    await until(app, "store.pending.length > 0 && !store.busy", "the name staged");
    await onView(app, "store.backend.publish()");
    await until(app, `store.backend.noticeTitle === "Published" && !store.busy`, "published", 15000);
    if (await evalOn(app, "logNotice", "visible") !== true) throw new Error("the notice is not shown");
    // What a tap on the ✕ does.
    await evalOn(app, "logNotice", "closeButtonItem.clicked(); true");
    await until(app, `store.backend.noticeKind === ""`, "the notice dismissed", 5000);
    if (await evalOn(app, "logNotice", "visible") !== false) throw new Error("the notice is still shown");
  });
}

run();
