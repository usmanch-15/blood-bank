import 'model_utils.dart';

/// `reward_items/{id}` — catalog managed by admins (manageRewardItem).
/// See docs/DATA_CONTRACT.md "v4 — Certificates, disputes, rewards".
class RewardItem {
  final String id;
  final String title;
  final String titleUr;
  final String description;
  final int costPoints;

  /// null = unlimited.
  final int? stock;
  final bool active;
  final DateTime? createdAt;

  const RewardItem({
    required this.id,
    required this.title,
    this.titleUr = '',
    this.description = '',
    required this.costPoints,
    this.stock,
    this.active = true,
    this.createdAt,
  });

  bool get inStock => stock == null || stock! > 0;

  /// Title in the app language (falls back to English).
  String titleFor({required bool urdu}) =>
      urdu && titleUr.trim().isNotEmpty ? titleUr : title;

  /// Why [points] cannot buy this item, or null if it can (mirrors the server).
  String? blocker(int points) {
    if (!active) return 'Not available right now';
    if (!inStock) return 'Out of stock';
    if (points < costPoints) return 'Needs ${costPoints - points} more points';
    return null;
  }

  factory RewardItem.fromMap(Map<String, dynamic> m, String id) => RewardItem(
        id: id,
        title: parseString(m['title']),
        titleUr: parseString(m['titleUr']),
        description: parseString(m['description']),
        costPoints: parseInt(m['costPoints']),
        stock: m['stock'] is num ? (m['stock'] as num).toInt() : null,
        active: m['active'] == true,
        createdAt: parseDate(m['createdAt']),
      );

  /// Payload for manageRewardItem.
  Map<String, dynamic> toPayload() => {
        'title': title,
        'titleUr': titleUr,
        'description': description,
        'costPoints': costPoints,
        'stock': stock,
        'active': active,
      };
}

/// `redemptions/{id}` — created by redeemReward, handled by admins.
class Redemption {
  static const pending = 'pending';
  static const fulfilled = 'fulfilled';
  static const cancelled = 'cancelled';

  final String id;
  final String userId;
  final String userName;
  final String itemId;
  final String title;
  final int costPoints;
  final String status;
  final String adminNote;
  final bool refunded;
  final DateTime? createdAt;
  final DateTime? handledAt;

  const Redemption({
    required this.id,
    required this.userId,
    this.userName = '',
    required this.itemId,
    required this.title,
    required this.costPoints,
    this.status = pending,
    this.adminNote = '',
    this.refunded = false,
    this.createdAt,
    this.handledAt,
  });

  bool get isPending => status == pending;

  factory Redemption.fromMap(Map<String, dynamic> m, String id) {
    final s = parseString(m['status'], pending);
    return Redemption(
      id: id,
      userId: parseString(m['userId']),
      userName: parseString(m['userName']),
      itemId: parseString(m['itemId']),
      title: parseString(m['title']),
      costPoints: parseInt(m['costPoints']),
      status: const [pending, fulfilled, cancelled].contains(s) ? s : pending,
      adminNote: parseString(m['adminNote']),
      refunded: m['refunded'] == true,
      createdAt: parseDate(m['createdAt']),
      handledAt: parseDate(m['handledAt']),
    );
  }
}
