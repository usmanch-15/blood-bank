export function chatMessagePreview(message) {
  return typeof message?.body === 'string' ? message.body.trim().slice(0, 160) : '';
}

export function chatMessageBlocked(conversation, senderId) {
  return (conversation?.blockedUserIds || []).includes(senderId)
    || Object.hasOwn(conversation?.blocks || {}, senderId);
}
