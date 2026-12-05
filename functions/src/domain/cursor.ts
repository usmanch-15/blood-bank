/** Offset-encoded page cursors ("o:<n>" in base64url). */
export function encodeCursor(offset: number): string {
  return Buffer.from(`o:${offset}`, 'utf8').toString('base64url');
}

/** Returns the offset, or null if the cursor is malformed. */
export function decodeCursor(cursor: string): number | null {
  const s = Buffer.from(cursor, 'base64url').toString('utf8');
  const m = /^o:(\d{1,6})$/.exec(s);
  return m ? Number(m[1]) : null;
}

export function paginate<T>(items: T[], offset: number, limit: number): { page: T[]; nextCursor: string | null } {
  const page = items.slice(offset, offset + limit);
  const next = offset + page.length;
  return { page, nextCursor: next < items.length ? encodeCursor(next) : null };
}
