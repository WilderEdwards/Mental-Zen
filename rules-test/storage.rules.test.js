// storage rules tests for the avatar upload
// runs on the storage emulator with fake users alice and bob

const { readFileSync } = require("node:fs");
const path = require("node:path");
const { before, after, test } = require("node:test");
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require("@firebase/rules-unit-testing");
const { ref, uploadBytes, getBytes } = require("firebase/storage");

let env;
const small = new Uint8Array(1024);
const big = new Uint8Array(2 * 1024 * 1024 + 1);
const jpeg = { contentType: "image/jpeg" };

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-mental-zen",
    storage: {
      rules: readFileSync(path.join(__dirname, "..", "storage.rules"), "utf8"),
    },
  });
});

after(async () => env.cleanup());

const storageFor = (uid) =>
  uid ? env.authenticatedContext(uid).storage() : env.unauthenticatedContext().storage();

test("owner can upload and download their avatar", async () => {
  const alice = storageFor("alice");
  await assertSucceeds(uploadBytes(ref(alice, "users/alice/avatar.jpg"), small, jpeg));
  await assertSucceeds(getBytes(ref(alice, "users/alice/avatar.jpg")));
});

test("another account cannot read or overwrite it", async () => {
  const bob = storageFor("bob");
  await assertFails(getBytes(ref(bob, "users/alice/avatar.jpg")));
  await assertFails(uploadBytes(ref(bob, "users/alice/avatar.jpg"), small, jpeg));
});

test("signed out is denied", async () => {
  await assertFails(uploadBytes(ref(storageFor(null), "users/alice/avatar.jpg"), small, jpeg));
});

test("files over 2 mb are refused", async () => {
  await assertFails(uploadBytes(ref(storageFor("alice"), "users/alice/avatar.jpg"), big, jpeg));
});

test("non-images are refused", async () => {
  await assertFails(
    uploadBytes(ref(storageFor("alice"), "users/alice/avatar.jpg"), small, { contentType: "text/plain" }),
  );
});

test("any other path is denied", async () => {
  await assertFails(uploadBytes(ref(storageFor("alice"), "users/alice/notes.txt"), small, jpeg));
});
