// Runs storage.rules in the local Storage emulator, with the trips they look up in
// the Firestore emulator. The requests are those of the Firebase Storage SDK.
//
//   firebase emulators:exec --only firestore,storage --project demo-trippy "node --test test/rules/storage_rules.test.mjs"
//
// Do not run it at the same time as group_trip_rules.test.mjs: both clear Firestore.
import { test as nodeTest, beforeEach } from 'node:test';
import assert from 'node:assert/strict';

const firestoreHost = process.env.FIRESTORE_EMULATOR_HOST;
const storageHost = process.env.FIREBASE_STORAGE_EMULATOR_HOST;
const skip = !(firestoreHost && storageHost) && 'needs the Firestore and Storage emulators';
const test = (name, fn) => nodeTest(name, { skip }, fn);
const project = 'demo-trippy';
const documents = `projects/${project}/databases/(default)/documents`;
const bucket = `${project}.appspot.com`;
const files = `http://${storageHost}/v0/b/${bucket}/o`;
const MB = 1024 * 1024;

// --- Firestore, as admin ---

function enc(v) {
  if (Array.isArray(v)) return { arrayValue: { values: v.map(enc) } };
  if (typeof v === 'string') return { stringValue: v };
  return { mapValue: { fields: fields(v) } };
}
const fields = (o) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, enc(v)]));
async function save(path, data) {
  const r = await fetch(`http://${firestoreHost}/v1/${documents}/${path}`, {
    method: 'PATCH', headers: { authorization: 'Bearer owner' }, body: JSON.stringify({ fields: fields(data) }),
  });
  assert.equal(r.status, 200, await r.text());
}

// --- Storage, as the SDK ---

const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const auth = (uid) => !uid ? {} : { authorization: uid === 'ADMIN' ? 'Bearer owner'
  : `Firebase ${b64({ alg: 'none', typ: 'JWT' })}.${b64({
    iss: `https://securetoken.google.com/${project}`, aud: project, sub: uid, user_id: uid,
    iat: 1, exp: 4102444800, firebase: { sign_in_provider: 'password', identities: {} } })}.` };
const at = (path) => `${files}/${encodeURIComponent(path)}`;

/** Like ref.putData(bytes, SettableMetadata(contentType, customMetadata)). */
function upload(uid, path, { type = 'application/octet-stream', size = 4, metadata } = {}) {
  const part = (text) => Buffer.from(text);
  return fetch(`${files}?name=${encodeURIComponent(path)}`, {
    method: 'POST',
    headers: { ...auth(uid), 'x-goog-upload-protocol': 'multipart', 'content-type': 'multipart/related; boundary=XX' },
    body: Buffer.concat([
      part(`--XX\r\nContent-Type: application/json; charset=utf-8\r\n\r\n${JSON.stringify({ name: path, contentType: type, metadata })}`),
      part(`\r\n--XX\r\nContent-Type: ${type}\r\n\r\n`), Buffer.alloc(size, 'x'), part('\r\n--XX--')]),
  });
}
/** Like putData in the Android SDK, and for larger files on the web. */
async function uploadInSteps(uid, path, { type = 'application/octet-stream', size = 4, metadata } = {}) {
  const start = await fetch(`${files}?name=${encodeURIComponent(path)}`, {
    method: 'POST',
    headers: { ...auth(uid), 'x-goog-upload-protocol': 'resumable', 'x-goog-upload-command': 'start',
      'x-goog-upload-header-content-length': `${size}`, 'x-goog-upload-header-content-type': type,
      'content-type': 'application/json; charset=utf-8' },
    body: JSON.stringify({ name: path, contentType: type, metadata }),
  });
  if (start.status !== 200) return start;
  return fetch(start.headers.get('x-goog-upload-url'), {
    method: 'POST',
    headers: { ...auth(uid), 'x-goog-upload-command': 'upload, finalize', 'x-goog-upload-offset': '0' },
    body: Buffer.alloc(size, 'x'),
  });
}
const getMetadata = (uid, path) => fetch(at(path), { headers: auth(uid) });
const getData = (uid, path) => fetch(`${at(path)}?alt=media`, { headers: auth(uid) });
const list = (uid, folder) =>
  fetch(`${files}?prefix=${encodeURIComponent(`${folder}/`)}&delimiter=${encodeURIComponent('/')}`, { headers: auth(uid) });
const remove = (uid, path) => fetch(at(path), { method: 'DELETE', headers: auth(uid) });
const changeMetadata = (uid, path, change) => fetch(at(path), {
  method: 'PATCH', headers: { ...auth(uid), 'content-type': 'application/json' }, body: JSON.stringify(change) });

async function ok(promise) {
  const r = await promise;
  if (r.status !== 200 && r.status !== 204) {
    assert.fail(`expected success, got ${r.status}: ${(await r.text()).slice(0, 300)}`);
  }
  return r;
}
/** Only a permission error counts: a malformed request must not look safe. */
async function denied(promise) {
  const r = await promise;
  assert.equal(r.status, 403, `expected a denial, got ${r.status}: ${(await r.text()).slice(0, 300)}`);
}
/** Reading the metadata is also what getDownloadURL does. */
async function readable(uid, path) {
  await ok(getMetadata(uid, path));
  await ok(getData(uid, path));
}
async function unreadable(uid, path) {
  await denied(getMetadata(uid, path));
  await denied(getData(uid, path));
}

// --- Trips ---

/** Sam's trip s (editor eve, viewer vic) is in a group with Leo's trip l. */
const trip = (ownerId, members, extra = {}) => ({
  ownerId, members: { [ownerId]: 'owner', ...members }, memberIds: [ownerId, ...Object.keys(members)], ...extra });
const group = { id: 'g', status: 'active', memberUserIds: ['sam', 'eve', 'vic', 'leo'] };
const FOLDER = 'trips/s/attachments';
const F = `${FOLDER}/1_pass.pdf`;
const outsiders = ['leo', 'mallory', null];

beforeEach(async () => {
  if (skip) return;
  await fetch(`http://${firestoreHost}/emulator/v1/${documents}`, { method: 'DELETE' });
  for (const prefix of ['trips', 'users', 'attachments']) {
    const r = await ok(fetch(`${files}?prefix=${prefix}/`, { headers: auth('ADMIN') }));
    for (const { name } of (await r.json()).items ?? []) await ok(remove('ADMIN', name));
  }
  await save('trips/s', trip('sam', { eve: 'editor', vic: 'viewer' }, { groupId: 'g' }));
  await save('trips/l', trip('leo', {}, { groupId: 'g' }));
  await save('trip_groups/g', group);
});

test('trip files: the owner and editors upload, and get the download URL', async () => {
  for (const uid of ['sam', 'eve']) {
    const path = `${FOLDER}/${uid}.pdf`;
    await ok(upload(uid, path, { type: 'application/pdf', metadata: { owner: uid } }));
    await readable(uid, path);
  }
  for (const uid of ['vic', ...outsiders]) await denied(upload(uid, F));
  await denied(upload('sam', 'trips/l/attachments/x'));
  await denied(upload('sam', 'trips/none/attachments/x'));
  await denied(upload('sam', 'trips/s/other/x'));
  await denied(upload('sam', 'x'));
});

test('trip files: only members read and list them, not group peers', async () => {
  await ok(upload('sam', F));
  for (const uid of ['sam', 'eve', 'vic']) {
    await readable(uid, F);
    const { items } = await (await ok(list(uid, FOLDER))).json();
    assert.equal(items.length, 1);
  }
  for (const uid of outsiders) {
    await unreadable(uid, F);
    await denied(list(uid, FOLDER));
  }
  await denied(list('sam', 'trips'));
  await save('trip_groups/g', { ...group, status: 'dissolved' });
  await readable('vic', F);
  await unreadable('leo', F);
});

test('trip files: shared ones still open for peers, and anyone, by download URL', async () => {
  await ok(upload('sam', F));
  const { downloadTokens } = await (await ok(getMetadata('sam', F))).json();
  await ok(fetch(`${at(F)}?alt=media&token=${downloadTokens}`));
  await denied(fetch(`${at(F)}?alt=media&token=wrong`));
});

test('trip files: access ends with membership, and follows the role', async () => {
  await ok(upload('eve', F));
  await save('trips/s', trip('sam', { eve: 'viewer' }, { groupId: 'g' }));
  await unreadable('vic', F);
  await readable('eve', F);
  await denied(upload('eve', `${FOLDER}/2`));
  await denied(remove('eve', F));
  // A trip from before memberIds.
  const { memberIds, ...old } = trip('sam', { vic: 'viewer' });
  await save('trips/s', old);
  await readable('vic', F);
  await ok(upload('sam', `${FOLDER}/3`));
});

test('trip files: never overwritten or changed, and deleted by editors', async () => {
  await ok(upload('sam', F, { type: 'application/pdf' }));
  for (const uid of ['sam', 'eve', 'vic', ...outsiders]) {
    await denied(upload(uid, F, { size: 9 }));
    await denied(changeMetadata(uid, F, { contentType: 'text/html' }));
    await denied(changeMetadata(uid, F, { metadata: { owner: 'mallory' } }));
  }
  assert.equal((await (await getMetadata('sam', F)).json()).contentType, 'application/pdf');
  for (const uid of ['vic', ...outsiders]) await denied(remove(uid, F));
  await ok(remove('eve', F));
});

test('uploads in steps follow the same rules', async () => {
  const own = { metadata: { owner: 'sam' } };
  await ok(uploadInSteps('eve', F, { type: 'image/png', size: MB }));
  await readable('eve', F);
  await denied(uploadInSteps('eve', F));
  for (const uid of ['vic', ...outsiders]) await denied(uploadInSteps(uid, `${FOLDER}/2`));
  await denied(uploadInSteps('sam', `${FOLDER}/2`, { type: 'text/html' }));
  await denied(uploadInSteps('sam', `${FOLDER}/2`, { size: 25 * MB }));
  await ok(uploadInSteps('sam', 'attachments/2', own));
  await denied(uploadInSteps('eve', 'attachments/3', own));
  await denied(uploadInSteps('sam', 'attachments/3'));
});

test('size and type: what the app sends, under 25 MB', async () => {
  const own = { metadata: { owner: 'sam' } };
  for (const [i, type] of ['image/png', 'image/jpeg', 'image/webp', 'application/pdf', 'application/octet-stream'].entries()) {
    await ok(upload('sam', `${FOLDER}/${i}`, { type }));
    await ok(upload('sam', `attachments/${i}`, { type, ...own }));
  }
  for (const type of ['text/html', 'application/javascript', 'text/image/png']) {
    await denied(upload('sam', `${FOLDER}/x`, { type }));
    await denied(upload('sam', 'attachments/x', { type, ...own }));
  }
  for (const path of [`${FOLDER}/big`, 'attachments/big', 'users/sam/attachments/big']) {
    await denied(upload('sam', path, { size: 25 * MB, ...own }));
    await ok(upload('sam', path, { size: 25 * MB - 1, ...own }));
  }
});

test('files from before their trip exists: only for the uploader', async () => {
  const path = 'attachments/1_pass.pdf';
  await denied(upload('sam', path));
  await denied(upload('sam', path, { metadata: { owner: 'eve' } }));
  await denied(upload(null, path, { metadata: { owner: 'sam' } }));
  await ok(upload('sam', path, { metadata: { owner: 'sam' } }));
  await readable('sam', path);
  await denied(upload('sam', path, { size: 9, metadata: { owner: 'sam' } }));
  await denied(upload('mallory', path, { metadata: { owner: 'mallory' } }));
  for (const uid of ['eve', 'mallory', null]) {
    await unreadable(uid, path);
    await denied(changeMetadata(uid, path, { metadata: { owner: uid ?? 'x' } }));
    await denied(remove(uid, path));
  }
  for (const uid of ['sam', 'mallory', null]) await denied(list(uid, 'attachments'));
  await ok(remove('sam', path));
  // Older files have no owner, and open by download URL only.
  await ok(upload('ADMIN', path));
  for (const uid of ['sam', null]) {
    await unreadable(uid, path);
    await denied(remove(uid, path));
  }
});

test('user files: only for that user', async () => {
  const path = 'users/sam/attachments/a';
  for (const uid of ['eve', null]) await denied(upload(uid, path));
  await ok(upload('sam', path));
  await ok(upload('sam', path, { size: 9 }));
  await readable('sam', path);
  await ok(list('sam', 'users/sam/attachments'));
  for (const uid of ['eve', null]) {
    await unreadable(uid, path);
    await denied(list(uid, 'users/sam/attachments'));
    await denied(upload(uid, path));
    await denied(remove(uid, path));
  }
  await ok(remove('sam', path));
});

test('travel documents: Storage refuses everybody, also for a link', async () => {
  const path = 'travel_documents/d1/abc';
  await ok(upload('ADMIN', path));
  for (const uid of ['sam', 'eve', 'vic', 'leo', null]) {
    await unreadable(uid, path);
    await denied(list(uid, 'travel_documents/d1'));
    await denied(upload(uid, 'travel_documents/d1/new'));
    await denied(changeMetadata(uid, path, { contentType: 'text/html' }));
    await denied(remove(uid, path));
  }
  await ok(remove('ADMIN', path));
});
