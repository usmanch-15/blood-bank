import test from 'node:test';
import assert from 'node:assert/strict';
import {
  certificateResult,
  parseCertificateCode,
} from '../src/certificate_policy.js';
import { verifyCertificate } from '../src/workflows.js';

class FakeDb {
  constructor(documents = {}) {
    this.documents = new Map(Object.entries(documents));
  }

  doc(path) {
    return {
      get: async () => {
        const data = this.documents.get(path);
        return { exists: data != null, data: () => data };
      },
    };
  }
}

test('certificate codes accept prefixed or bare safe IDs', () => {
  assert.equal(parseCertificateCode(' BLOODBANK-CERT:donation_1 '), 'donation_1');
  assert.equal(parseCertificateCode('donor-2'), 'donor-2');
  assert.equal(parseCertificateCode('BLOODBANK-CERT:../../users/admin'), null);
  assert.equal(parseCertificateCode('BLOODBANK-CERT:'), null);
  assert.equal(parseCertificateCode(123), null);
});

test('certificate results expose only non-private donation details', () => {
  assert.deepEqual(
    certificateResult({
      status: 'completed',
      bloodGroup: 'O+',
      donorName: 'Ali Khan',
      hospitalName: 'City Hospital',
      phoneNumber: '+923001234567',
      donorId: 'private-donor-id',
    }, '2026-12-01T10:00:00.000Z'),
    {
      valid: true,
      status: 'completed',
      bloodGroup: 'O+',
      donationDate: '2026-12-01T10:00:00.000Z',
      hospitalName: 'City Hospital',
      donorFirstName: 'Ali',
    },
  );
  assert.deepEqual(certificateResult(undefined), {
    valid: false,
    reason: 'not_found',
  });
  assert.equal(certificateResult({ status: 'cancelled' }).reason, 'cancelled');
  assert.equal(certificateResult({ status: 'disputed' }).reason, 'disputed');
  assert.equal(certificateResult({ status: 'accepted' }).reason, 'invalid');
});

test('verifyCertificate requires an active user and rejects malformed codes', async () => {
  const identity = { uid: 'user-1' };
  const db = new FakeDb({
    'users/user-1': { status: 'approved', role: 'donor' },
  });

  await assert.rejects(
    verifyCertificate(db, identity, { donationId: 'bad/id' }),
    { code: 'invalid-argument' },
  );
  await assert.rejects(
    verifyCertificate(db, identity, { donationId: 'donation-1', extra: true }),
    { code: 'invalid-argument' },
  );
});

test('verifyCertificate returns a safe summary for a completed donation', async () => {
  const date = Date.UTC(2026, 11, 1, 10);
  const db = new FakeDb({
    'users/user-1': { status: 'approved', role: 'receiver' },
    'donations/r1_d1': {
      status: 'completed',
      bloodGroup: 'A+',
      donorName: 'Sara Khan',
      donorId: 'd1',
      requesterId: 'r1',
      donationDate: date,
      hospitalName: 'Town Hospital',
      phoneNumber: '+923001234567',
    },
  });

  assert.deepEqual(
    await verifyCertificate(db, { uid: 'user-1' }, {
      donationId: 'BLOODBANK-CERT:r1_d1',
    }),
    {
      valid: true,
      status: 'completed',
      bloodGroup: 'A+',
      donationDate: new Date(date).toISOString(),
      hospitalName: 'Town Hospital',
      donorFirstName: 'Sara',
    },
  );
});
