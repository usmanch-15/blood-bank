import test from 'node:test';
import assert from 'node:assert/strict';
import { liveStopReason, travelTransition } from '../src/travel_policy.js';
import { updateTravelStatus } from '../src/workflows.js';

class FakeReference {
  constructor(db, path) {
    this.db = db;
    this.path = path;
    this.id = path.split('/').at(-1);
  }

  collection(name) {
    return new FakeCollection(this.db, `${this.path}/${name}`);
  }

  async get() {
    return this.db.snapshot(this);
  }
}

class FakeCollection {
  constructor(db, path) {
    this.db = db;
    this.path = path;
  }

  doc(id = `generated-${++this.db.nextId}`) {
    return new FakeReference(this.db, `${this.path}/${id}`);
  }
}

class FakeDb {
  constructor(documents = {}) {
    this.documents = new Map(Object.entries(documents));
    this.nextId = 0;
  }

  doc(path) {
    return new FakeReference(this, path);
  }

  collection(path) {
    return new FakeCollection(this, path);
  }

  snapshot(ref) {
    const data = this.documents.get(ref.path);
    return { exists: data != null, data: () => data, ref, id: ref.id };
  }

  async runTransaction(callback) {
    return callback({
      client: this,
      get: async (ref) => this.snapshot(ref),
      create: (ref, data) => this.documents.set(ref.path, data),
      set: (ref, data) => this.documents.set(ref.path, data),
      update: (ref, updates) => {
        const current = this.documents.get(ref.path) || {};
        this.documents.set(ref.path, { ...current, ...updates });
      },
    });
  }
}

const request = {
  requesterId: 'receiver-1',
  requesterName: 'Requester',
  hospitalName: 'City Hospital',
  status: 'accepted',
  quantity: 1,
  commitments: {
    'donor-1': { status: 'agreed', name: 'Donor', travelStatus: 'none' },
  },
};

test('travel transitions allow going on the way once and then arriving', () => {
  assert.equal(travelTransition(undefined, 'on_the_way'), 'ok');
  assert.equal(travelTransition('none', 'on_the_way'), 'ok');
  assert.equal(travelTransition('on_the_way', 'on_the_way'), 'noop');
  assert.equal(travelTransition('on_the_way', 'arrived'), 'ok');
  assert.equal(travelTransition('arrived', 'on_the_way'), 'invalid');
});

test('live sharing stops whenever request or donor assignment becomes inactive', () => {
  assert.equal(liveStopReason('agreed', 'on_the_way', 'accepted'), null);
  assert.equal(liveStopReason('agreed', 'arrived', 'accepted'), 'arrived');
  assert.equal(liveStopReason('withdrawn', 'on_the_way', 'accepted'), 'commitment_withdrawn');
  assert.equal(liveStopReason('agreed', 'on_the_way', 'fulfilled'), 'request_closed');
});

test('updateTravelStatus records transitions and deactivates location on arrival', async () => {
  const db = new FakeDb({
    'users/donor-1': {
      status: 'approved',
      role: 'donor',
      isDonor: true,
      name: 'Donor',
    },
    'blood_requests/request-1': request,
    'live_locations/request-1_donor-1': {
      requestId: 'request-1',
      donorId: 'donor-1',
      active: true,
    },
  });
  const identity = { uid: 'donor-1' };

  assert.deepEqual(
    await updateTravelStatus(
      db,
      identity,
      { requestId: 'request-1', status: 'on_the_way' },
    ),
    { travelStatus: 'on_the_way', changed: true },
  );
  assert.equal(
    db.documents.get('blood_requests/request-1').commitments['donor-1'].travelStatus,
    'on_the_way',
  );
  assert.deepEqual(
    await updateTravelStatus(
      db,
      identity,
      { requestId: 'request-1', status: 'arrived' },
    ),
    { travelStatus: 'arrived', changed: true },
  );
  assert.equal(
    db.documents.get('live_locations/request-1_donor-1').active,
    false,
  );
  assert.equal(
    db.documents.get('live_locations/request-1_donor-1').stoppedReason,
    'arrived',
  );
});

test('updateTravelStatus rejects accounts that are not donors', async () => {
  const db = new FakeDb({
    'users/user-1': { status: 'approved', isDonor: false },
  });

  await assert.rejects(
    updateTravelStatus(
      db,
      { uid: 'user-1' },
      { requestId: 'request-1', status: 'on_the_way' },
    ),
    (error) => error.code === 'permission-denied',
  );
});
