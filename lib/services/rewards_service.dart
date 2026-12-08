import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/reward_item_model.dart';
import 'workflow_service.dart';

class RewardsService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<List<RewardItem>> streamActiveCatalog() => _db
      .collection('reward_items')
      .where('active', isEqualTo: true)
      .orderBy('costPoints')
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs
                .map((doc) => RewardItem.fromFirestore(doc.data(), doc.id))
                .toList(),
      );

  Stream<List<RewardItem>> streamCatalog() => _db
      .collection('reward_items')
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs
                .map((doc) => RewardItem.fromFirestore(doc.data(), doc.id))
                .toList(),
      );

  Stream<List<Redemption>> streamMyRedemptions(String uid, {int limit = 20}) =>
      _db
          .collection('redemptions')
          .where('userId', isEqualTo: uid)
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots()
          .map(
            (snapshot) =>
                snapshot.docs
                    .map((doc) => Redemption.fromFirestore(doc.data(), doc.id))
                    .toList(),
          );

  Stream<List<Redemption>> streamRedemptions() => _db
      .collection('redemptions')
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs
                .map((doc) => Redemption.fromFirestore(doc.data(), doc.id))
                .toList(),
      );

  Future<String> redeem(String itemId) async {
    final result = await WorkflowService.call('redeemReward', {
      'itemId': itemId,
    });
    final redemptionId = result['redemptionId'];
    if (redemptionId is! String || redemptionId.isEmpty) {
      throw StateError('The reward redemption did not return an ID.');
    }
    return redemptionId;
  }

  Future<void> manageRewardItem(
    String action, {
    String? itemId,
    RewardItem? item,
  }) async {
    await WorkflowService.call('manageRewardItem', {
      'action': action,
      if (itemId != null) 'itemId': itemId,
      if (item != null) 'item': item.toPayload(),
    });
  }

  Future<void> updateRedemption(
    String redemptionId,
    String status, {
    String note = '',
  }) async {
    await WorkflowService.call('adminUpdateRedemption', {
      'redemptionId': redemptionId,
      'status': status,
      'note': note,
    });
  }
}
