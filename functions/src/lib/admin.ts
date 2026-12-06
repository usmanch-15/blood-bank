import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';

if (getApps().length === 0) initializeApp();

export const db = getFirestore();
export const messaging = () => getMessaging();

/** All functions are deployed to this region (closest to Pakistan). */
export const REGION = 'asia-south1';
export const TIME_ZONE = 'Asia/Karachi';

export const col = {
  users: () => db.collection('users'),
  requests: () => db.collection('blood_requests'),
  request: (id: string) => db.collection('blood_requests').doc(id),
  commitment: (requestId: string, donorId: string) =>
    db.collection('blood_requests').doc(requestId).collection('commitments').doc(donorId),
  commitments: (requestId: string) => db.collection('blood_requests').doc(requestId).collection('commitments'),
  invite: (requestId: string, donorId: string) =>
    db.collection('blood_requests').doc(requestId).collection('invites').doc(donorId),
  decline: (requestId: string, uid: string) =>
    db.collection('blood_requests').doc(requestId).collection('declines').doc(uid),
  notReady: (requestId: string, donorId: string) =>
    db.collection('blood_requests').doc(requestId).collection('notReadyDonors').doc(donorId),
  events: (requestId: string) => db.collection('blood_requests').doc(requestId).collection('events'),
  details: (requestId: string) => db.collection('blood_requests').doc(requestId).collection('private').doc('details'),
  donation: (requestId: string, donorId: string) => db.collection('donations').doc(`${requestId}_${donorId}`),
  sos: (id: string) => db.collection('sosRequests').doc(id),
  sosRequests: () => db.collection('sosRequests'),
  rateLimit: (uid: string, action: string) => db.collection('rate_limits').doc(`${uid}_${action}`),
  auditLogs: () => db.collection('audit_logs'),
  notifications: () => db.collection('notifications'),
  device: (uid: string) => db.collection('devices').doc(uid),
};
