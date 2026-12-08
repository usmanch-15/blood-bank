export function spendableOf(user) {
  const points = user?.rewardPoints;
  return Number.isFinite(points) ? Math.max(0, Math.floor(points)) : 0;
}

export function lifetimeOf(user) {
  const lifetime = user?.lifetimePoints;
  return Number.isFinite(lifetime)
    ? Math.max(0, Math.floor(lifetime))
    : spendableOf(user);
}

export function validateRewardItem(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
    return 'Reward details are required.';
  }
  const allowed = ['title', 'titleUr', 'description', 'costPoints', 'stock', 'active'];
  const extra = Object.keys(raw).find((key) => !allowed.includes(key));
  if (extra) return `Unexpected field: ${extra}.`;

  const title = typeof raw.title === 'string' ? raw.title.trim() : '';
  const titleUr = typeof raw.titleUr === 'string' ? raw.titleUr.trim() : '';
  const description = typeof raw.description === 'string' ? raw.description.trim() : '';
  const costPoints = raw.costPoints;
  const stock = raw.stock ?? null;
  const active = raw.active ?? true;

  if (title.length < 1 || title.length > 100) {
    return 'Title must be 1–100 characters.';
  }
  if (titleUr.length > 100) return 'Urdu title must be at most 100 characters.';
  if (description.length > 500) return 'Description must be at most 500 characters.';
  if (!Number.isInteger(costPoints) || costPoints < 1 || costPoints > 100000) {
    return 'Point cost must be a whole number between 1 and 100000.';
  }
  if (stock !== null && (!Number.isInteger(stock) || stock < 0 || stock > 1000000)) {
    return 'Stock must be unlimited or a whole number between 0 and 1000000.';
  }
  if (typeof active !== 'boolean') return 'Active must be true or false.';
  return { title, titleUr, description, costPoints, stock, active };
}

export function redeemBlocker(item, user) {
  if (!item) return 'This reward no longer exists.';
  if (item.active !== true) return 'This reward is not available right now.';
  if (item.stock !== null && item.stock !== undefined) {
    if (!Number.isInteger(item.stock) || item.stock <= 0) {
      return 'This reward is out of stock.';
    }
  }
  if (!Number.isInteger(item.costPoints) || item.costPoints < 1) {
    return 'This reward is not available right now.';
  }
  const points = spendableOf(user);
  if (points < item.costPoints) {
    return `You need ${item.costPoints} points for this reward (you have ${points}).`;
  }
  return null;
}
