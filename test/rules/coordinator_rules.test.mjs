// Runs firestore.rules in the local emulator against the requests that
// FirestoreTripRepository makes for coordinated trips, plus attacks on them.
//
//   firebase emulators:exec --only firestore --project demo-trippy "node --test test/rules/coordinator_rules.test.mjs"
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import {
  activity, admin, api, call, commit, del, denied, details, enc, get, groupDoc, invite,
  linkFields, now, ok, party, patch, query, read, set, stay, trip, update,
} from './firestore_client.mjs';

const G = 'trip_groups/g';
const later = '2026-12-19T12:05:00.000';
const union = (path, field, uid) => ({ fieldPath: field, appendMissingElements: { values: [enc(uid)] } });
const without = (field, uid) => ({ fieldPath: field, removeAllFromArray: { values: [enc(uid)] } });
const daysAgo = (n) => new Date(Date.now() - n * 864e5);

/** Alex owns the group, Bea is co-manager. */
const people = (...ids) => Object.fromEntries(ids.map((id) => [id, { name: id, joinedAt: now }]));
const coordinated = (id, owner = 'alex', { coordinators = ['alex', 'bea'], joined = {} } = {}) => {
  const others = [...coordinators, ...Object.keys(joined)].filter((u) => u !== owner);
  return {
    ...trip(id, owner, Object.fromEntries(others.map((u) => [u, 'editor']))),
    ...linkFields('g', []), isCoordinated: true, coordinatorIds: coordinators,
    travelers: [{ id: 't1', name: 'Leo' }],
    ...(Object.keys(joined).length && { travelerUserIds: joined }),
  };
};
const group = (trips, extra = {}) => {
  const g = groupDoc('alex', trips, {
    mode: 'coordinated', coordinators: people('alex', 'bea'), ...extra });
  return { ...g, memberUserIds: [...new Set([...g.memberUserIds, ...Object.keys(g.coordinators)])] };
};
async function given(trips, extra) {
  const g = group(trips, extra);
  await admin(set(G, g), set(`group_invites/${g.inviteCode}`, invite(g)),
    ...trips.map((t) => set(`trips/${t.id}`, t)));
  return g;
}
const personal = (t, by = 'alex', extra = {}) => ({
  tripId: t.id, travelerId: 't1', travelerName: 'Leo', role: 'editor', title: t.title,
  startDate: t.startDate, endDate: t.endDate, groupId: 'g', createdBy: by,
  coordinatorNames: ['Alex', 'Bea'], ...extra,
});
const timed = (path, data) => ({ ...set(path, data),
  updateTransforms: [{ fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' }] });
const colleague = (by = 'alex') =>
  ({ groupId: 'g', title: 'Lisbon 2027', createdBy: by, coordinatorNames: ['Alex'] });
const J = 'traveler_invites/T-AAAABBBB';
const C = 'coordinator_invites/C-AAAABBBB';

const joinTrip = (uid, id, { code = 'T-AAAABBBB', role = 'editor', traveler = 't1' } = {}) => [
  { ...update(`trips/${id}`, [
    [['members', uid], role], [['travelerUserIds', uid], traveler],
    [['joinCode'], `${code}:${uid}`], [['updatedAt'], later]]),
  updateTransforms: [union('', 'memberIds', uid), without('coordinatorIds', uid)] },
  patch(`traveler_invites/${code}`, { usedBy: uid }),
];
const joinCoordinators = (uid, code = 'C-AAAABBBB') => [
  { ...update(G, [[['coordinators', uid], { name: uid, joinedAt: later }],
    [['coordinatorCode'], code], [['updatedAt'], later]]),
  updateTransforms: [union('', 'memberUserIds', uid)] },
  patch(`coordinator_invites/${code}`, { usedBy: uid }),
];
const addSelf = (uid, id) => ({
  ...update(`trips/${id}`, [[['members', uid], 'editor'], [['updatedAt'], later]]),
  updateTransforms: [union('', 'memberIds', uid), union('', 'coordinatorIds', uid)] });
const takeOut = (uid, id) => ({
  ...update(`trips/${id}`, [[['members', uid], undefined], [['travelerUserIds', uid], undefined],
    [['updatedAt'], later]]),
  updateTransforms: [without('memberIds', uid), without('coordinatorIds', uid)] });

function guest(uid, ...writes) {
  const part = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const jwt = `${part({ alg: 'none', typ: 'JWT' })}.${part({
    iss: 'https://securetoken.google.com/demo-trippy', aud: 'demo-trippy', sub: uid,
    user_id: uid, iat: 1, exp: 4102444800,
    firebase: { sign_in_provider: 'anonymous', identities: {} } })}.`;
  return fetch(`${api}:commit`, { method: 'POST', body: JSON.stringify({ writes }),
    headers: { authorization: `Bearer ${jwt}`, 'content-type': 'application/json' } })
    .then(async (r) => ({ status: r.status, text: await r.text() }));
}

beforeEach(() => call('ADMIN', api.replace('/v1/', '/emulator/v1/'), { method: 'DELETE' }));

const addTraveler = (t) => [
  set(`trips/${t.id}`, t),
  update(G, [[['partyTrips', t.id], { ...party(t), isCoordinated: true }], [['updatedAt'], later]]),
  patch('group_invites/GRP-G001', { partyCount: 1, updatedAt: later }),
  set(`${G}/private_contacts/${t.id}`, { emails: { t1: 'leo@example.test' } }),
];

test('group: an account creates a coordinated one, a guest does not', async () => {
  const g = group([], { coordinators: people('alex') });
  const own = { ...g, memberUserIds: ['alex'] };
  assert.equal((await guest('alex', set(G, own))).status, 403);
  // Nobody can be named co-manager without accepting
  await denied(commit('alex', set(G, { ...own, coordinators: people('alex', 'bea'),
    memberUserIds: ['alex', 'bea'] })));
  await ok(commit('alex', set(G, own)));
});

for (const exists of [false, true]) {
  test(`group: a coordinator starts one with ${exists ? 'a trip they have' : 'a new trip'}`, async () => {
    const own = trip('own', 'alex');
    if (exists) await admin(set('trips/own', own));
    const g = group([own], { coordinators: people('alex') });
    await ok(commit('alex', set(G, g), set(`group_invites/${g.inviteCode}`, invite(g)),
      set('trips/own', { ...own, ...linkFields('g', g.memberUserIds) })));
    assert.equal((await read('trips/own')).groupId, 'g');
  });
}

for (const uid of ['alex', 'bea']) {
  test(`travelers: ${uid} adds one, with an email that only coordinators read`, async () => {
    const kim = coordinated('kim', 'alex', { joined: { kim: 't1' } });
    await given([kim]);
    await ok(commit(uid, ...addTraveler(coordinated('leo'))));
    await ok(get('alex', `${G}/private_contacts/leo`));
    await ok(get('bea', `${G}/private_contacts/leo`));
    await denied(get('kim', `${G}/private_contacts/leo`));
    await denied(query('kim', `${G}/private_contacts`));
    await denied(get('kim', 'trips/leo'));
  });
}

test('attack: a co-manager creates trips that are not the owner\'s, or with others on them', async () => {
  await given([]);
  await denied(commit('bea', ...addTraveler(coordinated('leo', 'zoe'))));
  await denied(commit('bea', ...addTraveler(coordinated('leo', 'alex', { joined: { zoe: 't1' } }))));
  await denied(commit('bea', set('trips/leo', coordinated('leo'))));
  await denied(commit('zoe', ...addTraveler(coordinated('leo'))));
});

test('invitation: works once, for the traveler it names', async () => {
  const leo = coordinated('leo');
  await given([leo]);
  await ok(commit('bea', timed(J, personal(leo, 'bea')),
    set('trips/leo/open_invites/t1', { code: 'T-AAAABBBB', createdAt: now })));
  await ok(get('leo', J));
  await denied(query('leo', 'traveler_invites'));
  await denied(get('leo', 'trips/leo'));
  await denied(get('leo', 'trips/leo/open_invites/t1'));
  await denied(commit('leo', ...joinTrip('leo', 'leo', { traveler: 'other' })));
  await denied(commit('leo', ...joinTrip('leo', 'leo', { role: 'owner' })));
  // Neither half alone
  await denied(commit('leo', joinTrip('leo', 'leo')[0]));
  await denied(commit('leo', joinTrip('leo', 'leo')[1]));
  await ok(commit('leo', ...joinTrip('leo', 'leo'), del('trips/leo/open_invites/t1')));
  const t = await read('trips/leo');
  assert.equal(t.members.leo, 'editor');
  assert.equal(t.travelerUserIds.leo, 't1');
  await denied(commit('zoe', ...joinTrip('zoe', 'leo')));
  // Leo tells the group
  await ok(commit('leo', update(G, [
    [['partyTrips', 'leo', 'memberIds'], t.memberIds],
    [['memberUserIds'], ['alex', 'bea', 'leo']], [['updatedAt'], later]])));
});

test('invitation: two people at the same moment', async () => {
  const leo = coordinated('leo');
  await given([leo]);
  await ok(commit('alex', timed(J, personal(leo))));
  const results = await Promise.all(['leo', 'zoe', 'max'].map((u) => commit(u, ...joinTrip(u, 'leo'))));
  assert.equal(results.filter((r) => r.status === 200).length, 1);
  const t = await read('trips/leo');
  assert.equal(t.memberIds.length, 3);
});

test('invitation: expired, canceled, or by somebody who may not invite any more', async () => {
  const leo = coordinated('leo');
  await given([leo]);
  await admin(set(J, { ...personal(leo), createdAt: daysAgo(31) }));
  await denied(commit('leo', ...joinTrip('leo', 'leo')));
  await admin(set(J, { ...personal(leo, 'cleo'), createdAt: daysAgo(1) }));
  await denied(commit('leo', ...joinTrip('leo', 'leo')));
  await admin(set(J, { ...personal(leo), createdAt: daysAgo(29) }));
  await ok(commit('bea', del(J), del('trips/leo/open_invites/t1')));
  assert.notEqual((await commit('leo', ...joinTrip('leo', 'leo'))).status, 200);
});

test('attack: invitations by travelers, in another name, or with a false date', async () => {
  const leo = coordinated('leo', 'alex', { joined: { leo: 't1' } });
  await given([leo]);
  await denied(commit('leo', timed(J, personal(leo, 'leo'))));
  await denied(commit('leo', timed(J, personal(leo, 'alex'))));
  await denied(commit('zoe', timed(J, personal(leo, 'zoe'))));
  await denied(commit('alex', set(J, { ...personal(leo), createdAt: new Date('2099-01-01') })));
  await denied(commit('leo', set('trips/leo/open_invites/t1', { code: 'T-AAAABBBB', createdAt: now })));
});

test('general code: does not work while the trip is coordinated', async () => {
  const join = { ...update('trips/leo', [[['members', 'zoe'], 'editor'],
    [['joinCode'], 'TRP-LEO:zoe'], [['updatedAt'], later]]),
  updateTransforms: [union('', 'memberIds', 'zoe')] };
  await given([coordinated('leo')]);
  await denied(commit('zoe', join));
  await admin(patch('trips/leo', { isCoordinated: undefined }));
  await ok(commit('zoe', join));
});

test('co-manager: joins by invitation, then adds themselves to coordinated trips', async () => {
  const leo = coordinated('leo', 'alex', { coordinators: ['alex'] });
  const own = { ...trip('own', 'maya'), ...linkFields('g', []) };
  await given([leo, own], { coordinators: people('alex') });
  await denied(commit('bea', addSelf('bea', 'leo')));
  await denied(commit('maya', timed(C, colleague('maya'))));
  await ok(commit('alex', timed(C, colleague())));
  assert.equal((await guest('gus', ...joinCoordinators('gus'))).status, 403);
  await denied(commit('bea', joinCoordinators('bea')[0]));
  await ok(commit('bea', ...joinCoordinators('bea')));
  await denied(commit('zoe', ...joinCoordinators('zoe')));
  await ok(commit('bea', addSelf('bea', 'leo')));
  await ok(get('bea', 'trips/leo'));
  await denied(commit('bea', addSelf('bea', 'own')));
  await denied(get('bea', 'trips/own'));
});

test('co-manager: an expired invitation, and one by a former owner', async () => {
  await given([], { coordinators: people('alex') });
  await admin(set(C, { ...colleague(), createdAt: daysAgo(15) }));
  await denied(commit('bea', ...joinCoordinators('bea')));
  await admin(set(C, { ...colleague('cleo'), createdAt: daysAgo(1) }));
  await denied(commit('bea', ...joinCoordinators('bea')));
});

test('co-manager: removed by the owner, also from a trip its traveler owns', async () => {
  const leo = coordinated('leo', 'leo', { joined: { leo: 't1' } });
  await given([leo]);
  await denied(commit('leo', update(G, [[['coordinators', 'bea'], undefined], [['memberUserIds'], ['alex', 'leo']]])));
  await ok(commit('alex', update(G, [[['coordinators', 'bea'], undefined], [['updatedAt'], later]])));
  await ok(commit('alex', takeOut('bea', 'leo')));
  await denied(get('bea', 'trips/leo'));
  await denied(commit('bea', addSelf('bea', 'leo')));
  // Never the traveler who owns it
  await denied(commit('alex', takeOut('leo', 'leo')));
});

test('co-manager: cannot appoint, remove, hand over or delete', async () => {
  const leo = coordinated('leo');
  await given([leo]);
  await denied(commit('bea', timed(C, colleague('bea'))));
  await denied(commit('bea', update(G, [[['coordinators', 'zoe'], { name: 'Z', joinedAt: now }],
    [['memberUserIds'], ['alex', 'bea', 'zoe']]])));
  await denied(commit('bea', patch(G, { ownerUserId: 'bea' })));
  await denied(commit('bea', patch(G, { title: 'Mine' })));
  await denied(commit('bea', del(G)));
  await denied(commit('bea', del('trips/leo')));
  await denied(commit('bea', patch('trips/leo', { ownerId: 'bea' })));
  await denied(commit('bea', takeOut('alex', 'leo')));
});

test('co-manager: steps down', async () => {
  const leo = coordinated('leo');
  await given([leo]);
  await ok(commit('bea', takeOut('bea', 'leo')));
  await denied(commit('bea', update(G, [[['coordinators', 'bea'], undefined],
    [['coordinators', 'alex'], undefined], [['memberUserIds'], ['alex']]])));
  await ok(commit('bea', update(G, [[['coordinators', 'bea'], undefined],
    [['memberUserIds'], ['alex']], [['updatedAt'], later]])));
});

test('people: a coordinator removes the wrong traveler, a traveler removes nobody', async () => {
  const leo = coordinated('leo', 'alex', { joined: { leo: 't1', zoe: 't1' } });
  await given([leo]);
  await denied(commit('leo', takeOut('zoe', 'leo')));
  await denied(commit('leo', takeOut('bea', 'leo')));
  await ok(commit('bea', takeOut('zoe', 'leo')));
  await denied(get('zoe', 'trips/leo'));
  await ok(commit('leo', takeOut('leo', 'leo')));
  await denied(get('leo', 'trips/leo'));
});

test('attack: a traveler changes who coordinates, or moves the trip', async () => {
  const leo = coordinated('leo', 'alex', { joined: { leo: 't1' } });
  await given([leo]);
  await ok(commit('leo', patch('trips/leo', { title: 'My trip' })));
  for (const change of [{ isCoordinated: undefined }, { coordinatorIds: ['alex'] },
    { travelerUserIds: { leo: 't1', zoe: 't2' } }, { groupId: 'mine' }, { groupId: undefined },
    { ownerId: 'leo' }]) {
    await denied(commit('leo', patch('trips/leo', change)));
  }
});

test('ownership: the owner makes Leo the owner, who then ends the coordination', async () => {
  const leo = coordinated('leo', 'alex', { joined: { leo: 't1' } });
  await given([leo]);
  await ok(commit('alex', update('trips/leo', [[['ownerId'], 'leo'],
    [['members', 'leo'], 'owner'], [['members', 'alex'], 'editor']])));
  await denied(commit('alex', del('trips/leo')));
  await denied(commit('alex', patch('trips/leo', { isCoordinated: undefined })));
  await ok(commit('leo', patch('trips/leo', { isCoordinated: undefined, coordinatorIds: undefined,
    members: { leo: 'owner' }, memberIds: ['leo'] })));
  await denied(get('alex', 'trips/leo'));
  await denied(commit('alex', addSelf('alex', 'leo')));
});

test('leaving the group: a coordinator can only do it by giving up their access', async () => {
  const leo = coordinated('leo', 'leo', { joined: { leo: 't1' } });
  await given([leo]);
  await denied(commit('bea', patch('trips/leo', { groupId: undefined })));
  await denied(commit('bea', patch('trips/leo', { groupId: undefined, isCoordinated: undefined,
    coordinatorIds: undefined })));
  await ok(commit('bea',
    patch('trips/leo', { groupId: undefined, isCoordinated: undefined, coordinatorIds: undefined,
      members: { leo: 'owner' }, memberIds: ['leo'] }),
    update(G, [[['partyTrips', 'leo'], undefined], [['memberUserIds'], ['alex', 'bea']],
      [['updatedAt'], later]])));
});

test('group: handed only to a co-manager', async () => {
  const leo = coordinated('leo', 'alex', { joined: { leo: 't1' } });
  await given([leo]);
  await denied(commit('alex', patch(G, { ownerUserId: 'leo', updatedAt: later })));
  await denied(commit('alex', patch(G, { mode: 'self', ownerUserId: 'leo', updatedAt: later })));
  await ok(commit('alex', patch(G, { ownerUserId: 'bea', updatedAt: later })));
});

const plan = (extra = {}) => activity('p', 'g', {
  groupId: 'g', ownedByCoordinators: true, ownerPartyName: 'Trip Coordinator', promotedAt: now, ...extra });

test('shared plans of the coordinators: theirs to change, everybody\'s to see', async () => {
  const leo = coordinated('leo', 'alex', { joined: { leo: 't1' } });
  await given([leo]);
  const P = `${G}/activities/p`;
  await denied(commit('leo', set(P, plan())));
  await denied(commit('bea', set(P, plan({ ownerTripId: 'leo' }))));
  await ok(commit('bea', set(P, plan())));
  await ok(get('leo', P));
  await denied(get('zoe', P));
  await denied(commit('leo', patch(P, { title: 'Mine' })));
  await denied(commit('leo', del(P)));
  await ok(commit('leo', patch(P, { excludedTripIds: ['leo'], lastModifiedAt: later })));
  await ok(commit('leo', set(`${P}/party_details/leo`, details('activities', 'p', 'leo'))));
  await ok(commit('alex', patch(P, { startTime: '20:00' })));
  await ok(commit('alex', del(`${P}/party_details/leo`)));
  await ok(commit('alex', del(P)));
  // A plan of the trip becomes one of the coordinators, in one step
  await admin(set('trips/leo/stays/s', stay('s', 'leo')));
  await ok(commit('alex', del('trips/leo/stays/s'), set(`${G}/stays/s`,
    stay('s', 'g', { groupId: 'g', ownedByCoordinators: true, promotedAt: now }))));
});

test('attack: a party gives its plan to the coordinators to change it later', async () => {
  const leo = coordinated('leo', 'alex', { joined: { leo: 't1' } });
  await given([leo]);
  await admin(set(`${G}/activities/p`, plan()));
  await denied(commit('leo', patch(`${G}/activities/p`,
    { ownedByCoordinators: undefined, ownerTripId: 'leo' })));
});

test('sizes: 50 trips and 10 coordinators', async () => {
  const ids = ['alex', 'bea', ...Array.from({ length: 8 }, (_, i) => `co${i}`)];
  const some = ids.slice(0, 9);
  const trips = Array.from({ length: 49 }, (_, i) =>
    coordinated(`t${i}`, 'alex', { coordinators: some, joined: { [`u${i}`]: 't1' } }));
  await given(trips, { coordinators: people(...some) });
  await ok(commit('bea', ...addTraveler(coordinated('last', 'alex', { coordinators: some }))));
  await ok(commit('alex', timed(C, colleague())));
  await ok(commit('co7', ...joinCoordinators('co7')));
  await ok(commit('co7', addSelf('co7', 't48')));
  const all = (await read('trips/t48')).memberIds;
  await ok(commit('co7', update(G, [[['partyTrips', 't48', 'memberIds'], all], [['updatedAt'], later]])));
  // An older app and a traveler still work at this size
  await ok(commit('u48', update(G, [[['partyTrips', 't48', 'displayName'], 'Leo B.'], [['updatedAt'], later]])));
  await ok(commit('co7', takeOut('co7', 't48')));
});

// The same table is tested against the app, in test/models/permission_table_test.dart.
const table = JSON.parse(readFileSync(new URL('../fixtures/permissions.json', import.meta.url)));
const tries = {
  group: {
    seeLogistics: (uid) => get(uid, 'trips/kim'),
    addTravelers: (uid) => commit(uid, ...addTraveler(coordinated('new'))),
    manageCoordinatorPlans: (uid) => commit(uid, set(`${G}/activities/p`, plan())),
    editDetails: (uid) => commit(uid, patch(G, { title: 'Porto', updatedAt: later })),
    appointCoordinators: (uid) => commit(uid, timed(C, colleague(uid))),
    transfer: (uid) => commit(uid, patch(G, { ownerUserId: 'bea', updatedAt: later })),
    delete: (uid) => commit(uid, patch(G, { status: 'dissolved', updatedAt: later })),
  },
  trip: {
    editPlans: (uid) => commit(uid, set('trips/leo/stays/s', stay('s', 'leo'))),
    invite: (uid) => commit(uid, timed(J, personal({ ...coordinated('leo') }, uid))),
    removeTraveler: (uid) => commit(uid, takeOut('max', 'leo')),
    takeOutOfGroup: (uid) => {
      // A co-manager gives up their own access with it
      const members = { alex: 'owner', leo: 'editor', max: 'editor', vic: 'viewer' };
      return commit(uid,
        patch('trips/leo', { groupId: undefined, isCoordinated: undefined, coordinatorIds: undefined,
          members, memberIds: Object.keys(members) }),
        update(G, [[['partyTrips', 'leo'], undefined], [['updatedAt'], later]]));
    },
    // Coordinated already
    allowCoordination: null,
    endCoordination: (uid) => commit(uid, patch('trips/leo', { isCoordinated: undefined,
      coordinatorIds: undefined })),
    makeTravelerOwner: (uid) => commit(uid, update('trips/leo', [[['ownerId'], 'leo'],
      [['members', 'leo'], 'owner'], [['members', 'alex'], 'editor']])),
    delete: (uid) => commit(uid, del('trips/leo')),
  },
  tripOfTraveler: {
    allowCoordination: (uid) => commit(uid, patch('trips/own', { isCoordinated: true, updatedAt: later })),
    editPlans: (uid) => commit(uid, set('trips/own/stays/s', stay('s', 'own'))),
    delete: (uid) => commit(uid, del('trips/own')),
  },
};
for (const part of Object.keys(tries)) {
  for (const [action, allowed] of Object.entries(table[part])) {
    assert.ok(action in tries[part], `${part} ${action} is not tested`);
    if (!tries[part][action]) continue;
    test(`table: ${part} ${action}`, async () => {
      for (const [role, uid] of Object.entries(table.roles)) {
        await call('ADMIN', api.replace('/v1/', '/emulator/v1/'), { method: 'DELETE' });
        const leo = coordinated('leo', 'alex', { joined: { leo: 't1', max: 't1' } });
        leo.members.vic = 'viewer';
        leo.memberIds.push('vic');
        await given([leo, coordinated('kim'), { ...trip('own', 'leo'), ...linkFields('g', []) }]);
        const { status, text } = await tries[part][action](uid);
        assert.equal(status, allowed.includes(role) ? 200 : 403, `${role}: ${text.slice(0, 300)}`);
      }
    });
  }
}

// --- Travel documents ---

const travelDoc = (id, travelerId, tripId = 'l') => ({ id, tripId, kind: 'visa', travelerId, countries: ['VN'] });
const rule = (extra = {}) => ({ country: 'VN', visa: { US: true, CA: false }, visaOfTraveler: {},
  validMonths: 6, otherDocuments: ['Entry form'], toCheck: { CA: 'a page' }, ...extra });

/** Leo owns trip l, Vic joined it as Viewer t2, Ex was co-manager once. Pat has trip p. */
async function withDocuments() {
  const l = { ...coordinated('l', 'leo', { coordinators: ['alex', 'bea', 'ex'], joined: { leo: 't1', vic: 't2' } }),
    travelers: [{ id: 't1', name: 'Leo' }, { id: 't2', name: 'Vic' }] };
  l.members.vic = 'viewer';
  const p = { ...trip('p', 'pat', { eve: 'viewer' }), ...linkFields('g', []) };
  await given([l, p]);
  for (const [id, t, at] of [['d1', 't1', 'l'], ['d2', 't2', 'l'], ['d3', 'eve', 'p'], ['d4', 'pat', 'p']]) {
    await admin(set(`trips/${at}/travel_documents/${id}`, travelDoc(id, t, at)),
      set(`travel_document_secrets/${id}`, { number: 'X1', path: 'x', refs: ['leo'] }));
  }
  await admin(set('users/leo/passports/a1', { id: 'a1', kind: 'passport' }));
}

test('travel documents: Owner, Editors, coordinators and the traveler read them', async () => {
  await withDocuments();
  for (const uid of ['leo', 'alex', 'bea']) {
    for (const id of ['d1', 'd2']) await ok(get(uid, `trips/l/travel_documents/${id}`));
    await ok(query(uid, 'trips/l/travel_documents'));
  }
  await ok(get('vic', 'trips/l/travel_documents/d2'));
  await ok(query('vic', 'trips/l/travel_documents', ['travelerId', 'EQUAL', 't2']));
  await denied(get('vic', 'trips/l/travel_documents/d1'));
  await denied(query('vic', 'trips/l/travel_documents'));
  // Without named travelers, the ID of the user is the traveler
  await ok(get('eve', 'trips/p/travel_documents/d3'));
  await ok(query('eve', 'trips/p/travel_documents', ['travelerId', 'EQUAL', 'eve']));
  await denied(get('eve', 'trips/p/travel_documents/d4'));
  await ok(query('pat', 'trips/p/travel_documents'));
  // Peers of the group, the coordinators where nobody let them, and who coordinated once
  for (const [uid, at, id] of [['pat', 'l', 'd1'], ['alex', 'p', 'd4'], ['leo', 'p', 'd4'],
    ['ex', 'l', 'd1'], ['mallory', 'l', 'd1'], [null, 'l', 'd1']]) {
    await denied(get(uid, `trips/${at}/travel_documents/${id}`));
    await denied(query(uid, `trips/${at}/travel_documents`));
  }
});

test('travel documents: nobody writes them, and secrets and accounts stay closed', async () => {
  await withDocuments();
  for (const uid of ['leo', 'alex', 'vic', 'mallory']) {
    await denied(commit(uid, set('trips/l/travel_documents/n', travelDoc('n', 't1'))));
    await denied(commit(uid, patch('trips/l/travel_documents/d2', { title: 'x' })));
    await denied(commit(uid, del('trips/l/travel_documents/d2')));
    await denied(get(uid, 'travel_document_secrets/d1'));
    await denied(query(uid, 'travel_document_secrets', ['refs', 'ARRAY_CONTAINS', uid]));
    await denied(commit(uid, set('travel_document_secrets/n', { path: 'x' })));
    await denied(commit(uid, set(`users/${uid}/passports/n`, { id: 'n' })));
    if (uid === 'leo') continue;
    await denied(get(uid, 'users/leo/passports/a1'));
    await denied(query(uid, 'users/leo/passports'));
  }
  await ok(query('leo', 'users/leo/passports'));
  await denied(commit('leo', del('users/leo/passports/a1')));
});

test('entry rules: Editors for a trip, coordinators for the group', async () => {
  await withDocuments();
  const T = 'trips/l/entry_rules/VN';
  const O = `${G}/entry_rules/VN`;
  for (const uid of ['leo', 'alex']) await ok(commit(uid, set(T, rule({ visaOfTraveler: { t1: true } }))));
  await ok(get('vic', T));
  await denied(get('pat', T));
  for (const uid of ['vic', 'pat']) await denied(commit(uid, set(T, rule())));
  for (const uid of ['alex', 'bea']) await ok(commit(uid, set(O, rule())));
  await denied(commit('alex', set(O, rule({ visaOfTraveler: { t1: true } }))));
  for (const uid of ['leo', 'pat']) {
    await ok(get(uid, O));
    await denied(commit(uid, set(O, rule())));
    await denied(commit(uid, del(O)));
  }
  await denied(get('mallory', O));
  for (const bad of [{ country: 'KH' }, { validMonths: 99 }, { validMonths: 'six' }, { visa: 'yes' },
    { otherDocuments: Array(21).fill('x') }, { more: 1 }]) {
    await denied(commit('leo', set(T, rule(bad))));
  }
  await ok(commit('leo', del(T)));
});
