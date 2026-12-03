// logos-account-core: the account write path, as a linkable library.
//
// Link against liblogos_account_core.a. The library is the whole of what this
// app decides about an account: it holds the keys, stages edits to a log, signs
// them and publishes them, and reads the logs of accounts whose key is
// elsewhere. Nothing below is a Logos module call, so no key and no password
// crosses a process boundary.
//
// Logs live in the account registry on a Logos Execution Zone. Reads go to the
// sequencer directly. A write is a LEZ transaction someone has to pay for, so
// the library prepares it and hands it to the submitter the caller registers,
// which sends it through a wallet.
//
// Ownership: every char * returned here belongs to the caller and must be
// released with logos_account_core_string_free, which clears it first. The
// const char * defaults are static and never freed.
//
// Replies: every call returns JSON with an `ok` field. A failure is
// {"ok":false,"error":"..."} rather than a null return, so a caller that only
// ever parses JSON stays correct on every path.
//
// Threads: the handle is internally synchronised, so calls may be made from
// any thread. They are not cancellable, and the two that reach the network
// (refresh, publish) block for as long as the store takes.
//
// No function unwinds, and every one tolerates a NULL handle or NULL string.
// A string that is not UTF-8 is refused, never read as absent.

#ifndef LOGOS_ACCOUNT_CORE_H
#define LOGOS_ACCOUNT_CORE_H

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct LogosAccountCore LogosAccountCore;

// The LEZ sequencer this app reads from when nothing else says otherwise, and
// the registry program on it, empty while none is deployed. Static: do not
// free them.
const char *logos_account_core_default_sequencer_url(void);
const char *logos_account_core_default_registry_program(void);

// Open the vault directory at `vault_dir`, creating it on first write, and
// point the app at the account registry deployed at `program` (a base58 LEZ
// account id) on `sequencer_url`. The literal "memory" as the sequencer
// selects an in-process store, which is what a harness with no network gets.
// An empty `program` opens, and fails every read and publish until set.
//
// Returns NULL only if an argument is absent or not UTF-8.
LogosAccountCore *logos_account_core_new(const char *vault_dir, const char *sequencer_url,
                                         const char *program);

// Like logos_account_core_new, but publishing to chat-store's /v1/account at
// `store_url` instead of the registry, with no wallet involved. "memory"
// selects the in-process store.
LogosAccountCore *logos_account_core_new_with_chat_store(const char *vault_dir,
                                                         const char *store_url);

// Pay for every registry publish with `key_hex`, the key of a funded LEE
// account, instead of the submitter: no wallet is involved. Returns false if
// the key does not parse. Safe on NULL.
bool logos_account_core_set_payer_key(LogosAccountCore *core, const char *key_hex);

// Carries one relay submission, a JSON object, to the relay and returns
//
//   {"ok":true,"reply":"<the relay's reply, a JSON object, as a string>"}
//
// or {"ok":false,"error":"..."} if it could not be delivered. Called from the
// thread a publish runs on; the string stays the sender's, and must stay valid
// until the next call.
typedef const char *(*logos_account_core_relay_fn)(void *context, const char *request_json);

// Have an account relay publish and pay for registry writes while sponsoring is
// on, which it is by default, with `send` carrying each submission to it, e.g.
// over libp2p. `token`, if not NULL, is sent as its credentials. A relay that
// refuses or does not publish in time fails the publish with its reason. Safe
// on NULL.
void logos_account_core_set_relay_sender(LogosAccountCore *core, logos_account_core_relay_fn send,
                                         void *context, const char *token);

// Whether the relay pays for registry writes, or the submitter or payer key
// does. Safe on NULL.
void logos_account_core_set_sponsored(LogosAccountCore *core, bool on);

// The libp2p protocol an account relay is sent a submission on, which is also
// the service relays advertise on libp2p service discovery. Static: do not
// free it.
const char *logos_account_core_relay_protocol(void);

// The relays for the registry `program` (base58) among `records_json`, the
// array libp2p answers a service discovery lookup of the relay protocol with,
// [{"peerId":…,"addrs":[…],"services":[{"id":…,"data":base64}]}]:
//
//   {"ok":true,"relays":[{"peerId":…,"addrs":[…]}]}
//
// Only relays that serve anyone are listed, eight at most. Anyone can advertise
// one, so send a relay found this way no credentials. Takes no handle, and may
// be called from the relay sender. Release the reply with
// logos_account_core_string_free.
char *logos_account_core_relay_candidates(const char *program, const char *records_json);

// Sends one registry write. Called from the thread a publish runs on, with
//
//   {"program":hex,"account":hex,"instruction":hex,"gasLimit":n}
//
// `account` is the one account the transaction names, not signing, in the
// shard of `program`, and `instruction` its data. The submitter picks the fee
// payer. It returns {"ok":true} once a sequencer has taken the transaction, or
// {"ok":false,"error":"..."}; the string stays the submitter's, and must stay
// valid until the next call. The library then waits for the log on chain.
typedef const char *(*logos_account_core_submit_fn)(void *context, const char *request_json);

// Route every publish through `submit`. Until one is set, a publish to the
// registry fails. Safe on NULL.
void logos_account_core_set_submitter(LogosAccountCore *core, logos_account_core_submit_fn submit,
                                      void *context);

// Safe on NULL.
void logos_account_core_free(LogosAccountCore *core);

// Clear and release any char * returned by this library. Safe on NULL.
void logos_account_core_string_free(char *text);

// {"ok":true,"store":"…","accounts":[{address,managed,protected,locked,
//                                     resolved,displayName,pending,problem}]}
//
// Reads no store. Every account this app has, the ones it holds a key for
// first and the ones it only observes after, which is the order a switcher
// lists them in. `managed` is false for an observed account, which has no key
// here, nothing to protect and nothing to publish. `locked` is true for a
// sealed account this handle has not unlocked. `resolved` says the store
// has answered for the account this session; `displayName` is null until it
// has, and when the log names none. `problem` is null unless the last read did
// not land: one of "unverified", "forked", "unanswered".
char *logos_account_core_accounts(LogosAccountCore *core);

// Generate an account and take it into the vault. A NULL `password` means the
// account chooses none, and its key is then stored in the clear. A sealed one
// starts unlocked, as logos_account_core_unlock leaves it.
// {"ok":true,"address":"<64 hex>"}
char *logos_account_core_create_account(LogosAccountCore *core, const char *password);

// Take an account made elsewhere, from the 32-byte secret its holder exported
// as 64 hex characters. {"ok":true,"address":"<64 hex>","alreadyHeld":b}: an
// account the vault already holds is found rather than refused, and kept as it
// is, password and all. A sealed one taken in starts unlocked.
char *logos_account_core_import_account(LogosAccountCore *core,
                                        const char *secret_hex,
                                        const char *password);

// {"ok":true,"key":"<64 hex>"}: the account's own secret. Whoever holds those
// bytes is the account, so a copy the caller makes of the reply is worth
// clearing too.
char *logos_account_core_export_account(LogosAccountCore *core,
                                        const char *address,
                                        const char *password);

// Open a sealed account's key and hold it until the handle is freed, so a
// publish asks for no password. An export still asks for it. Refused for a
// wrong password, and for an account that has none.
char *logos_account_core_unlock(LogosAccountCore *core,
                                const char *address,
                                const char *password);

// Drop the account and its key from the vault. Nothing here can recover it,
// and the log it signed can never be extended again.
char *logos_account_core_forget_account(LogosAccountCore *core, const char *address);

// Start reading the log published under this address, whose key is somewhere
// else. {"ok":true,"alreadyObserved":b}: an address already observed is found
// rather than refused. An address the vault holds is refused, since this app
// manages that account rather than observing it.
//
// Nothing is read here: the address is taken on, and
// logos_account_core_refresh fetches it.
char *logos_account_core_observe_account(LogosAccountCore *core, const char *address);

// Stop reading the log under this address, dropping what was read with it.
// Refused for an address this app does not observe. Nothing is lost that the
// store does not still hold.
char *logos_account_core_stop_observing(LogosAccountCore *core, const char *address);

// {"ok":true,"dropped":n}: read the store for this account, adopting the log
// only where it extends what is already held, and drop the staged edits that
// log already holds. n counts them since the last answer, so a publish that
// failed after its own read leaves its count to this one.
char *logos_account_core_refresh(LogosAccountCore *core, const char *address);

// {"ok":true,"state":{…}}: everything the Manage pane draws for one account,
// from what is already held. Reads no store.
//
// state = { address, managed, protected, locked, resolved, readAtMs, problem,
//           published, logBytes, maxBytes,
//           displayName, displayNameIndex,
//           previousNames:[{index,value}], installations:[{index,key}],
//           entries:[{index,kind,context,value,live,target,bytes,
//                     supersededBy}],
//           otherEntries:[…], unreadable, pending:[…],
//           costs:{installation,remove,displayName} }
//
// `entries` is every entry the account ever wrote, in order, each carrying the
// index a revocation targets and what it costs the log's 128 KiB lifetime
// budget. `kind` is one of installation, displayName, key, text, revocation,
// other. `pending` holds the entries the next publish will append, in the same
// shape and numbered as they will be once it lands. `costs` is what one more
// entry of each kind would cost, for a dialog that names the price before the
// edit exists; a display name costs `displayName` plus its own UTF-8 bytes.
// `resolved` says the store has answered for this account since the handle
// was opened, so a false `published` beside it means nothing was published
// rather than that the store could not be asked. `readAtMs` is when it
// answered, in milliseconds since the epoch, and null until it has. `problem`
// is why the last read did not land, null where it did: "unverified" for a log
// whose signature does not check against the address, "forked" for one that
// does not extend the log already read, "unanswered" for a store that did not
// answer with a log at all. Set beside a resolved account, it says the copy on
// screen is not the store's last word.
//
// Several display names can be live at once. The highest-indexed is the one
// in force, `displayName` at `displayNameIndex`, and each earlier one carries
// that index as `supersededBy`; `previousNames` lists the earlier ones newest
// first. `installations` is newest first too. `otherEntries` holds the live
// entries, in the shape of `entries`, under a namespace other than the two
// this app writes, profile and chat.
//
// `managed` is false for an observed account: the whole of what this app can
// do with it is on this reply, and every call below is refused for it.
// `locked` is true for a sealed account this handle has not unlocked, which
// can stage but not publish.
//
// Every stage call below is refused while `unreadable` is set, and for an edit
// that would take the log last read past its budget. A publish measures again
// against the log it reads.
char *logos_account_core_state(LogosAccountCore *core, const char *address);

// Stage an endorsement of an installation's public key, as 64 hex characters.
// Refused for a key already live in the log, under any context.
char *logos_account_core_stage_add_installation(LogosAccountCore *core,
                                                const char *address,
                                                const char *key_hex);

// Stage the display name, one entry appended after the names already live.
// Replaces any name already staged. The name in force drops a staged rename,
// and is refused when none is staged; refused too is a name that shows nothing
// or holds line breaks, control characters or text-direction overrides.
char *logos_account_core_stage_set_display_name(LogosAccountCore *core,
                                                const char *address,
                                                const char *name);

// Stage a revocation of the entry at `index`, which must be live now.
char *logos_account_core_stage_revoke(LogosAccountCore *core,
                                      const char *address,
                                      uint32_t index);

// Throw away everything staged for this account. Nothing was written, so
// nothing is undone.
char *logos_account_core_discard_pending(LogosAccountCore *core, const char *address);

// Read the store, then sign and publish every staged edit it does not already
// hold as one update. All or nothing: one rejected entry writes none of them.
// {"ok":true,"firstNewIndex":n,"dropped":d}: the index of the first entry
// written, null when the store already held every staged edit, and the staged
// edits it held, counted as refresh counts them. Refused while the account is
// locked, before the store is read.
char *logos_account_core_publish(LogosAccountCore *core, const char *address);

#ifdef __cplusplus
}
#endif

#endif // LOGOS_ACCOUNT_CORE_H
