class RewardItem {
  const RewardItem({
    required this.id,
    required this.title,
    required this.titleUr,
    required this.description,
    required this.costPoints,
    required this.stock,
    required this.active,
  });

  final String id;
  final String title;
  final String titleUr;
  final String description;
  final int costPoints;
  final int? stock;
  final bool active;

  bool get inStock => stock == null || stock! > 0;

  String titleFor({required bool urdu}) =>
      urdu && titleUr.isNotEmpty ? titleUr : title;

  String? blocker(int points) {
    if (!active) return 'Not available right now';
    if (!inStock) return 'Out of stock';
    if (points < costPoints) return 'Needs ${costPoints - points} more points';
    return null;
  }

  factory RewardItem.fromFirestore(Map<String, dynamic> data, String id) =>
      RewardItem(
        id: id,
        title: data['title'] is String ? data['title'] as String : '',
        titleUr: data['titleUr'] is String ? data['titleUr'] as String : '',
        description:
            data['description'] is String ? data['description'] as String : '',
        costPoints: (data['costPoints'] as num?)?.toInt() ?? 0,
        stock: (data['stock'] as num?)?.toInt(),
        active: data['active'] == true,
      );

  Map<String, dynamic> toPayload() => {
    'title': title,
    'titleUr': titleUr,
    'description': description,
    'costPoints': costPoints,
    'stock': stock,
    'active': active,
  };
}

class Redemption {
  static const String pending = 'pending';
  static const String fulfilled = 'fulfilled';
  static const String cancelled = 'cancelled';

  const Redemption({
    required this.id,
    required this.userId,
    required this.userName,
    required this.itemId,
    required this.title,
    required this.costPoints,
    required this.status,
    required this.adminNote,
    this.createdAt,
  });

  final String id;
  final String userId;
  final String userName;
  final String itemId;
  final String title;
  final int costPoints;
  final String status;
  final String adminNote;
  final DateTime? createdAt;

  factory Redemption.fromFirestore(Map<String, dynamic> data, String id) {
    final rawDate = data['createdAt'];
    return Redemption(
      id: id,
      userId: data['userId'] is String ? data['userId'] as String : '',
      userName: data['userName'] is String ? data['userName'] as String : '',
      itemId: data['itemId'] is String ? data['itemId'] as String : '',
      title: data['title'] is String ? data['title'] as String : '',
      costPoints: (data['costPoints'] as num?)?.toInt() ?? 0,
      status: data['status'] is String ? data['status'] as String : 'pending',
      adminNote: data['adminNote'] is String ? data['adminNote'] as String : '',
      createdAt: rawDate is DateTime ? rawDate : rawDate?.toDate(),
    );
  }
}
