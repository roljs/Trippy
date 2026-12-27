// Runs firestore.rules in the local emulator against the requests that
// FirestoreTripRepository makes for Group Trips, plus attacks on them.
//
//   firebase emulators:exec --only firestore --project demo-trippy "node --test test/rules/group_trip_rules.test.mjs"
//
// The `demo-` project id keeps the emulator away from any real project.
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';

const host = process.env.FIRESTORE_EMULATOR_HOST;
assert.ok(host, 'Run this through `firebase emulators:exec`.');
const project = 'demo-trippy';
const root = `projects/${project}/databases/(default)/documents`;
const api = `http://${host}/v1/${root}`;
const now = '2026-12-19T12:00:00.000';

// --- Minimal REST client ---

const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const token = (uid) =>
  `${b64({ alg: 'none', typ: 'JWT' })}.${b64({
    iss: `https://securetoken.google.com/${project}`, aud: project, sub: uid,
    user_id: uid, iat: 1, exp: 4102444800,
    firebase: { sign_in_provider: 'password', identities: {} },
  })}.`;

function enc(v) {
  if (v === null) return { nullValue: null };
  if (Array.isArray(v)) return { arrayValue: { values: v.map(enc) } };
  switch (typeof v) {
    case 'string': return { stringValue: v };
    case 'boolean': return { booleanValue: v };
    case 'number': return { integerValue: String(v) };
    default: return { mapValue: { fields: fields(v) } };
  }
}
const fields = (o) =>
  Object.fromEntries(Object.entries(o).map(([k, v]) => [k, enc(v)]));
function dec(v) {
  if ('arrayValue' in v) return (v.arrayValue.values ?? []).map(dec);
  if ('mapValue' in v) return decFields(v.mapValue.fields);
  if ('integerValue' in v) return Number(v.integerValue);
  return Object.values(v)[0];
}
const decFields = (f = {}) =>
  Object.fromEntries(Object.entries(f).map(([k, v]) => [k, dec(v)]));
const q = (k) => `\`${k}\``;
/** Field paths a `set(merge: true)` writes: the leaves of nested maps. */
const leaves = (o, p = '') => Object.entries(o).flatMap(([k, v]) =>
  v && typeof v === 'object' && !Array.isArray(v) && Object.keys(v).length
    ? leaves(v, `${p}${q(k)}.`) : [`${p}${q(k)}`]);

const name = (path) => `${root}/${path}`;
const set = (path, data) => ({ update: { name: name(path), fields: fields(data) } });
const merge = (path, data) =>
  ({ ...set(path, data), updateMask: { fieldPaths: leaves(data) } });
/** `paths` maps field paths (arrays) to values; undefined deletes the field. */
function update(path, paths) {
  const data = {};
  const mask = [];
  for (const [keys, value] of paths) {
    mask.push(keys.map(q).join('.'));
    if (value === undefined) continue;
    let at = data;
    for (const k of keys.slice(0, -1)) at = at[k] ??= {};
    at[keys.at(-1)] = value;
  }
  return { ...set(path, data), updateMask: { fieldPaths: mask }, currentDocument: { exists: true } };
}
const patch = (path, o) => update(path, Object.entries(o).map(([k, v]) => [[k], v]));
const del = (path) => ({ delete: name(path) });

async function call(uid, url, init = {}) {
  const headers = { 'content-type': 'application/json' };
  if (uid) headers.authorization = `Bearer ${uid === 'ADMIN' ? 'owner' : token(uid)}`;
  const res = await fetch(url, { ...init, headers });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null, text };
}
const commit = (uid, ...writes) =>
  call(uid, `${api}:commit`, { method: 'POST', body: JSON.stringify({ writes }) });
const get = (uid, path) => call(uid, `${api}/${path}`);
const query = (uid, path, filter, limit) => {
  const at = path.split('/');
  const collectionId = at.pop();
  return call(uid, `${api}${at.length ? `/${at.join('/')}` : ''}:runQuery`, {
    method: 'POST',
    body: JSON.stringify({ structuredQuery: {
      from: [{ collectionId }],
      ...(filter && { where: { fieldFilter: {
        field: { fieldPath: filter[0] }, op: filter[1], value: enc(filter[2]) } } }),
      ...(limit && { limit }),
    } }),
  });
};
const where = {
  mine: (uid) => ['memberUserIds', 'ARRAY_CONTAINS', uid],
  owned: (tripId) => ['ownerTripId', 'EQUAL', tripId],
};

async function ok(promise) {
  const r = await promise;
  assert.equal(r.status, 200, r.text.slice(0, 600));
  return r.body;
}
/** Only a permission error counts: a malformed request must not look safe. */
async function denied(promise) {
  const r = await promise;
  assert.equal(r.status, 403, `expected a denial, got ${r.status}: ${r.text.slice(0, 300)}`);
}
const admin = (...writes) => ok(commit('ADMIN', ...writes));
async function read(path) {
  const r = await get('ADMIN', path);
  return r.status === 404 ? null : decFields(r.body.fields);
}

// --- Documents, shaped like the Dart models' toMap() ---

const trip = (id, ownerId, others = {}) => ({
  id, title: `Trip ${id}`, destination: 'Lisbon',
  startDate: '2027-05-02T00:00:00.000', endDate: '2027-05-08T00:00:00.000',
  ownerId, inviteCode: `TRP-${id}`, defaultInviteRole: 'editor',
  members: { [ownerId]: 'owner', ...others },
  memberIds: [ownerId, ...Object.keys(others)],
  dayLocations: {}, links: [], attachments: [], createdAt: now, updatedAt: now,
});
const linkFields = (groupId, members) => ({
  groupId, groupPartyName: 'Party', groupPartyColor: '#2563EB',
  groupDefaultVisibility: 'shared', groupMemberUserIds: members,
});
const party = (t) => ({
  tripId: t.id, displayName: `Party ${t.id}`, colorHex: '#2563EB',
  memberIds: t.memberIds, defaultVisibility: 'shared', joinedAt: now,
});
function groupDoc(ownerUserId, trips = [], extra = {}) {
  return {
    id: 'g', title: 'Lisbon 2027', destination: 'Lisbon',
    startDate: '2027-05-01T00:00:00.000', endDate: '2027-05-10T00:00:00.000',
    inviteCode: 'GRP-G001', createdByUserId: ownerUserId, ownerUserId, status: 'active',
    memberUserIds: [...new Set([ownerUserId, ...trips.flatMap((t) => t.memberIds)])],
    partyTrips: Object.fromEntries(trips.map((t) => [t.id, party(t)])),
    createdAt: now, updatedAt: now, ...extra,
  };
}
const invite = (g) => ({
  inviteCode: g.inviteCode, groupId: g.id, title: g.title, destination: g.destination,
  startDate: g.startDate, endDate: g.endDate, hostPartyName: 'Host',
  partyCount: Object.keys(g.partyTrips).length, updatedAt: now, status: 'active',
});
const stay = (id, tripId, extra = {}) => ({
  id, tripId, type: 'rental', name: 'Alfama House',
  checkInDate: '2027-05-02T00:00:00.000', checkOutDate: '2027-05-05T00:00:00.000',
  links: [], attachments: [], linkedActivityIds: [], isVisibleToGroup: true, ...extra,
});
const activity = (id, tripId, extra = {}) => ({
  id, tripId, date: '2027-05-03T00:00:00.000', startTime: '10:00', title: 'Tram 28',
  category: 'attraction', bookingStatus: 'planned', isCompleted: false,
  links: [], attachments: [], isVisibleToGroup: true, ...extra,
});
const flight = (id, tripId, extra = {}) => ({
  id, tripId, airline: 'TAP', flightNumber: 'TP1', departureAirport: 'JFK',
  arrivalAirport: 'LIS', departureTime: '2027-05-01T20:00:00.000',
  arrivalTime: '2027-05-02T08:00:00.000', isOvernight: true, isNightStay: false,
  isMainArrival: true, isMainDeparture: false, links: [], attachments: [],
  linkedActivityIds: [], isVisibleToGroup: true, ...extra,
});
const items = { stays: stay, activities: activity, flights: flight };
const itemType = { stays: 'stay', activities: 'activity', flights: 'flight' };
const asGroupItem = (tripId) => ({
  groupId: 'g', ownerTripId: tripId, ownerPartyName: 'Party', promotedAt: now,
});
const details = (kind, itemId, tripId, shared = false) => ({
  partyTripId: tripId, partyDisplayName: 'Party', groupId: 'g',
  itemType: itemType[kind], itemId, isSharedWithGroup: shared, seat: '1A',
  links: [], attachments: [], updatedAt: now,
});

// --- Requests, as FirestoreTripRepository makes them ---

const G = 'trip_groups/g';
const I = 'group_invites/GRP-G001';
const clearGroup = Object.keys(linkFields('', [])).map((k) => [[k], undefined]);

function linkWrites(g, t) {
  const next = groupDoc(g.ownerUserId ?? g.createdByUserId, []);
  const members = [...new Set([next.ownerUserId,
    ...Object.values(g.partyTrips).flatMap((p) => p.memberIds), ...t.memberIds])];
  const after = { ...g, partyTrips: { ...g.partyTrips, [t.id]: party(t) } };
  return [
    update(G, [[['partyTrips', t.id], party(t)], [['memberUserIds'], members], [['updatedAt'], now]]),
    set(I, invite(after)),
    merge(`trips/${t.id}`, { ...t, ...linkFields('g', members), lastModifiedAt: now, lastModifiedSource: 'ui' }),
  ];
}
/**
 * A newcomer joins with trip `t`, as joinTripGroup does: without reading the
 * group. Updating the invite, whose id is the code, proves they have the code.
 */
const later = '2026-12-19T12:05:00.000';
function joinWrites(t, { partyCount = 1, change = {}, extra = [] } = {}) {
  return [
    { ...update(G, [[['partyTrips', t.id], { ...party(t), ...change }], [['updatedAt'], later], ...extra]),
      updateTransforms: [{ fieldPath: 'memberUserIds',
        appendMissingElements: { values: t.memberIds.map(enc) } }] },
    patch(I, { partyCount: partyCount + 1, updatedAt: later,
      ...(partyCount === 0 && { hostPartyName: 'Party' }) }),
    merge(`trips/${t.id}`, { ...t, ...linkFields('g', t.memberIds), lastModifiedAt: later, lastModifiedSource: 'ui' }),
  ];
}
async function unlinkWrites(tripId) {
  const g = await read(G);
  const t = await read(`trips/${tripId}`);
  const writes = [];
  if (g?.partyTrips[tripId]) {
    const { [tripId]: _, ...rest } = g.partyTrips;
    const members = [...new Set([g.ownerUserId ?? g.createdByUserId,
      ...Object.values(rest).flatMap((p) => p.memberIds)])];
    writes.push(update(G, [[['partyTrips', tripId], undefined],
      [['memberUserIds'], members], [['updatedAt'], now]]));
    if (g.status !== 'dissolved') writes.push(set(I, invite({ ...g, partyTrips: rest })));
  }
  if (t?.groupId === 'g') {
    writes.push(update(`trips/${tripId}`, [...clearGroup, [['updatedAt'], now]]));
  }
  return writes;
}
async function unlink(uid, tripId) {
  await ok(get(uid, G));
  return commit(uid, ...await unlinkWrites(tripId));
}
async function cleanup(uid, tripId) {
  const g = await read(G);
  for (const [kind, build] of Object.entries(items)) {
    await ok(query(uid, `${G}/${kind}`, where.owned(tripId)));
    const rows = await ok(query('ADMIN', `${G}/${kind}`, where.owned(tripId)));
    for (const { document } of rows.filter((r) => r.document)) {
      const id = document.name.split('/').at(-1);
      await Promise.all(Object.keys(g.partyTrips).map((p) =>
        ok(commit(uid, del(`${G}/${kind}/${id}/party_details/${p}`)))));
      await ok(commit(uid, set(`trips/${tripId}/${kind}/${id}`, build(id, tripId)),
        del(`${G}/${kind}/${id}`)));
    }
    for (const { document } of (await ok(query(uid, `${G}/${kind}`))).filter((r) => r.document)) {
      const id = document.name.split('/').at(-1);
      await ok(commit(uid, del(`${G}/${kind}/${id}/party_details/${tripId}`)));
    }
  }
  return unlink(uid, tripId);
}

/** alex owns the group with trip a (editor eve, viewer vic); maya m; leo l. */
const A = trip('a', 'alex', { eve: 'editor', vic: 'viewer' });
const M = trip('m', 'maya', { max: 'editor' });
const L = trip('l', 'leo');
const FULL = groupDoc('alex', [A, M, L]);
const linked = (t, g = FULL) => set(`trips/${t.id}`, { ...t, ...linkFields('g', g.memberUserIds) });
const seed = (g = FULL) =>
  admin(set(G, g), set(I, invite(g)), linked(A, g), linked(M, g), linked(L, g));
const dissolve = () => commit('alex', del(I), patch(G, { status: 'dissolved', updatedAt: now }));

beforeEach(async () => {
  const r = await fetch(`http://${host}/emulator/v1/${root}`, { method: 'DELETE' });
  assert.equal(r.status, 200);
});

// --- Flows that must work ---

test('flow: create a standalone group, and one with a trip', async () => {
  const empty = groupDoc('alex');
  await ok(commit('alex', set(G, empty), set(I, invite(empty))));
  await admin(del(G), del(I), set('trips/a', A));
  const withTrip = groupDoc('alex', [A]);
  await ok(commit('alex', set(G, withTrip), set(I, invite(withTrip)),
    merge('trips/a', { ...A, ...linkFields('g', withTrip.memberUserIds) })));
});

test('flow: list my groups, and look an invite up by code', async () => {
  await seed();
  for (const uid of ['alex', 'maya', 'vic']) {
    const rows = await ok(query(uid, 'trip_groups', where.mine(uid)));
    assert.equal(rows.filter((r) => r.document).length, 1);
  }
  await ok(get('maya', G));
  await ok(get(null, I));
  // A deleted group reads as missing, which is how clients notice it is gone.
  assert.equal((await get('maya', 'trip_groups/deleted')).status, 404);
  await denied(query('newcomer', 'trip_groups', where.mine('maya')));
  await denied(query('newcomer', 'trip_groups'));
});

test('flow: join with an existing trip, or one created in the same commit', async () => {
  const g = groupDoc('alex', [A]);
  await admin(set(G, g), set(I, invite(g)), linked(A, g), set('trips/m', M));
  await ok(commit('maya', ...joinWrites(M)));
  await ok(commit('leo', ...joinWrites(L, { partyCount: 2 })));
  assert.deepEqual(Object.keys((await read(G)).partyTrips).sort(), ['a', 'l', 'm']);
});

test('flow: join an empty group, and one from before owner and status', async () => {
  const { ownerUserId, status, ...g } = groupDoc('alex');
  const { status: _, ...oldInvite } = invite(g);
  await admin(set(G, g), set(I, oldInvite), set('trips/m', M));
  await ok(commit('maya', ...joinWrites(M, { partyCount: 0 })));
  await ok(get('max', G));
});

test('flow: a member links a second trip without touching the invite', async () => {
  await seed();
  const second = trip('m2', 'maya');
  await admin(set('trips/m2', second));
  await ok(commit('maya', joinWrites(second)[0]));
});

test('flow: a traveller in two parties stays in the group when one leaves', async () => {
  const both = trip('m', 'maya', { leo: 'editor' });
  const g = groupDoc('alex', [A, both, L]);
  await admin(set(G, g), set(I, invite(g)), linked(A, g), linked(both, g), linked(L, g));
  await ok(unlink('maya', 'm'));
  assert.deepEqual((await read(G)).memberUserIds.sort(), ['alex', 'eve', 'leo', 'vic']);
});

test('flow: the owner links a trip to their empty group', async () => {
  const g = groupDoc('alex');
  await admin(set(G, g), set(I, invite(g)), set('trips/a', A));
  await ok(commit('alex', ...linkWrites(g, A)));
});

test('flow: an editor links and unlinks a trip they do not own', async () => {
  const g = groupDoc('alex', [A]);
  await admin(set(G, g), set(I, invite(g)), linked(A, g), set('trips/m', M));
  await ok(commit('max', ...linkWrites(g, M)));
  await ok(unlink('max', 'm'));
  assert.equal((await read('trips/m')).groupId, undefined);
});

test('flow: a member leaves; the owner leaves last and keeps the group', async () => {
  await seed();
  await ok(unlink('maya', 'm'));
  await ok(unlink('leo', 'l'));
  await ok(unlink('alex', 'a'));
  const g = await read(G);
  assert.deepEqual([g.memberUserIds, g.partyTrips], [['alex'], {}]);
});

test('flow: party settings and traveller sync, with full-document merges', async () => {
  await seed();
  const next = structuredClone(FULL);
  next.partyTrips.m.displayName = 'Maya & Max';
  await ok(commit('maya', merge(G, next), merge(I, invite(next)),
    patch('trips/m', { groupPartyName: 'Maya & Max', updatedAt: now })));
  next.partyTrips.m.memberIds = ['maya', 'max', 'mia'];
  next.memberUserIds = [...next.memberUserIds, 'mia'];
  await ok(commit('maya', merge(G, next), merge(I, invite(next))));
  next.partyTrips.m.memberIds = ['maya'];
  next.memberUserIds = next.memberUserIds.filter((u) => !['max', 'mia'].includes(u));
  await ok(commit('maya', merge(G, next), merge(I, invite(next))));
});

test('flow: the owner edits details, transfers, then has no owner rights', async () => {
  await seed();
  await ok(commit('alex', patch(G, { title: 'Porto', destination: 'Porto', updatedAt: now }),
    set(I, { ...invite(FULL), title: 'Porto' })));
  await ok(commit('alex', patch(G, { ownerUserId: 'maya', memberUserIds: FULL.memberUserIds, updatedAt: now })));
  await denied(commit('alex', patch(G, { title: 'Mine again' })));
  await denied(commit('alex', patch(G, { ownerUserId: 'alex' })));
  await ok(commit('maya', patch(G, { title: 'Maya edits' })));
  await ok(unlink('alex', 'a'));
});

test('flow: transfer drops a previous owner who has no linked trip', async () => {
  const g = groupDoc('alex', [M]);
  await admin(set(G, g), set(I, invite(g)), linked(M, g));
  await ok(commit('alex', patch(G, { ownerUserId: 'maya', memberUserIds: M.memberIds, updatedAt: now })));
});

test('flow: group documents from before owner and status still work', async () => {
  const { ownerUserId, status, ...old } = FULL;
  const { status: _, ...oldInvite } = invite(FULL);
  const reset = () => admin(set(G, old), set(I, oldInvite), linked(A), linked(M), linked(L));
  await reset();
  // The released app writes neither field; the new one fills in both.
  await ok(commit('maya', merge(G, old), merge(I, oldInvite)));
  await ok(commit('maya', merge(G, FULL), merge(I, invite(FULL))));
  await reset();
  await denied(commit('maya', merge(G, { ...FULL, ownerUserId: 'maya' })));
  await denied(dissolveAs('maya'));
  await ok(dissolve());
});
const dissolveAs = (uid) => commit(uid, patch(G, { status: 'dissolved', updatedAt: now }));

test('flow: the owner deletes an empty group and its invite', async () => {
  const g = groupDoc('alex');
  await admin(set(G, g), set(I, invite(g)));
  await denied(commit('maya', del(G)));
  await ok(commit('alex', del(I), del(G)));
});

for (const kind of Object.keys(items)) {
  const item = items[kind]('i1', 'm', asGroupItem('m'));
  const path = `${G}/${kind}/i1`;

  test(`flow: ${kind}: upgrade, opt out, transfer, overlays, downgrade`, async () => {
    await seed();
    await admin(set(`trips/m/${kind}/i1`, items[kind]('i1', 'm')));
    await ok(commit('maya', set(path, item), del(`trips/m/${kind}/i1`)));
    await ok(query('leo', `${G}/${kind}`));
    await ok(commit('leo', { transform: { document: name(path), fieldTransforms: [
      { fieldPath: 'excludedTripIds', appendMissingElements: { values: [enc('l')] } }] },
      currentDocument: { exists: true } }));
    await ok(commit('leo', set(`${path}/party_details/l`, details(kind, 'i1', 'l'))));
    await denied(get('maya', `${path}/party_details/l`));
    await denied(commit('leo', patch(path, { notes: 'not my item' })));
    await denied(commit('leo', del(path)));
    await ok(commit('maya', patch(path, { tripId: 'a', ownerTripId: 'a', ownerPartyName: 'A' })));
    await ok(commit('alex', patch(path, { tripId: 'm', ownerTripId: 'm', ownerPartyName: 'M' })));
    await ok(commit('maya', set(`trips/m/${kind}/i1`, items[kind]('i1', 'm')), del(path)));
  });

  test(`flow: ${kind}: dissolve, then every party cleans up`, async () => {
    await seed();
    await admin(set(path, item),
      ...['a', 'm', 'l'].map((t) => set(`${path}/party_details/${t}`, details(kind, 'i1', t))));
    await ok(dissolve());
    await ok(cleanup('alex', 'a'));
    await ok(cleanup('max', 'm'));
    assert.equal(await read(path), null);
    assert.equal(await read(`${path}/party_details/l`), null);
    assert.ok(await read(`trips/m/${kind}/i1`));
    await ok(cleanup('leo', 'l'));
    await ok(commit('alex', del(G)));
  });
}

test('flow: the owner removes a party whose trip was deleted', async () => {
  await seed();
  await admin(del('trips/l'));
  await ok(dissolve());
  await ok(unlink('alex', 'l'));
});

test('flow: 50 parties: the last-listed one can change, leave and clean up', async () => {
  const trips = Array.from({ length: 50 }, (_, i) =>
    trip(`t${String(i).padStart(2, '0')}`, `u${i}`));
  const g = groupDoc('u0', trips);
  await admin(set(G, g), set(I, invite(g)), ...trips.map((t) => linked(t, g)),
    set(`${G}/stays/i1`, stay('i1', 't49', asGroupItem('t49'))));
  const next = structuredClone(g);
  next.partyTrips.t49.displayName = 'Last';
  await ok(commit('u49', merge(G, next), merge(I, invite(next))));
  next.partyTrips.t49.memberIds = ['u49', 'guest'];
  next.memberUserIds = [...next.memberUserIds, 'guest'];
  await ok(commit('u49', merge(G, next), merge(I, invite(next))));
  next.partyTrips.t49.memberIds = ['u49'];
  next.memberUserIds = next.memberUserIds.filter((u) => u !== 'guest');
  await ok(commit('u49', merge(G, next), merge(I, invite(next))));
  await ok(commit('u0', del(I), patch(G, { status: 'dissolved', updatedAt: now })));
  await ok(cleanup('u49', 't49'));
});

for (const kind of Object.keys(items)) {
  test(`flow: ${kind}: deleting the item removes everyone's overlays first`, async () => {
    await seed();
    const path = `${G}/${kind}/i1`;
    const overlay = (t) => `${path}/party_details/${t}`;
    await admin(set(path, items[kind]('i1', 'm', asGroupItem('m'))),
      ...['a', 'l'].map((t) => set(overlay(t), details(kind, 'i1', t))));
    await ok(get('max', path));
    for (const t of ['a', 'm', 'l']) await ok(commit('max', del(overlay(t))));
    await ok(commit('max', del(path)));
    for (const p of [path, overlay('a'), overlay('l')]) assert.equal(await read(p), null);
  });
}

/**
 * `uid` joins trip `t` by its code, as joinTripWithCode does: blind, because only
 * members can read a trip. The second write joins the group the trip is in.
 */
function joinTripWrites(uid, t, { role = 'editor', code = t.inviteCode, extra = [] } = {}) {
  const union = (fieldPath) =>
    ({ fieldPath, appendMissingElements: { values: [enc(uid)] } });
  return [
    { ...update(`trips/${t.id}`, [[['members', uid], role], [['joinCode'], `${code.toUpperCase()}:${uid}`],
      [['updatedAt'], later], [['lastModifiedAt'], later], [['lastModifiedSource'], 'ui'], ...extra]),
      updateTransforms: [union('memberIds')] },
    { ...patch(G, { updatedAt: now }),
      updateTransforms: [union(`${q('partyTrips')}.${q(t.id)}.${q('memberIds')}`), union('memberUserIds')] },
  ];
}

for (const role of ['editor', 'viewer']) {
  test(`flow: join a trip that is already in a group, as ${role}`, async () => {
    await seed();
    await admin(patch('trips/m', { defaultInviteRole: role }));
    await ok(commit('mia', ...joinTripWrites('mia', M, { role })));
    const g = await read(G);
    assert.ok(g.partyTrips.m.memberIds.includes('mia') && g.memberUserIds.includes('mia'));
    await ok(query('mia', `${G}/stays`));
    await ok(query('mia', 'trip_groups', where.mine('mia')));
  });
}

for (const role of ['editor', 'viewer']) {
  test(`flow: a ${role} left out of the group before the fix gets in by using the code again`, async () => {
    await seed();
    const stuck = { ...M, members: { ...M.members, mia: role }, memberIds: [...M.memberIds, 'mia'] };
    await admin(linked(stuck));
    // Already in the trip, so the app sends only the group update.
    await ok(commit('mia', joinTripWrites('mia', stuck)[1]));
    assert.ok((await read(G)).memberUserIds.includes('mia'));
  });
}

test('flow: a member of another party joins a grouped trip', async () => {
  await seed();
  // Already in the group, so the app sends only the trip update.
  await ok(commit('leo', joinTripWrites('leo', M)[0]));
});

test('flow: 50 parties: join the last-listed trip of a legacy group', async () => {
  const trips = Array.from({ length: 50 }, (_, i) =>
    trip(`t${String(i).padStart(2, '0')}`, `u${i}`));
  const { ownerUserId, status, ...g } = groupDoc('u0', trips);
  await admin(set(G, g), set(I, invite({ ...g })), ...trips.map((t) => linked(t, g)));
  await ok(commit('mia', ...joinTripWrites('mia', trips[49])));
});

// --- Attachment metadata, next to `attachments` ---

const attachmentMeta = (count) => Object.fromEntries(Array.from({ length: count }, (_, i) =>
  [i.toString(16).padStart(64, '0'), { category: 'ticket', isPinned: true, mimeType: 'application/pdf' }]));
const metaTargets = [
  ['trip', 'trips/m', { ...M, ...linkFields('g', FULL.memberUserIds) }],
  ...Object.keys(items).flatMap((kind) => [
    [`trip ${kind}`, `trips/m/${kind}/i1`, items[kind]('i1', 'm')],
    [`group ${kind}`, `${G}/${kind}/i1`, items[kind]('i1', 'm', asGroupItem('m'))],
    [`${kind} party_details`, `${G}/${kind}/i1/party_details/m`, details(kind, 'i1', 'm')],
  ]),
];

for (const [label, path, doc] of metaTargets) {
  test(`attachmentMeta: ${label}: optional, bounded, and only for its editors`, async () => {
    await seed();
    const [, kind] = path.match(/^trip_groups\/g\/(\w+)\/i1\/party_details/) ?? [];
    if (kind) await admin(set(`${G}/${kind}/i1`, items[kind]('i1', 'm', asGroupItem('m'))));
    if (label === 'trip') await admin(del(path));
    const withMeta = (value) => ({ ...doc, attachmentMeta: value });
    await ok(commit('maya', set(path, withMeta(attachmentMeta(2)))));
    await ok(commit('max', merge(path, withMeta(attachmentMeta(500)))));
    await denied(commit('maya', set(path, withMeta(attachmentMeta(501)))));
    for (const wrong of ['x', ['x'], 1, true]) {
      await denied(commit('maya', patch(path, { attachmentMeta: wrong })));
    }
    // Another party, a viewer of another party's trip, and an outsider.
    for (const uid of ['leo', 'vic', 'mallory']) {
      await denied(commit(uid, patch(path, { attachmentMeta: attachmentMeta(1) })));
    }
    await admin(patch('trips/m', { members: { ...M.members, val: 'viewer' }, memberIds: [...M.memberIds, 'val'] }));
    await denied(commit('val', patch(path, { attachmentMeta: attachmentMeta(1) })));
    await ok(commit('maya', set(path, { ...doc, ...(label === 'trip' && {
      members: { ...M.members, val: 'viewer' }, memberIds: [...M.memberIds, 'val'] }) })));
  });
}

/** Every optional field at once: rules may evaluate only 1000 expressions. */
test('flow: items with every field filled in can be added, moved and edited in a group', async () => {
  await seed();
  const common = { ownerPartyName: 'Party', participantTripIds: ['m'], excludedTripIds: ['l'], promotedAt: now,
    lastModifiedAt: now, lastModifiedSource: 'mcp', notes: 'n', attachmentMeta: attachmentMeta(500) };
  const full = {
    activities: { ...common, endTime: '11:00', location: 'x', locations: ['x'], confirmationRef: 'x', ticketUrl: 'x',
      cost: 3, stayId: 'x', flightId: 'x', mealType: 'x', fromLocation: 'x', toLocation: 'x', fromStayId: 'x',
      toStayId: 'x', transportDirection: 'from_airport' },
    flights: { ...common, terminal: '1', gate: '1', seat: '1', bookingRef: '1' },
    stays: { ...common, address: 'x', checkInTime: '1', checkOutTime: '1', confirmationCode: 'x', overnightFlight: { a: 1 } },
  };
  for (const kind of Object.keys(items)) {
    const own = items[kind]('i1', 'm', full[kind]);
    const shared = { ...own, ...asGroupItem('m') };
    const path = `${G}/${kind}/i1`;
    await ok(commit('max', set(`trips/m/${kind}/i1`, own)));
    await ok(commit('max', set(`trips/m/${kind}/i1`, { ...own, notes: 'edited' })));
    await ok(commit('max', set(path, shared), del(`trips/m/${kind}/i1`)));
    await ok(commit('leo', set(path, { ...shared, excludedTripIds: [] })));
    await ok(commit('max', set(path, { ...shared, tripId: 'a', ownerTripId: 'a' })));
  }
});

test('flow: link a trip with 100 members and every field filled in', async () => {
  const crowd = Object.fromEntries(Array.from({ length: 98 }, (_, i) => [`p${i}`, 'viewer']));
  const big = { ...trip('x', 'xena', { xed: 'editor', ...crowd }), coverImageUrl: 'https://x.y', startLocation: 'x',
    endLocation: 'x', notes: 'x', attachmentMeta: attachmentMeta(500) };
  for (const uid of ['xena', 'xed']) {
    await seed();
    await admin(set('trips/x', big));
    await ok(commit(uid, ...joinWrites(big, { partyCount: 3 })));
  }
});

test('attachmentMeta: joining a trip keeps it, and cannot change it', async () => {
  await seed();
  const withMeta = { ...M, attachmentMeta: attachmentMeta(2) };
  await admin(linked(withMeta));
  await denied(commit('mia', ...joinTripWrites('mia', M, { extra: [[['attachmentMeta'], attachmentMeta(3)]] })));
  await ok(commit('mia', ...joinTripWrites('mia', M)));
  assert.deepEqual((await read('trips/m')).attachmentMeta, withMeta.attachmentMeta);
});

test('attachmentMeta: private party_details stay private', async () => {
  await seed();
  const path = `${G}/stays/i1/party_details/m`;
  const meta = { attachmentMeta: attachmentMeta(1) };
  await admin(set(`${G}/stays/i1`, stay('i1', 'm', { ...asGroupItem('m'), ...meta })),
    set(path, { ...details('stays', 'i1', 'm'), ...meta }));
  await ok(get('leo', `${G}/stays/i1`));
  await denied(get('mallory', `${G}/stays/i1`));
  await ok(get('max', path));
  await denied(get('leo', path));
});

// --- Trip invites, joining by code, and new codes ---

const codeOf = (t) => t.inviteCode.trim().toUpperCase();
const tripInvite = (t, extra = {}) =>
  ({ inviteCode: codeOf(t), tripId: t.id, defaultInviteRole: t.defaultInviteRole, updatedAt: now, ...extra });
const TI = (t) => `trip_invites/${codeOf(t)}`;

test('trips: only members can read one, by ID or by query', async () => {
  await seed();
  await admin(set('trips/solo', trip('solo', 'sam', { sue: 'viewer' })));
  for (const uid of ['sam', 'sue']) {
    await ok(get(uid, 'trips/solo'));
    const rows = await ok(query(uid, 'trips', ['memberIds', 'ARRAY_CONTAINS', uid]));
    assert.equal(rows.filter((r) => r.document).length, 1);
  }
  await ok(query('sam', 'trips', ['ownerId', 'EQUAL', 'sam']));
  // The trip has its invite code and links to files. The group says the rest.
  for (const uid of ['leo', 'alex', 'eve']) await denied(get(uid, 'trips/m'));
  await admin(set('trips/m/stays/shared', stay('shared', 'm')),
    set('trips/m/stays/private', stay('private', 'm', { isVisibleToGroup: false })));
  await ok(get('leo', 'trips/m/stays/shared'));
  await denied(get('leo', 'trips/m/stays/private'));
  assert.equal((await get('mallory', 'trips/none')).status, 404);
  for (const uid of ['mallory', 'maya', null]) {
    await denied(get(uid, 'trips/solo'));
    await denied(query(uid, 'trips', null, 1));
    await denied(query(uid, 'trips', ['inviteCode', 'EQUAL', 'TRP-solo'], 1));
    await denied(query(uid, 'trips', ['memberIds', 'ARRAY_CONTAINS', 'sam'], 1));
  }
});

test('trip invites: only the owner writes one, and it must match the trip', async () => {
  const s = trip('s', 'sam', { eddy: 'editor' });
  const x = trip('x', 'mallory');
  await ok(commit('sam', set('trips/s', s), set(TI(s), tripInvite(s))));
  await ok(commit('sam', set(TI(s), tripInvite(s, { updatedAt: later }))));
  await admin(set('trips/x', x));
  for (const uid of ['mallory', 'eddy', 'sam']) {
    await ok(get(uid, TI(s)));
    await denied(query(uid, 'trip_invites', null, 1));
    await denied(query(uid, 'trip_invites', ['tripId', 'EQUAL', 's'], 1));
  }
  await denied(get(null, TI(s)));
  for (const uid of ['mallory', 'eddy', null]) {
    await denied(commit(uid, set(TI(s), tripInvite(s, { updatedAt: later }))));
    await denied(commit(uid, del(TI(s))));
  }
  // Taking the code over for one's own trip, also when that trip has the same code.
  await denied(commit('mallory', set(TI(s), tripInvite(s, { tripId: 'x' }))));
  await denied(commit('mallory', patch('trips/x', { inviteCode: s.inviteCode }),
    set(TI(s), tripInvite(s, { tripId: 'x' }))));
  for (const bad of [{ defaultInviteRole: 'viewer' }, { defaultInviteRole: 'owner' }, { inviteCode: 'TRP-s' },
    { evil: 1 }, { updatedAt: 5 }, { tripId: 'none' }]) {
    await denied(commit('sam', set(TI(s), tripInvite(s, bad))));
  }
  await denied(commit('sam', set('trip_invites/TRP-OTHER', tripInvite(s, { inviteCode: 'TRP-OTHER' }))));
  await denied(commit('sam', set('trip_invites/TRP-s', tripInvite(s, { inviteCode: 'TRP-s' }))));
  // The default role changes together with the trip.
  await ok(commit('sam', patch('trips/s', { defaultInviteRole: 'viewer' }),
    set(TI(s), tripInvite(s, { defaultInviteRole: 'viewer' }))));
  await ok(commit('sam', del(TI(s)), del('trips/s')));
});

test('trips: an editor gives and takes no access through memberIds', async () => {
  await seed();
  const ids = (memberIds) => commit('eve', patch('trips/a', { memberIds, title: 'New', updatedAt: now }));
  await denied(ids(['alex', 'eve', 'vic', 'mallory']));
  await denied(ids(['alex', 'eve']));
  await denied(ids(['eve', 'vic', 'alex', 'leo']));
  await denied(commit('eve', update('trips/a', [[['memberIds'], undefined]])));
  // Older apps write the list anew with every change, in the order of members.
  await ok(ids(['vic', 'alex', 'eve']));
  await ok(commit('eve', patch('trips/a', { title: 'Newer', updatedAt: now })));
  // Trips from before memberIds, or with someone missing, can be repaired.
  await admin(update('trips/a', [[['memberIds'], undefined]]));
  await ok(commit('eve', patch('trips/a', { title: 'Newest', updatedAt: now })));
  await ok(ids(['alex', 'eve', 'vic']));
  await denied(get('mallory', 'trips/a'));
});

test('flow: an editor keeps what the group knows about the trip up to date', async () => {
  await seed();
  const about = { tripTitle: 'New', tripStartDate: now, tripEndDate: now, tripOwnerId: 'maya' };
  const write = (uid, tripId) => commit(uid, update(G,
    [[['partyTrips', tripId], { ...FULL.partyTrips[tripId], ...about }], [['updatedAt'], now]]));
  await ok(write('max', 'm'));
  await ok(get('leo', G));
  about.tripTitle = 'Changed';
  await denied(write('leo', 'm'));
  await denied(write('vic', 'a'));
  await denied(write('mallory', 'm'));
});

test('flow: an editor leaves the trip and the group in one commit', async () => {
  await seed();
  await ok(commit('max',
    patch('trips/m', { members: { maya: 'owner' }, memberIds: ['maya'], updatedAt: now }),
    { ...update(G, [[['partyTrips', 'm'], { ...FULL.partyTrips.m, memberIds: ['maya'], tripOwnerId: 'maya' }], [['updatedAt'], now]]),
      updateTransforms: [{ fieldPath: 'memberUserIds', removeAllFromArray: { values: [enc('max')] } }] }));
  await denied(get('max', G));
  await denied(get('max', 'trips/m'));
});

test('join by code: needs the code, and adds only the joiner', async () => {
  const s = trip('s', 'sam');
  await admin(set('trips/s', s));
  const join = (uid, options) => commit(uid, joinTripWrites(uid, s, options)[0]);
  const without = (field) => {
    const w = joinTripWrites('mallory', s)[0];
    w.updateMask.fieldPaths = w.updateMask.fieldPaths.filter((p) => p !== q(field));
    delete w.update.fields[field];
    return commit('mallory', w);
  };
  await denied(without('joinCode'));
  await ok(join('joe'));
  // Joe's code stays on the trip, but is no use to someone who does not have it.
  await denied(without('joinCode'));
  for (const joinCode of ['TRP-S', 'TRP-S:joe', 'TRP-X:mallory', ':mallory', 'trp-s:mallory']) {
    await denied(join('mallory', { extra: [[['joinCode'], joinCode]] }));
  }
  await denied(join('mallory', { role: 'viewer' }));
  await denied(join('mallory', { role: 'owner' }));
  for (const extra of [[['title'], 'x'], [['notes'], 'x'], [['attachments'], ['x']], [['members', 'eve'], 'editor'],
    [['members', 'joe'], undefined], [['members', 'sam'], 'viewer'], [['ownerId'], 'mallory'], [['inviteCode'], 'TRP-MINE'],
    [['groupId'], 'g'], [['groupMemberUserIds'], ['mallory']], [['defaultInviteRole'], 'viewer']]) {
    await denied(join('mallory', { extra: [extra] }));
  }
  const ids = joinTripWrites('mallory', s)[0];
  ids.updateTransforms[0].appendMissingElements.values.push(enc('eve'));
  await denied(commit('mallory', ids));
  // A member cannot use it to change their own role.
  await admin(patch('trips/s', { defaultInviteRole: 'viewer', members: { sam: 'owner', joe: 'viewer' } }));
  await admin(patch('trips/s', { defaultInviteRole: 'editor' }));
  await denied(join('joe'));
  await ok(join('mia'));
  const { members, memberIds } = await read('trips/s');
  assert.deepEqual([members, memberIds], [{ sam: 'owner', joe: 'viewer', mia: 'editor' }, ['sam', 'joe', 'mia']]);
  await ok(get('mia', 'trips/s'));
});

test('join by code: then the group of the trip, in a second commit', async () => {
  await seed();
  await admin(set(TI(M), tripInvite(M)));
  const [joinTrip, joinGroup] = joinTripWrites('mia', M);
  await ok(get('mia', TI(M)));
  await denied(commit('mia', joinGroup));
  await ok(commit('mia', joinTrip));
  await ok(commit('mia', joinGroup));
  await ok(get('mia', G));
});

test('trip code: after a new one, the old one no longer lets anyone join', async () => {
  const s = trip('s', 'sam', { eddy: 'editor' });
  const next = { ...s, inviteCode: 'TRP-NEW1' };
  await admin(set('trips/s', s), set(TI(s), tripInvite(s)));
  const rotate = (uid) => commit(uid, patch('trips/s', { inviteCode: next.inviteCode, updatedAt: later }),
    del(TI(s)), set(TI(next), tripInvite(next)));
  await denied(rotate('eddy'));
  await denied(rotate('mallory'));
  await ok(rotate('sam'));
  assert.equal((await get('mia', TI(s))).status, 404);
  await denied(commit('mia', joinTripWrites('mia', s)[0]));
  await denied(commit('sam', set(TI(s), tripInvite(s))));
  await ok(commit('mia', joinTripWrites('mia', next)[0]));
});

test('group code: the owner replaces it together with the invite', async () => {
  await seed();
  const next = { ...FULL, inviteCode: 'GRP-NEW1' };
  const N = 'group_invites/GRP-NEW1';
  const rotate = (uid, { change = {}, oldInvite = del(I), newInvite = set(N, invite(next)) } = {}) =>
    commit(uid, ...[patch(G, { inviteCode: 'GRP-NEW1', updatedAt: later, ...change }), oldInvite, newInvite].filter(Boolean));
  for (const uid of ['maya', 'eve', 'mallory']) await denied(rotate(uid));
  await denied(rotate('alex', { oldInvite: null }));
  await denied(rotate('alex', { newInvite: null }));
  await denied(rotate('alex', { newInvite: set(N, { ...invite(next), groupId: 'other' }) }));
  await denied(rotate('alex', { newInvite: set(N, { ...invite(next), inviteCode: 'GRP-G001' }) }));
  for (const change of [{ title: 'x' }, { ownerUserId: 'maya' }, { status: 'dissolved' },
    { memberUserIds: [...FULL.memberUserIds, 'x'] }, { inviteCode: 'grp-new1' }]) {
    await denied(rotate('alex', { change }));
  }
  // Nor with the code of another group.
  const other = { ...groupDoc('olga'), id: 'other', inviteCode: 'GRP-NEW1' };
  await admin(set('trip_groups/other', other), set(N, invite(other)));
  await denied(rotate('alex'));
  await denied(rotate('alex', { newInvite: null }));
  await admin(del('trip_groups/other'), del(N));
  await ok(rotate('alex'));
  const t = trip('n', 'nora');
  await admin(set('trips/n', t));
  const [joinGroup, useOld, linkTrip] = joinWrites(t, { partyCount: 3 });
  await denied(commit('nora', joinGroup, useOld, linkTrip));
  await denied(commit('nora', joinGroup, linkTrip));
  await denied(commit('nora', joinGroup, set(I, invite(FULL)), linkTrip));
  await ok(commit('nora', joinGroup, patch(N, { partyCount: 4, updatedAt: later }), linkTrip));
});

for (const stored of ['trp-low1', ' TRP-low1 ']) {
  test(`trip code stored as "${stored}": publish, join, replace and delete`, async () => {
    const s = trip('s', 'sam', { eddy: 'editor' });
    s.inviteCode = stored;
    const next = { ...s, inviteCode: 'TRIP-7K9XM4QP' };
    await admin(set('trips/s', s));
    // publishTripInvite: alone, for an existing trip, and again.
    await denied(commit('eddy', set('trip_invites/TRP-LOW1', tripInvite(s))));
    await ok(commit('sam', set('trip_invites/TRP-LOW1', tripInvite(s))));
    await ok(commit('sam', set('trip_invites/TRP-LOW1', tripInvite(s, { updatedAt: later }))));
    // A role change: refused until the trip has it, then accepted.
    const viewer = set('trip_invites/TRP-LOW1', tripInvite(s, { defaultInviteRole: 'viewer' }));
    await denied(commit('sam', viewer));
    await ok(commit('sam', patch('trips/s', { defaultInviteRole: 'viewer', updatedAt: later })));
    // Until the invite follows, people who join are refused instead of made editors.
    await denied(commit('mia', joinTripWrites('mia', s, { code: 'TRP-LOW1', role: 'editor' })[0]));
    await ok(commit('sam', viewer));
    await ok(commit('mia', joinTripWrites('mia', s, { code: 'TRP-LOW1', role: 'viewer' })[0]));
    // resetTripInviteCode
    await ok(commit('sam', patch('trips/s', { inviteCode: next.inviteCode, updatedAt: later }),
      del('trip_invites/TRP-LOW1'), set(TI(next), tripInvite(next, { defaultInviteRole: 'viewer' }))));
    await denied(commit('joe', joinTripWrites('joe', s, { code: 'TRP-LOW1', role: 'viewer' })[0]));
    // deleteTrip: first the invite, then the trip.
    await denied(commit('mia', del(TI(next))));
    await ok(commit('sam', del(TI(next))));
    await ok(commit('sam', del('trips/s')));
  });
}

test('trip code shared by two trips: the invite belongs to the first', async () => {
  const s = trip('s', 'sam');
  const x = { ...trip('x', 'xena'), inviteCode: s.inviteCode };
  const next = { ...x, inviteCode: 'TRIP-7K9XM4QP' };
  await admin(set('trips/s', s), set('trips/x', x), set(TI(s), tripInvite(s)));
  const replace = [patch('trips/x', { inviteCode: next.inviteCode, updatedAt: later }), set(TI(next), tripInvite(next))];
  await denied(commit('xena', set(TI(x), tripInvite(x))));
  // Deleting the other trip's invite fails the batch; without that it works.
  await denied(commit('xena', ...replace, del(TI(x))));
  await ok(commit('xena', ...replace));
  assert.equal((await read(TI(s))).tripId, 's');
});

test('trip code: replacing one whose invite is already gone', async () => {
  const s = trip('s', 'sam');
  const next = { ...s, inviteCode: 'TRIP-7K9XM4QP' };
  await admin(set('trips/s', s));
  await ok(commit('sam', patch('trips/s', { inviteCode: next.inviteCode }), del(TI(s)), set(TI(next), tripInvite(next))));
});

test('group code: replacing one whose invite is missing, or is of another group', async () => {
  const next = { ...FULL, inviteCode: 'GRP-7K9XM4QP' };
  const write = [patch(G, { inviteCode: next.inviteCode, updatedAt: later }), set('group_invites/GRP-7K9XM4QP', invite(next))];
  await seed({ ...FULL, inviteCode: 'GRP-G001' });
  await admin(del(I));
  await ok(commit('alex', ...write, del(I)));
  await admin(del('group_invites/GRP-7K9XM4QP'), set(G, FULL),
    set('trip_groups/other', { ...groupDoc('olga'), id: 'other' }), set(I, { ...invite(FULL), groupId: 'other' }));
  await denied(commit('alex', ...write, del(I)));
  await ok(commit('alex', ...write));
});

test('group code: the owner of a 50-party legacy group can replace it', async () => {
  const trips = Array.from({ length: 50 }, (_, i) => trip(`t${i}`, `u${i}`));
  const { ownerUserId, status, ...g } = groupDoc('u0', trips);
  await admin(set(G, g), set(I, invite(g)));
  await ok(commit('u0', patch(G, { inviteCode: 'GRP-NEW1' }), del(I),
    set('group_invites/GRP-NEW1', invite({ ...g, inviteCode: 'GRP-NEW1' }))));
});

test('attack: a member who is in no party cannot be removed in two steps', async () => {
  const g = groupDoc('alex', [M, L]);
  g.memberUserIds.push('solo');
  await admin(set(G, g), set(I, invite(g)), linked(M, g), linked(L, g), set('trips/s', trip('s', 'solo', { sue: 'editor' })));
  const claim = (uid, ids) => commit(uid, update(G, [[['partyTrips', 'm', 'memberIds'], [...M.memberIds, ...ids]]]));
  await denied(claim('maya', ['solo']));
  await denied(claim('maya', ['leo', 'solo']));
  const second = { ...party(trip('m2', 'maya')), memberIds: ['maya', 'solo'] };
  await admin(set('trips/m2', trip('m2', 'maya')));
  await denied(commit('maya', update(G, [[['partyTrips', 'm2'], second]])));
  // The group owner has no party here, but can never be dropped; leo is in one.
  await ok(claim('maya', ['alex', 'leo']));
  // Solo can still link a trip of their own.
  await ok(commit('solo', joinWrites(trip('s', 'solo', { sue: 'editor' }))[0]));
});

// --- Photo albums: private on a trip, or shared on the group ---

const album = (tripId, uid, extra = {}) => ({
  id: 'p1', title: 'Lisbon photos', provider: 'google_photos', webUrl: 'https://photos.example/a',
  ownerTripId: tripId, ownerUserId: uid, isPrimary: false, isSharedWithGroup: false,
  createdAt: now, updatedAt: now, ...extra,
});
const sharedAlbum = (tripId, uid, extra = {}) => album(tripId, uid, { isSharedWithGroup: true, ...extra });
const TP = 'trips/m/photo_albums/p1';
const GP = `${G}/photo_albums/p1`;

test('albums: a trip album is private to its trip', async () => {
  await seed();
  const val = { ...M, members: { ...M.members, val: 'viewer' }, memberIds: [...M.memberIds, 'val'] };
  await admin(linked(val));
  const mine = album('m', 'max', { externalAlbumId: 'x', ownerPartyName: 'Party', provider: 'lightroom' });
  // leo and alex are peers in the group, val is a viewer, mallory a stranger.
  for (const uid of ['leo', 'alex', 'val', 'mallory', null]) await denied(commit(uid, set(TP, album('m', uid ?? 'x'))));
  await ok(commit('max', set(TP, mine)));
  for (const uid of ['maya', 'max', 'val']) {
    await ok(get(uid, TP));
    await ok(query(uid, 'trips/m/photo_albums'));
  }
  for (const uid of ['leo', 'alex', 'mallory', null]) {
    await denied(get(uid, TP));
    await denied(query(uid, 'trips/m/photo_albums'));
  }
  for (const uid of ['leo', 'alex', 'val', 'mallory']) {
    await denied(commit(uid, patch(TP, { title: 'Pwned' })));
    await denied(commit(uid, del(TP)));
  }
  await ok(commit('maya', patch(TP, { title: 'Ours', isPrimary: true, updatedAt: later })));
  await denied(commit('maya', patch(TP, { ownerUserId: 'maya' })));
  await denied(commit('maya', patch(TP, { ownerTripId: 'a' })));
  await denied(commit('maya', patch(TP, { isSharedWithGroup: true })));
  await ok(commit('maya', del(TP)));
});

for (const [label, path, doc] of [['trip', TP, album('m', 'maya')], ['group', GP, sharedAlbum('m', 'maya')]]) {
  test(`albums: ${label}: only valid documents`, async () => {
    await seed();
    const bad = [
      { webUrl: 'javascript:alert(1)' }, { webUrl: 'http://photos.example/a' }, { webUrl: 'https://' },
      { webUrl: ' https://x.y' }, { webUrl: 'javascript:alert(1)//\nhttps://x.y' }, { webUrl: 'https://x.y\njavascript:x' },
      { webUrl: `https://${'x'.repeat(2000)}` }, { webUrl: null }, { webUrl: ['https://x.y'] },
      { evil: 1 }, { capabilities: 'link_only' }, { id: 'p2' }, { title: '' }, { title: 'x'.repeat(201) },
      { provider: 'flickr' }, { externalAlbumId: 'x'.repeat(501) }, { externalAlbumId: 5 },
      { ownerPartyName: 'x'.repeat(201) }, { ownerUserId: '' }, { isPrimary: 'yes' },
      { isSharedWithGroup: !doc.isSharedWithGroup }, { createdAt: 5 }, { updatedAt: null },
    ];
    for (const change of bad) await denied(commit('maya', set(path, { ...doc, ...change })));
    for (const key of Object.keys(doc)) {
      const { [key]: _, ...rest } = doc;
      await denied(commit('maya', set(path, rest)));
    }
    for (const provider of ['lightroom', 'onedrive', 'google_drive', 'google_photos', 'amazon_photos', 'icloud', 'other']) {
      await ok(commit('maya', set(path, { ...doc, provider, externalAlbumId: null })));
    }
    for (const change of bad) await denied(commit('maya', merge(path, { ...doc, ...change })));
  });
}

test('albums: a group album is edited by its party, and made primary by the group owner', async () => {
  await seed();
  await admin(linked({ ...M, members: { ...M.members, val: 'viewer' }, memberIds: [...M.memberIds, 'val'] }));
  for (const uid of ['leo', 'alex', 'vic', 'val', 'mallory', null]) {
    await denied(commit(uid, set(GP, sharedAlbum('m', uid ?? 'x'))));
  }
  // Not for a trip outside the group, nor in the name of another party's traveller.
  const out = trip('out', 'maya');
  await admin(set('trips/out', out));
  await denied(commit('maya', set(GP, sharedAlbum('out', 'maya'))));
  await denied(commit('maya', set(GP, sharedAlbum('m', 'leo'))));
  await ok(commit('max', set(GP, sharedAlbum('m', 'max'))));
  for (const uid of ['leo', 'vic', 'alex']) {
    await ok(get(uid, GP));
    await ok(query(uid, `${G}/photo_albums`));
  }
  for (const uid of ['mallory', null]) {
    await denied(get(uid, GP));
    await denied(query(uid, `${G}/photo_albums`));
  }
  for (const uid of ['leo', 'val', 'mallory']) {
    await denied(commit(uid, patch(GP, { isPrimary: true, updatedAt: later })));
    await denied(commit(uid, patch(GP, { title: 'Pwned' })));
    await denied(commit(uid, del(GP)));
  }
  await ok(commit('alex', patch(GP, { isPrimary: true, updatedAt: later })));
  await denied(commit('alex', patch(GP, { title: 'Pwned' })));
  await denied(commit('alex', patch(GP, { isPrimary: false, webUrl: 'https://evil.example' })));
  await ok(commit('maya', patch(GP, { title: 'Ours', webUrl: 'https://x.y/b', isPrimary: false })));
  await denied(commit('maya', patch(GP, { ownerTripId: 'l' })));
  await denied(commit('maya', patch(GP, { ownerUserId: 'maya' })));
  await ok(commit('maya', del(GP)));
});

test('albums: sharing a private album and taking it back are single commits', async () => {
  await seed();
  await admin(set(TP, album('m', 'max')));
  // maya moves what max linked, and it stays his.
  await denied(commit('leo', set(GP, sharedAlbum('m', 'max')), del(TP)));
  await ok(commit('maya', set(GP, sharedAlbum('m', 'max')), del(TP)));
  assert.equal(await read(TP), null);
  await denied(commit('leo', set(TP, album('m', 'max')), del(GP)));
  await ok(commit('maya', set(TP, album('m', 'max')), del(GP)));
  assert.equal(await read(GP), null);
  // Also when max has left the trip since.
  await admin(set(GP, sharedAlbum('m', 'gone')), del(TP));
  await ok(commit('maya', set(TP, album('m', 'gone')), del(GP)));
});

test('albums: a dissolved group takes no new albums, but they can be moved out', async () => {
  await seed();
  await admin(set(GP, sharedAlbum('m', 'max')),
    set(`${G}/photo_albums/p2`, sharedAlbum('l', 'leo', { id: 'p2' })));
  await ok(dissolve());
  await denied(commit('maya', set(`${G}/photo_albums/p3`, sharedAlbum('m', 'maya', { id: 'p3' }))));
  await ok(commit('maya', set(TP, album('m', 'max')), del(GP)));
  await ok(unlink('maya', 'm'));
  // Leo's trip is gone, so only the group owner can clean up after it.
  await admin(del('trips/l'));
  await denied(commit('leo', del(`${G}/photo_albums/p2`)));
  await ok(commit('alex', del(`${G}/photo_albums/p2`)));
});

// --- MCP access tokens ---

test('mcp keys: the owner creates one without lastUsedAt and reads it; nobody else can', async () => {
  const path = 'mcp_api_keys/hash1';
  const key = { userId: 'maya', userEmail: 'maya@example.com', name: 'Wizard', tokenPrefix: 'trp_ab',
    createdAt: now, expiresAt: later, enabled: true };
  await denied(commit('leo', set(path, key)));
  await ok(commit('maya', set(path, key)));
  await ok(get('maya', path));
  await ok(query('maya', 'mcp_api_keys', ['userId', 'EQUAL', 'maya']));
  // The server records the first use with admin rights; a listener re-reads it.
  await admin(patch(path, { lastUsedAt: later }));
  assert.equal(decFields((await ok(get('maya', path))).fields).lastUsedAt, later);
  for (const uid of ['leo', null]) {
    await denied(get(uid, path));
    await denied(query(uid, 'mcp_api_keys', ['userId', 'EQUAL', 'maya']));
    await denied(commit(uid, patch(path, { enabled: false })));
    await denied(commit(uid, del(path)));
  }
  await denied(commit('maya', patch(path, { userId: 'leo' })));
  // An ended key cannot come back
  await ok(commit('maya', patch(path, { enabled: false })));
  await denied(commit('maya', patch(path, { enabled: true })));
  await ok(commit('maya', del(path)));
});

test('assistants: the user sees and ends their own; only the server makes or changes them', async () => {
  const path = 'mcp_connections/c1';
  const connection = { userId: 'maya', name: 'Claude', website: 'claude.ai', enabled: true,
    rights: ['trips.read'], createdAt: now, expiresAt: later };
  await denied(commit('maya', set(path, connection)));
  await admin(set(path, connection));
  await ok(get('maya', path));
  await ok(query('maya', 'mcp_connections', ['userId', 'EQUAL', 'maya']));
  await denied(commit('maya', patch(path, { rights: ['trips.read', 'trips.write'] })));
  for (const uid of ['leo', null]) {
    await denied(get(uid, path));
    await denied(query(uid, 'mcp_connections', ['userId', 'EQUAL', 'maya']));
    await denied(commit(uid, del(path)));
  }
  await ok(commit('maya', del(path)));

  // Codes are for the server alone, also for the user they are about
  await admin(set('mcp_codes/x', { userId: 'maya' }));
  await denied(get('maya', 'mcp_codes/x'));
  await denied(query('maya', 'mcp_codes', ['userId', 'EQUAL', 'maya']));
  await denied(commit('maya', set('mcp_codes/y', { userId: 'maya' })));
});

// --- Attacks that must fail ---

test('attack: joining a grouped trip gives no other rights', async () => {
  await seed();
  const [joinTrip, joinGroup] = joinTripWrites('mia', M);
  // In the group without being in the trip, or through a trip they did not join.
  await denied(commit('mia', joinGroup));
  await denied(commit('mia', joinTrip, joinTripWrites('mia', L)[1]));
  const withParty = (change, members = [...FULL.memberUserIds, 'mia'], extra = []) =>
    commit('mia', joinTrip, update(G, [
      [['partyTrips', 'm'], { ...FULL.partyTrips.m, memberIds: [...M.memberIds, 'mia'], ...change }],
      [['memberUserIds'], members], ...extra]));
  await denied(withParty({ displayName: 'Pwned' }));
  await denied(withParty({ memberIds: [...M.memberIds, 'mia', 'mallory'] }));
  await denied(withParty({ memberIds: ['maya', 'mia'] }));
  await denied(withParty({}, [...FULL.memberUserIds, 'mia', 'mallory']));
  await denied(withParty({}, [...FULL.memberUserIds.filter((u) => u !== 'leo'), 'mia']));
  await denied(withParty({}, undefined, [[['title'], 'Pwned']]));
  await denied(withParty({}, undefined, [[['ownerUserId'], 'mia']]));
  await denied(withParty({}, undefined, [[['status'], 'dissolved']]));
  await denied(withParty({}, undefined, [[['partyTrips', 'l'], undefined]]));
  // The same shape with nothing extra is allowed, so each denial above is real.
  await ok(withParty({}));
});

test('attack: joining the trip of a dissolved group does not add members', async () => {
  await seed();
  await ok(dissolve());
  const [joinTrip, joinGroup] = joinTripWrites('mia', M);
  await denied(commit('mia', joinTrip, joinGroup));
  await ok(commit('mia', joinTrip));
});

test('attack: a member cannot act as the owner', async () => {
  await seed();
  await denied(dissolveAs('maya'));
  await denied(commit('maya', del(G)));
  await denied(commit('maya', del(I)));
  await denied(commit('maya', patch(G, { title: 'Hijacked' })));
  await denied(commit('maya', patch(G, { ownerUserId: 'maya' })));
  await denied(commit('maya', patch(G, { createdByUserId: 'maya' })));
});

test('attack: a member cannot touch another party or inject members', async () => {
  await seed();
  await denied(unlink('maya', 'l'));
  await denied(commit('maya', update(G, [[['partyTrips', 'l', 'displayName'], 'Pwned']])));
  await denied(commit('maya', patch(G, { memberUserIds: [...FULL.memberUserIds, 'mallory'] })));
  await denied(commit('maya', patch(G, { memberUserIds: FULL.memberUserIds.filter((u) => u !== 'alex') })));
  await denied(commit('maya', patch(G, { memberUserIds: FULL.memberUserIds.filter((u) => u !== 'leo') })));
});

test('attack: a viewer cannot unlink or change their trip\'s party', async () => {
  await seed();
  await denied(unlink('vic', 'a'));
  await denied(commit('vic', update(G, [[['partyTrips', 'a', 'displayName'], 'Pwned']])));
});

test('attack: an outsider cannot join without a trip, or with someone else\'s', async () => {
  await seed();
  const members = [...FULL.memberUserIds, 'mallory'];
  await denied(commit('mallory', patch(G, { memberUserIds: members })));
  await admin(set('trips/x', trip('x', 'victim')));
  const stolen = { ...party(trip('x', 'victim')), memberIds: ['mallory'] };
  await denied(commit('mallory', update(G, [[['partyTrips', 'x'], stolen], [['memberUserIds'], members]])));
  await denied(commit('mallory', update(G, [[['partyTrips', 'ghost'], { ...stolen, tripId: 'ghost' }],
    [['memberUserIds'], members]])));
});

test('attack: a joiner cannot also change the group or another party', async () => {
  const g = groupDoc('alex', [A, L]);
  await admin(set(G, g), set(I, invite(g)), linked(A, g), linked(L, g), set('trips/m', M));
  const join = (extra = []) => commit('maya', ...joinWrites(M, { partyCount: 2, extra }));
  await denied(join([[['title'], 'Hijacked']]));
  await denied(join([[['ownerUserId'], 'maya']]));
  await denied(join([[['partyTrips', 'l'], undefined]]));
  await ok(join());
});

test('attack: nobody joins by group ID without the invite code', async () => {
  const g = groupDoc('alex', [A, L]);
  const other = { ...groupDoc('maya'), id: 'other', inviteCode: 'GRP-MINE' };
  await admin(set(G, g), set(I, invite(g)), linked(A, g), linked(L, g), set('trips/m', M),
    set('trip_groups/other', other), set('group_invites/GRP-MINE', invite(other)));
  const [joinGroup, useInvite, linkTrip] = joinWrites(M, { partyCount: 2 });
  await denied(commit('maya', joinGroup));
  await denied(commit('maya', joinGroup, linkTrip));
  // Another group's code proves nothing about this one.
  await denied(commit('maya', joinGroup, linkTrip,
    patch('group_invites/GRP-MINE', { partyCount: 1, updatedAt: later })));
  await denied(commit('maya', joinGroup, linkTrip,
    set('group_invites/GRP-FAKE', { ...invite(g), inviteCode: 'GRP-FAKE' })));
  // The invite alone must not be writable by outsiders either.
  await denied(commit('maya', useInvite));
  // A group whose invite is missing cannot be joined.
  await admin(del(I));
  await denied(commit('maya', joinGroup, linkTrip));
  await admin(set(I, invite(g)));
  await ok(commit('maya', joinGroup, useInvite, linkTrip));
});

test('attack: only members can read a group, by ID or by query', async () => {
  await seed();
  await denied(get('mallory', G));
  await denied(query('mallory', 'trip_groups', ['inviteCode', 'EQUAL', 'GRP-G001'], 1));
  await denied(query('mallory', 'trip_groups', null, 1));
  await denied(query('mallory', 'trip_groups', ['title', 'EQUAL', FULL.title], 1));
  // Max is in Maya's party, so leaving takes both of them out.
  await ok(unlink('maya', 'm'));
  await denied(get('maya', G));
  await denied(get('max', G));
  await denied(query('maya', `${G}/stays`));
  await ok(get('leo', G));
});

test('attack: a member cannot remove another party\'s user in two steps', async () => {
  await seed();
  const { memberIds } = FULL.partyTrips.m;
  const without = (uid) => FULL.memberUserIds.filter((u) => u !== uid);
  const claim = (uid) => update(G, [[['partyTrips', 'm', 'memberIds'], [...memberIds, uid]]]);
  const drop = (uid) => update(G, [[['partyTrips', 'm', 'memberIds'], memberIds],
    [['memberUserIds'], without(uid)]]);
  for (const uid of ['leo', 'eve', 'alex']) {
    // Claiming may be allowed: a traveller can really be in two parties.
    await commit('maya', claim(uid));
    await denied(commit('maya', drop(uid)));
    await denied(commit('maya', patch(G, { memberUserIds: without(uid) })));
    // Nor by leaving with them.
    await denied(commit('maya', update(G, [[['partyTrips', 'm'], undefined],
      [['memberUserIds'], without(uid).filter((u) => !memberIds.includes(u))]])));
    await admin(set(G, FULL));
  }
  // Their own travellers can still be removed.
  await ok(commit('maya', update(G, [[['partyTrips', 'm', 'memberIds'], ['maya']],
    [['memberUserIds'], without('max')]])));
});

test('attack: nobody joins, revives or adds items to a dissolved group', async () => {
  await seed();
  await ok(dissolve());
  const x = trip('x', 'mallory');
  await admin(set('trips/x', x));
  await denied(commit('mallory', ...linkWrites(FULL, x)));
  await denied(commit('mallory', linkWrites(FULL, x)[0]));
  await denied(commit('alex', linkWrites(FULL, trip('x', 'alex'))[0]));
  await denied(commit('alex', patch(G, { status: 'active' })));
  await denied(commit('maya', patch(G, { status: 'active' })));
  await denied(commit('alex', set(I, invite(FULL))));
  await denied(commit('maya', set(`${G}/stays/new`, stay('new', 'm', asGroupItem('m')))));
});

test('attack: the owner cannot hand over to a stranger or drop themselves', async () => {
  await seed();
  await denied(commit('alex', patch(G, { ownerUserId: 'stranger', memberUserIds: [...FULL.memberUserIds, 'stranger'] })));
  await denied(commit('alex', patch(G, { memberUserIds: FULL.memberUserIds.filter((u) => u !== 'alex') })));
  await denied(commit('alex', patch(G, { inviteCode: 'GRP-OTHR' })));
});

test('attack: no group in another name, born dissolved, or without its owner', async () => {
  await denied(commit('mallory', set(G, groupDoc('alex'))));
  await denied(commit('mallory', set(G, { ...groupDoc('mallory'), ownerUserId: 'alex' })));
  await denied(commit('alex', set(G, groupDoc('alex', [], { status: 'dissolved' }))));
  await denied(commit('alex', set(G, groupDoc('alex', [], { memberUserIds: [] }))));
});

test('attack: outsiders cannot read or delete group items and overlays', async () => {
  await seed();
  const path = `${G}/stays/i1`;
  await admin(set(path, stay('i1', 'm', asGroupItem('m'))),
    set(`${path}/party_details/l`, details('stays', 'i1', 'l')));
  await denied(get('mallory', path));
  await denied(query('mallory', `${G}/stays`));
  await denied(commit('mallory', del(path)));
  await denied(commit('mallory', del(`${path}/party_details/l`)));
  await denied(commit('alex', del(`${path}/party_details/l`)));
  await denied(get(null, G));
});

// --- Leaving a trip, as on deleting an account ---

const leaveWrite = (t, uid) => {
  const members = { ...t.members };
  delete members[uid];
  return set(`trips/${t.id}`, {
    ...t, members, memberIds: t.memberIds.filter((id) => id !== uid), updatedAt: later,
  });
};

test('flow: a member leaves a trip, and an owner hands it over and leaves', async () => {
  await admin(set('trips/a', A));
  await ok(commit('vic', leaveWrite(A, 'vic')));
  assert.deepEqual((await read('trips/a')).memberIds, ['alex', 'eve']);

  const now2 = await read('trips/a');
  const members = { ...now2.members, eve: 'owner' };
  delete members.alex;
  await ok(commit('alex', set('trips/a', {
    ...now2, ownerId: 'eve', members, memberIds: ['eve'], updatedAt: later,
  })));
  assert.equal((await read('trips/a')).ownerId, 'eve');
});

test('attack: leaving takes out somebody else, changes more, or is the owner', async () => {
  await admin(set('trips/a', A));
  // Takes out another member
  await denied(commit('vic', leaveWrite(A, 'eve')));
  // Leaves and changes the trip too
  const out = leaveWrite(A, 'vic');
  out.update.fields.title = enc('Mine now');
  await denied(commit('vic', out));
  // Leaves members but stays in memberIds
  const half = { ...A, members: { alex: 'owner', eve: 'editor' }, updatedAt: later };
  await denied(commit('vic', set('trips/a', half)));
  // The owner leaves the trip without an owner
  await denied(commit('alex', leaveWrite(A, 'alex')));
  // Somebody outside the trip
  await denied(commit('mallory', leaveWrite(A, 'vic')));
});
