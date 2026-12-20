// Runs firestore.rules in the local emulator against the requests that
// FirestoreTripRepository makes for Group Trips, plus attacks on them.
//
//   firebase emulators:exec --only firestore --project demo-trippy "node --test test/rules/"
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

test('flow: list my groups, and look one up by code', async () => {
  await seed();
  for (const uid of ['alex', 'maya', 'vic']) {
    const rows = await ok(query(uid, 'trip_groups', where.mine(uid)));
    assert.equal(rows.filter((r) => r.document).length, 1);
  }
  await ok(query('newcomer', 'trip_groups', ['inviteCode', 'EQUAL', 'GRP-G001'], 1));
  await ok(get(null, I));
  await denied(query('newcomer', 'trip_groups', where.mine('maya')));
  await denied(query('newcomer', 'trip_groups'));
});

test('flow: join with an existing trip, or one created in the same commit', async () => {
  const g = groupDoc('alex', [A]);
  await admin(set(G, g), set(I, invite(g)), linked(A, g), set('trips/m', M));
  await ok(commit('maya', ...linkWrites(g, M)));
  await ok(commit('leo', ...linkWrites(groupDoc('alex', [A, M]), L)));
  assert.deepEqual(Object.keys((await read(G)).partyTrips).sort(), ['a', 'l', 'm']);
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

/** `uid` joins trip `t` by its code, as joinTripWithCode does. */
function joinTripWrites(uid, t, { role = 'editor', g = FULL } = {}) {
  const union = (fieldPath) =>
    ({ fieldPath, appendMissingElements: { values: [enc(uid)] } });
  const joined = { ...t, ...linkFields('g', g.memberUserIds), defaultInviteRole: role,
    members: { ...t.members, [uid]: role }, memberIds: [...new Set([...t.memberIds, uid])] };
  return [
    merge(`trips/${t.id}`, { ...joined, lastModifiedAt: now, lastModifiedSource: 'ui' }),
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
  await ok(commit('mia', ...joinTripWrites('mia', trips[49], { g })));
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
  const join = [[['partyTrips', 'm'], party(M)], [['memberUserIds'], [...g.memberUserIds, ...M.memberIds]]];
  await denied(commit('maya', update(G, [...join, [['title'], 'Hijacked']])));
  await denied(commit('maya', update(G, [...join, [['ownerUserId'], 'maya']])));
  await denied(commit('maya', update(G, [...join, [['partyTrips', 'l'], undefined]])));
  await ok(commit('maya', update(G, join)));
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

// --- Known gaps: the behaviour we want, not yet what happens ---

test('gap: a party that left can no longer read the group', { todo: true }, async () => {
  await seed();
  await ok(unlink('maya', 'm'));
  await denied(get('maya', G));
});

test('gap: a member cannot remove another user in two steps', { todo: true }, async () => {
  await seed();
  const { memberIds } = FULL.partyTrips.m;
  await commit('maya', update(G, [[['partyTrips', 'm', 'memberIds'], [...memberIds, 'leo']]]));
  await denied(commit('maya', update(G, [[['partyTrips', 'm', 'memberIds'], memberIds],
    [['memberUserIds'], FULL.memberUserIds.filter((u) => u !== 'leo')]])));
});
