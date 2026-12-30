import test from 'node:test';
import assert from 'node:assert/strict';
import { FirestoreTimestamp } from '../src/firestore_rest.js';
import {
  callTransition,
  channelFor,
  isBusyCall,
  isRingExpired,
} from '../src/call_policy.js';
import {
  createVoiceCallSession,
  expireVoiceCalls,
  getVoiceCallToken,
  updateVoiceCallSession,
} from '../src/workflows.js';

class FakeDb {
  constructor(documents = {}) {
    this.documents = new Map(Object.entries(documents));
  }

  doc(path) {
    return {
      path,
      id: path.split('/').at(-1),
      get: async () => this.snapshot(path),
      create: async (data) => {
        assert.equal(this.documents.has(path), false);
        this.documents.set(path, data);
      },
      update: async (data) => this.applyUpdate(path, data),
      delete: async () => this.documents.delete(path),
      collection: (name) => new FakeQuery(this, `${path}/${name}`),
    };
  }

  collection(path) {
    return new FakeQuery(this, path);
  }

  snapshot(path) {
    const data = this.documents.get(path);
    return {
      exists: data != null,
      id: path.split('/').at(-1),
      ref: this.doc(path),
      data: () => data,
    };
  }

  applyUpdate(path, data) {
    this.documents.set(path, { ...this.documents.get(path), ...data });
  }

  async runTransaction(callback) {
    const writes = [];
    const tx = {
      get: async (ref) => ref instanceof FakeQuery
        ? ref.get()
        : this.snapshot(ref.path),
      create: (ref, data) => writes.push({ type: 'create', ref, data }),
      update: (ref, data) => writes.push({ type: 'update', ref, data }),
      delete: (ref) => writes.push({ type: 'delete', ref }),
    };
    const result = await callback(tx);
    for (const write of writes) {
      if (write.type === 'create') {
        assert.equal(this.documents.has(write.ref.path), false);
        this.documents.set(write.ref.path, write.data);
      } else if (write.type === 'update') {
        this.applyUpdate(write.ref.path, write.data);
      } else {
        this.documents.delete(write.ref.path);
      }
    }
    return result;
  }
}

class FakeQuery {
  constructor(db, path, filters = [], limit = 0) {
    this.db = db;
    this.path = path;
    this.filters = filters;
    this.pageLimit = limit;
  }

  doc(id) {
    return this.db.doc(`${this.path}/${id}`);
  }

  where(field, operator, value) {
    return new FakeQuery(this.db, this.path, [...this.filters, { field, operator, value }], this.pageLimit);
  }

  limit(value) {
    return new FakeQuery(this.db, this.path, this.filters, value);
  }

  async get() {
    let docs = [...this.db.documents.entries()]
      .filter(([path]) => path.startsWith(`${this.path}/`) && !path.slice(this.path.length + 1).includes('/'))
      .map(([path]) => this.db.snapshot(path));
    docs = docs.filter((snapshot) => this.filters.every(({ field, operator, value }) => {
      const actual = snapshot.data()?.[field];
      if (operator === '==') return actual === value;
      if (operator === 'in') return value.includes(actual);
      if (operator === '<=') return actual?.toMillis?.() <= value.toMillis();
      return false;
    }));
    if (this.pageLimit) docs = docs.slice(0, this.pageLimit);
    return { docs, size: docs.length, empty: docs.length === 0 };
  }
}

const agora = {
  AGORA_APP_ID: 'a'.repeat(32),
  AGORA_APP_CERTIFICATE: 'b'.repeat(32),
};

const activeRequest = {
  requesterId: 'requester',
  status: 'pending',
  bloodGroup: 'O+',
  commitments: { donor: { status: 'accepted' } },
};

const activeUsers = {
  'users/requester': { status: 'approved', name: 'Requester' },
  'users/donor': { status: 'approved', name: 'Donor' },
};

test('call policy enforces role, ring deadline, and busy-state semantics', () => {
  const call = {
    callerId: 'requester',
    calleeId: 'donor',
    status: 'ringing',
    createdAt: FirestoreTimestamp.fromMillis(10_000),
    expiresAt: FirestoreTimestamp.fromMillis(55_000),
  };
  assert.equal(channelFor('a-b.c'), 'bc_abc');
  assert.equal(isRingExpired(call, 54_999), false);
  assert.equal(isRingExpired(call, 55_000), true);
  assert.equal(isBusyCall(call, 54_999), true);
  assert.equal(isBusyCall(call, 55_000), false);
  assert.deepEqual(
    callTransition(call, 'requester', 'accept', 20_000).error,
    ['permission-denied', 'Only the recipient can answer.'],
  );
  assert.equal(callTransition(call, 'donor', 'accept', 20_000).status, 'accepted');
  assert.deepEqual(
    callTransition(call, 'donor', 'accept', 55_000).error,
    ['failed-precondition', 'This call has ended.'],
  );
  assert.equal(callTransition(call, 'requester', 'end', 55_000).status, 'missed');
});

test('call creation validates the request pair and returns a server-issued token', async () => {
  const db = new FakeDb({
    ...activeUsers,
    'blood_requests/request-1': activeRequest,
  });
  const result = await createVoiceCallSession(
    db,
    agora,
    { uid: 'requester' },
    { requestId: 'request-1', calleeId: 'donor' },
  );
  const session = db.documents.get(`callSessions/${result.sessionId}`);
  assert.equal(result.status, 'ringing');
  assert.equal(result.channel, session.channel);
  assert.equal(session.participantIds.includes('requester'), true);
  assert.equal(session.participantIds.includes('donor'), true);
  assert.match(result.token, /^00/);
  assert.equal(db.documents.get(`notifications/call_incoming_${result.sessionId}`).type, 'incoming_call');

  await assert.rejects(
    createVoiceCallSession(
      db,
      agora,
      { uid: 'requester' },
      { requestId: 'request-1', calleeId: 'stranger' },
    ),
    { code: 'permission-denied' },
  );
});

test('call actions enforce participants and transition ringing calls once', async () => {
  const db = new FakeDb({
    ...activeUsers,
    'callSessions/call-1': {
      id: 'call-1',
      requestId: 'request-1',
      callerId: 'requester',
      calleeId: 'donor',
      participantIds: ['requester', 'donor'],
      channel: 'bc_call1',
      status: 'ringing',
      createdAt: FirestoreTimestamp.now(),
      expiresAt: FirestoreTimestamp.fromMillis(Date.now() + 45_000),
      acceptedAt: null,
      durationSec: 0,
    },
  });
  await assert.rejects(
    updateVoiceCallSession(db, {}, { uid: 'stranger' }, {
      sessionId: 'call-1',
      action: 'accept',
    }),
    { code: 'permission-denied' },
  );
  assert.deepEqual(
    await updateVoiceCallSession(db, {}, { uid: 'donor' }, {
      sessionId: 'call-1',
      action: 'accept',
    }),
    { status: 'accepted' },
  );
  assert.equal(db.documents.get('callSessions/call-1').status, 'accepted');
  assert.deepEqual(
    await updateVoiceCallSession(db, {}, { uid: 'requester' }, {
      sessionId: 'call-1',
      action: 'end',
    }),
    { status: 'ended' },
  );
});

test('only call participants can request a token and expired calls are swept', async () => {
  const db = new FakeDb({
    ...activeUsers,
    'callSessions/expired': {
      id: 'expired',
      requestId: 'request-1',
      callerId: 'requester',
      calleeId: 'donor',
      participantIds: ['requester', 'donor'],
      channel: 'bc_expired',
      status: 'ringing',
      createdAt: FirestoreTimestamp.fromMillis(1_000),
      expiresAt: FirestoreTimestamp.fromMillis(46_000),
      acceptedAt: null,
      durationSec: 0,
    },
  });
  await assert.rejects(
    getVoiceCallToken(db, agora, { uid: 'stranger' }, { sessionId: 'expired' }),
    { code: 'permission-denied' },
  );
  assert.deepEqual(await expireVoiceCalls(db, {}, 50_000), { missed: 1, ended: 0 });
  assert.equal(db.documents.get('callSessions/expired').status, 'missed');
  assert.equal(db.documents.get('notifications/call_missed_expired_donor').type, 'missed_call');
  assert.equal(db.documents.get('notifications/call_missed_expired_requester').type, 'missed_call');
});
