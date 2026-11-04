const SESSION_TTL_SECONDS = 3600;

function utf8(value) {
  return new TextEncoder().encode(value);
}

function concatBytes(...arrays) {
  const length = arrays.reduce((sum, array) => sum + array.length, 0);
  const result = new Uint8Array(length);
  let offset = 0;
  for (const array of arrays) {
    result.set(array, offset);
    offset += array.length;
  }
  return result;
}

function uint16(value) {
  const bytes = new Uint8Array(2);
  new DataView(bytes.buffer).setUint16(0, value, true);
  return bytes;
}

function uint32(value) {
  const bytes = new Uint8Array(4);
  new DataView(bytes.buffer).setUint32(0, value >>> 0, true);
  return bytes;
}

function packedBytes(bytes) {
  if (bytes.length > 0xffff) throw new Error('Agora token field is too long.');
  return concatBytes(uint16(bytes.length), bytes);
}

function crc32(bytes) {
  let crc = 0xffffffff;
  for (const byte of bytes) {
    crc ^= byte;
    for (let bit = 0; bit < 8; bit++) {
      crc = (crc >>> 1) ^ ((crc & 1) ? 0xedb88320 : 0);
    }
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function base64(bytes) {
  let binary = '';
  for (let offset = 0; offset < bytes.length; offset += 0x8000) {
    binary += String.fromCharCode(...bytes.subarray(offset, offset + 0x8000));
  }
  return btoa(binary);
}

function numericUid(account) {
  let hash = 2166136261;
  for (const character of account) {
    hash = Math.imul(hash ^ character.charCodeAt(0), 16777619);
  }
  return (hash >>> 0) || 1;
}

export async function buildAgoraRtcToken(env, channel, account) {
  const appId = env.AGORA_APP_ID;
  const certificate = env.AGORA_APP_CERTIFICATE;
  if (typeof appId !== 'string' || !/^[a-f\d]{32}$/i.test(appId)
      || typeof certificate !== 'string' || !/^[a-f\d]{32}$/i.test(certificate)) {
    const error = new Error('Agora voice calling is not configured.');
    error.code = 'failed-precondition';
    error.publicStatus = true;
    error.status = 412;
    throw error;
  }
  if (typeof channel !== 'string' || !channel || utf8(channel).length >= 64) {
    throw new Error('Agora channel is invalid.');
  }

  const uid = numericUid(account);
  const uidText = String(uid);
  const nowSeconds = Math.floor(Date.now() / 1000);
  const privilegeExpiresAt = nowSeconds + SESSION_TTL_SECONDS;
  const saltBytes = crypto.getRandomValues(new Uint8Array(4));
  const salt = new DataView(saltBytes.buffer).getUint32(0, true);
  const message = concatBytes(
    uint32(salt),
    uint32(nowSeconds + 24 * 60 * 60),
    uint16(4),
    uint16(1),
    uint32(privilegeExpiresAt),
    uint16(2),
    uint32(privilegeExpiresAt),
    uint16(3),
    uint32(privilegeExpiresAt),
    uint16(4),
    uint32(privilegeExpiresAt),
  );
  const signingInput = concatBytes(
    utf8(appId),
    utf8(channel),
    utf8(uidText),
    message,
  );
  const key = await crypto.subtle.importKey(
    'raw',
    utf8(certificate),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const signature = new Uint8Array(
    await crypto.subtle.sign('HMAC', key, signingInput),
  );
  const content = concatBytes(
    packedBytes(signature),
    uint32(crc32(utf8(channel))),
    uint32(crc32(utf8(uidText))),
    packedBytes(message),
  );
  return {
    token: `006${appId}${base64(content)}`,
    appId,
    uid,
  };
}
