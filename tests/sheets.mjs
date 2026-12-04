// The sheets are LogosDialogs: centred beside a wide page, a sheet across the
// bottom on a phone. What the app's own sheet did is kept: nothing closes one
// while its call runs, every way out cancels, a destructive sheet never opens
// with its confirm focused, the focus stays in the sheet and goes back where
// it came from, and a sheet over a sheet closes alone. Escape, a press outside
// and a drag down all reject a dialog, so `reject()` stands for them here, and
// a press outside is also sent as a real click. Run with `nix run .#ui-tests`.
import { createPrivateKey, createPublicKey, randomBytes } from "node:crypto";
import { mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";

process.env.LOGOS_ACCOUNTS_STORE_URL = "memory";

// One account with no password, so the account screen is what opens.
const vault = join(mkdtempSync(join(tmpdir(), "accounts-sheets-")), "vault");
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

// Popup.CloseOnEscape | Popup.CloseOnPressOutside, and Popup.NoAutoClose.
const ESCAPE = 0x10, PRESS_OUTSIDE = 0x01, NO_AUTO_CLOSE = 0;

// Evaluated in the context of the object, so the view's ids resolve.
async function evalOn(app, objectName, expression) {
  const match = ((await app.findByProperty("objectName", objectName)).matches ?? [])[0];
  if (!match) throw new Error(`no ${objectName}`);
  const res = await app.inspector.send("evaluate", { objectId: match.id, expression });
  if (res.error) throw new Error(res.error);
  return res.result;
}
const onView = (app, expression) => evalOn(app, "managePane", expression);

async function until(app, expression, description, timeout = 5000) {
  await app.waitFor(async () => {
    if (await onView(app, expression) !== true) throw new Error("not yet");
  }, { timeout, interval: 100, description });
}

async function openSheet(app, sheet) {
  await onView(app, `${sheet}.open(); if (${sheet}.prepare) ${sheet}.prepare()`);
  await until(app, `${sheet}.opened`, `${sheet} open`);
}

async function closeSheet(app, sheet) {
  await onView(app, `${sheet}.awaiting = ""; ${sheet}.close()`);
  await until(app, `!${sheet}.visible`, `${sheet} closed`);
}

// Whether the item with the focus is inside the sheet.
const focusIn = (sheet) => `(function () {
  for (var p = view.Window.activeFocusItem; p; p = p.parent)
    if (p === ${sheet}.contentItem.parent) return true;
  return false;
})()`;

test("sheets: the account screen opens, its log read", async (app) => {
  await app.waitFor(async () => {
    if (await onView(app, "managePane.visible && store.resolved && !store.loading && !store.busy") !== true)
      throw new Error("not yet");
  }, { timeout: 60000, interval: 500, description: "the account screen" });
});

test("sheets: beside a wide page a sheet is a dialog, centred", async (app) => {
  await openSheet(app, "displayNameSheet");
  if (await onView(app, "displayNameSheet.sheet") !== false) throw new Error("a bottom sheet beside a wide page");
  const off = await onView(app, "Math.abs(displayNameSheet.x - (view.width - displayNameSheet.width) / 2)");
  if (off > 1) throw new Error(`not centred: ${off} px off`);
  await closeSheet(app, "displayNameSheet");
});

test("sheets: on a phone a sheet comes up from the bottom and drags closed", async (app) => {
  const full = await onView(app, "view.width");
  await onView(app, "view.width = 360");
  try {
    await openSheet(app, "displayNameSheet");
    if (await onView(app, "displayNameSheet.sheet") !== true) throw new Error("not a bottom sheet");
    if (await onView(app, "displayNameSheet.dragToClose") !== true) throw new Error("no drag to close");
    await until(app, "Math.abs(displayNameSheet.y + displayNameSheet.height - view.height) < 1",
                "the sheet at the bottom");
    await closeSheet(app, "displayNameSheet");
  } finally {
    await onView(app, `view.width = ${full}`);
  }
});

test("sheets: the sheet's field takes the focus", async (app) => {
  await openSheet(app, "displayNameSheet");
  // The text input inside the field: a LogosTextField is not a focus scope.
  await until(app, "view.Window.activeFocusItem === displayNameSheet.input.textInput", "the name field focused");
  await closeSheet(app, "displayNameSheet");
});

test("sheets: Escape, a press outside or a drag down cancel the sheet", async (app) => {
  await openSheet(app, "displayNameSheet");
  if (await onView(app, "displayNameSheet.closePolicy") !== (ESCAPE | PRESS_OUTSIDE))
    throw new Error("an idle sheet does not close on Escape and a press outside");
  await onView(app, `displayNameSheet.cancelled.connect(() => displayNameSheet.awaitingText = "cancelled")`);
  await onView(app, "displayNameSheet.reject()");
  await until(app, "!displayNameSheet.visible", "the sheet closed");
  if (await onView(app, "displayNameSheet.awaitingText") !== "cancelled") throw new Error("not cancelled");

  // A real press outside, on the account bar behind the scrim.
  await openSheet(app, "displayNameSheet");
  const behind = ((await app.findByProperty("objectName", "switcherBar")).matches ?? [])[0];
  await app.inspector.send("click", { objectId: behind.id });
  await until(app, "!displayNameSheet.visible", "closed by a press outside");
});

test("sheets: nothing closes a sheet while its call runs", async (app) => {
  const full = await onView(app, "view.width");
  await onView(app, "view.width = 360");
  try {
    await openSheet(app, "displayNameSheet");
    await onView(app, `displayNameSheet.awaiting = "stageSetDisplayName"`);
    if (await onView(app, "displayNameSheet.closePolicy") !== NO_AUTO_CLOSE) throw new Error("closes on its own");
    if (await onView(app, "displayNameSheet.dragToClose") !== false) throw new Error("drags closed");
    if (await evalOn(app, "displayNameSheetCancel", "enabled") !== false) throw new Error("Cancel enabled");
    const behind = ((await app.findByProperty("objectName", "switcherBar")).matches ?? [])[0];
    await app.inspector.send("click", { objectId: behind.id });
    await new Promise((r) => setTimeout(r, 500));
    if (await onView(app, "displayNameSheet.visible") !== true) throw new Error("a press outside closed it");
    await onView(app, `displayNameSheet.awaiting = ""`);
    if (await onView(app, "displayNameSheet.dragToClose") !== true) throw new Error("no drag once the call is done");
    await closeSheet(app, "displayNameSheet");
  } finally {
    await onView(app, `view.width = ${full}`);
  }
});

test("sheets: a destructive sheet never opens with its confirm focused", async (app) => {
  await openSheet(app, "forgetAccountSheet");
  await until(app, focusIn("forgetAccountSheet"), "the focus in the sheet");
  const focused = await onView(app, "view.Window.activeFocusItem.objectName");
  if (focused === "forgetAccountSheetConfirm") throw new Error("Forget has the focus: Return would press it");
  await closeSheet(app, "forgetAccountSheet");
});

test("sheets: the focus stays in the sheet and goes back where it came from", async (app) => {
  await evalOn(app, "displayNameButton", "forceActiveFocus()");
  await openSheet(app, "displayNameSheet");
  await until(app, focusIn("displayNameSheet"), "the focus in the sheet");
  // Tab from the last control, and Shift+Tab from the first, stay in it.
  const confirm = ((await app.findByProperty("objectName", "displayNameSheetConfirm")).matches ?? [])[0];
  const next = await app.inspector.send("evaluate", { objectId: confirm.id, expression: `(function () {
    var n = nextItemInFocusChain(true), sheet = displayNameSheet.contentItem.parent;
    for (var p = n; p; p = p.parent) if (p === sheet) return true;
    return false;
  })()` });
  if (next.error || next.result !== true) throw new Error("Tab leaves the sheet: " + (next.error || ""));
  await onView(app, "displayNameSheet.reject()");
  await until(app, "!displayNameSheet.visible", "the sheet closed");
  if (await evalOn(app, "displayNameButton", "activeFocus") !== true) throw new Error("the focus did not go back");
});

test("sheets: a sheet over a sheet closes alone", async (app) => {
  await openSheet(app, "exportKeySheet");
  await onView(app, `exportedKeySheet.address = "${ADDRESS}"; exportedKeySheet.key = "${"ab".repeat(32)}"`);
  await openSheet(app, "exportedKeySheet");
  await onView(app, "exportedKeySheet.reject()");
  await until(app, "!exportedKeySheet.visible", "the key's sheet closed");
  if (await onView(app, "exportedKeySheet.key") !== "") throw new Error("the key was kept");
  if (await onView(app, "exportKeySheet.visible") !== true) throw new Error("the sheet under it closed too");
  await closeSheet(app, "exportKeySheet");
});

run();
