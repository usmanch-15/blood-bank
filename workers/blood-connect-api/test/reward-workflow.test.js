import test from 'node:test';
import assert from 'node:assert/strict';
import {
  redeemBlocker,
  validateRewardItem,
} from '../src/reward_policy.js';
import {
  adminUpdateRedemption,
  manageRewardItem,
  redeemReward,
} from '../src/workflows.js';

class FakeDb {
  constructor(documents = {}) {
    this.documents = new Map(Object.entries(documents));
    this.nextId = 0;
  }

  doc(path) {
    const ref = {
      path,
      id: path.split('/').at(-1),
      collection: (name) => ({
        doc: (id = `generated-${++this.nextId}`) => this.doc(`${path}/${name}/${id}`),
        get: async () => ({ docs: [] }),
      }),
      update: async (data) => {
        this.documents.set(path, { ...this.documents.get(path), ...data });
      },
    };
    ref.get = async () => this.snapshot(ref);
    return ref;
  }

  collection(name) {
    return {
      doc: (id = `generated-${++this.nextId}`) => this.doc(`${name}/${id}`),
    };
  }

  snapshot(ref) {
    const data = this.documents.get(ref.path);
    return {
      exists: data != null,
      id: ref.id,
      ref,
      data: () => data,
    };
  }

  async runTransaction(callback) {
    const writes = [];
    const tx = {
      get: async (ref) => this.snapshot(ref),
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
        this.documents.set(write.ref.path, {
          ...this.documents.get(write.ref.path),
          ...write.data,
        });
      } else {
        this.documents.delete(write.ref.path);
      }
    }
    return result;
  }
}

const catalogItem = {
  title: 'Meal voucher',
  titleUr: 'کھانے کا واؤچر',
  description: 'A meal voucher.',
  costPoints: 30,
  stock: 2,
  active: true,
};

test('reward item validation rejects invalid fields and bounds', () => {
  assert.equal(validateRewardItem({ ...catalogItem, costPoints: 0 }).includes('cost'), true);
  assert.equal(validateRewardItem({ ...catalogItem, unexpected: true }).includes('Unexpected'), true);
  assert.deepEqual(validateRewardItem(catalogItem), catalogItem);
  assert.equal(redeemBlocker({ ...catalogItem, stock: 0 }, { rewardPoints: 50 }), 'This reward is out of stock.');
  assert.equal(redeemBlocker(catalogItem, { rewardPoints: 10 }).includes('need'), true);
});

test('admins can create catalog items, while non-admin users cannot', async () => {
  const db = new FakeDb({
    'users/admin-1': { status: 'approved', role: 'admin' },
    'users/user-1': { status: 'approved', role: 'donor' },
  });
  const result = await manageRewardItem(db, { uid: 'admin-1' }, {
    action: 'create',
    item: catalogItem,
  });
  assert.equal(result.itemId, 'generated-1');
  assert.equal(db.documents.get(`reward_items/${result.itemId}`).title, catalogItem.title);
  await assert.rejects(
    manageRewardItem(db, { uid: 'user-1' }, { action: 'create', item: catalogItem }),
    { code: 'permission-denied' },
  );
});

test('redemption atomically spends points, freezes lifetime points, and reduces stock', async () => {
  const db = new FakeDb({
    'users/user-1': { status: 'approved', role: 'donor', name: 'Ali', rewardPoints: 50 },
    'reward_items/item-1': catalogItem,
  });

  const result = await redeemReward(db, { uid: 'user-1' }, { itemId: 'item-1' });
  assert.deepEqual(result, { redemptionId: 'generated-1', rewardPoints: 20 });
  assert.equal(db.documents.get('users/user-1').rewardPoints, 20);
  assert.equal(db.documents.get('users/user-1').lifetimePoints, 50);
  assert.equal(db.documents.get('reward_items/item-1').stock, 1);
  assert.deepEqual(
    {
      userId: db.documents.get('redemptions/generated-1').userId,
      title: db.documents.get('redemptions/generated-1').title,
      costPoints: db.documents.get('redemptions/generated-1').costPoints,
      status: db.documents.get('redemptions/generated-1').status,
    },
    { userId: 'user-1', title: 'Meal voucher', costPoints: 30, status: 'pending' },
  );
});

test('failed redemption leaves points and stock unchanged', async () => {
  const db = new FakeDb({
    'users/user-1': { status: 'approved', role: 'donor', rewardPoints: 10 },
    'reward_items/item-1': catalogItem,
  });

  await assert.rejects(
    redeemReward(db, { uid: 'user-1' }, { itemId: 'item-1' }),
    { code: 'failed-precondition' },
  );
  assert.equal(db.documents.get('users/user-1').rewardPoints, 10);
  assert.equal(db.documents.get('reward_items/item-1').stock, 2);
  assert.equal(db.documents.has('redemptions/generated-1'), false);
});

test('admin cancellation refunds points and restores finite stock once', async () => {
  const db = new FakeDb({
    'users/admin-1': { status: 'approved', role: 'admin' },
    'users/user-1': { status: 'approved', role: 'donor', rewardPoints: 20 },
    'reward_items/item-1': { ...catalogItem, stock: 1 },
    'redemptions/redemption-1': {
      userId: 'user-1',
      itemId: 'item-1',
      title: catalogItem.title,
      costPoints: 30,
      status: 'pending',
    },
  });

  assert.deepEqual(
    await adminUpdateRedemption(db, { uid: 'admin-1' }, {
      redemptionId: 'redemption-1',
      status: 'cancelled',
      note: 'Out of stock.',
    }),
    { status: 'cancelled', refunded: 30 },
  );
  assert.equal(db.documents.get('users/user-1').rewardPoints, 50);
  assert.equal(db.documents.get('reward_items/item-1').stock, 2);
  assert.equal(db.documents.get('redemptions/redemption-1').refunded, true);
  assert.equal(
    db.documents.get('notifications/redemption_redemption-1_cancelled').type,
    'redemption_update',
  );
  await assert.rejects(
    adminUpdateRedemption(db, { uid: 'admin-1' }, {
      redemptionId: 'redemption-1',
      status: 'fulfilled',
    }),
    { code: 'failed-precondition' },
  );
});

test('admin fulfillment preserves the spent points and inventory', async () => {
  const db = new FakeDb({
    'users/admin-1': { status: 'approved', role: 'admin' },
    'users/user-1': { status: 'approved', role: 'donor', rewardPoints: 20 },
    'reward_items/item-1': { ...catalogItem, stock: 1 },
    'redemptions/redemption-1': {
      userId: 'user-1',
      itemId: 'item-1',
      title: catalogItem.title,
      costPoints: 30,
      status: 'pending',
    },
  });

  assert.deepEqual(
    await adminUpdateRedemption(db, { uid: 'admin-1' }, {
      redemptionId: 'redemption-1',
      status: 'fulfilled',
    }),
    { status: 'fulfilled', refunded: 0 },
  );
  assert.equal(db.documents.get('users/user-1').rewardPoints, 20);
  assert.equal(db.documents.get('reward_items/item-1').stock, 1);
  assert.equal(db.documents.get('redemptions/redemption-1').status, 'fulfilled');
  assert.equal(
    db.documents.get('notifications/redemption_redemption-1_fulfilled').type,
    'redemption_update',
  );
});
