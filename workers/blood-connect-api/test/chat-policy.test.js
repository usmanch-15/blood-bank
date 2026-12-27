import test from 'node:test';
import assert from 'node:assert/strict';
import { FirestoreTimestamp } from '../src/firestore_rest.js';
import { chatMessageBlocked, chatMessagePreview } from '../src/chat_policy.js';
import { sendPreAcceptMessage, startPreAcceptChat } from '../src/workflows.js';

class FakeChatDb {
  constructor(documents = {}) {
    this.documents = new Map(Object.entries(documents));
  }

  doc(path) {
    return {
      path,
      id: path.split('/').at(-1),
      get: async () => this.snapshot(path),
      set: async (data, opts) => {
        const prev = opts?.merge ? (this.documents.get(path) || {}) : {};
        this.documents.set(path, { ...prev, ...data });
      },
      create: async (data) => {
        this.documents.set(path, data);
      },
      update: async (data) => {
        this.documents.set(path, { ...(this.documents.get(path) || {}), ...data });
      },
      collection: (name) => ({
        doc: (id) => this.doc(`${path}/${name}/${id}`),
      }),
    };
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

  async runTransaction(callback) {
    const writes = [];
    const tx = {
      get: async (ref) => this.snapshot(ref.path),
      set: (ref, data, opts) => writes.push(() => ref.set(data, opts)),
      create: (ref, data) => writes.push(() => ref.create(data)),
      update: (ref, data) => writes.push(() => ref.update(data)),
    };
    const result = await callback(tx);
    for (const apply of writes) await apply();
    return result;
  }
}

function baseDocs() {
  return {
    'users/req1': { uid: 'req1', name: 'Requester', role: 'receiver', status: 'approved', isReceiver: true },
    'users/donor1': {
      uid: 'donor1',
      name: 'Donor',
      role: 'donor',
      status: 'approved',
      isDonor: true,
      isAvailable: true,
      bloodGroup: 'O+',
    },
    'users/other1': { uid: 'other1', name: 'Other', role: 'donor', status: 'approved', isDonor: true },
    'blood_requests/reqDoc1': {
      requesterId: 'req1',
      requesterName: 'Requester',
      bloodGroup: 'O+',
      hospitalName: 'City Hospital',
      status: 'pending',
      expiresAt: FirestoreTimestamp.fromMillis(Date.now() + 3600_000),
    },
  };
}

test('chat previews are trimmed and capped without assuming message data exists', () => {
  assert.equal(chatMessagePreview({ body: '  Hello  ' }), 'Hello');
  assert.equal(chatMessagePreview({ body: 'x'.repeat(200) }).length, 160);
  assert.equal(chatMessagePreview({ type: 'image' }), '');
  assert.equal(chatMessagePreview(null), '');
});

test('blocking applies to either party that has blocked the sender', () => {
  assert.equal(chatMessageBlocked({ blockedUserIds: ['donor'] }, 'donor'), true);
  assert.equal(chatMessageBlocked({ blocks: { donor: { blockedUserId: 'receiver' } } }, 'donor'), true);
  assert.equal(chatMessageBlocked({ blockedUserIds: ['donor'] }, 'receiver'), false);
  assert.equal(chatMessageBlocked({}, 'donor'), false);
});

test('startPreAcceptChat and sendPreAcceptMessage allow requester and matched donor to exchange messages', async () => {
  const db = new FakeChatDb(baseDocs());
  const started = await startPreAcceptChat(db, { uid: 'req1' }, { requestId: 'reqDoc1', donorId: 'donor1' });
  assert.equal(started.conversationId, 'reqDoc1_donor1');
  assert.equal(db.documents.get('conversations/reqDoc1_donor1').preAccept, true);

  const m1 = await sendPreAcceptMessage(db, {}, { uid: 'req1' }, { conversationId: 'reqDoc1_donor1', body: '  Are you available?  ' });
  const m2 = await sendPreAcceptMessage(db, {}, { uid: 'donor1' }, { conversationId: 'reqDoc1_donor1', body: 'Yes, I can come today.' });

  assert.equal(db.documents.get(`conversations/reqDoc1_donor1/messages/${m1.messageId}`).body, 'Are you available?');
  assert.equal(db.documents.get(`conversations/reqDoc1_donor1/messages/${m2.messageId}`).senderId, 'donor1');
  assert.equal(db.documents.get('conversations/reqDoc1_donor1').lastMessage, 'Yes, I can come today.');
});

test('sendPreAcceptMessage rejects non-participants, blocked conversations, and invalid bodies', async () => {
  const db = new FakeChatDb(baseDocs());
  await startPreAcceptChat(db, { uid: 'req1' }, { requestId: 'reqDoc1', donorId: 'donor1' });

  await assert.rejects(
    () => sendPreAcceptMessage(db, {}, { uid: 'other1' }, { conversationId: 'reqDoc1_donor1', body: 'Hello' }),
    (err) => err.code === 'permission-denied',
  );
  await assert.rejects(
    () => sendPreAcceptMessage(db, {}, { uid: 'req1' }, { conversationId: 'reqDoc1_donor1', body: '   ' }),
    (err) => err.code === 'invalid-argument',
  );

  db.documents.get('conversations/reqDoc1_donor1').blockedUserIds = ['req1'];
  await assert.rejects(
    () => sendPreAcceptMessage(db, {}, { uid: 'req1' }, { conversationId: 'reqDoc1_donor1', body: 'Blocked' }),
    (err) => err.code === 'permission-denied',
  );
});

test('sendPreAcceptMessage rejects messages when the underlying request is closed', async () => {
  const db = new FakeChatDb(baseDocs());
  await startPreAcceptChat(db, { uid: 'req1' }, { requestId: 'reqDoc1', donorId: 'donor1' });
  db.documents.get('blood_requests/reqDoc1').status = 'cancelled';

  await assert.rejects(
    () => sendPreAcceptMessage(db, {}, { uid: 'req1' }, { conversationId: 'reqDoc1_donor1', body: 'Too late' }),
    (err) => err.code === 'failed-precondition',
  );
});
