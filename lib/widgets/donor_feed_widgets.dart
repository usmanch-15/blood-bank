import 'package:flutter/material.dart';

import 'dashboard_components.dart';
import 'premium_states.dart';

class DonorFeedStateView extends StatelessWidget {
  final bool loading;
  final Object? error;
  final List<Widget> children;
  final VoidCallback? onRetry;
  const DonorFeedStateView({
    super.key,
    required this.loading,
    this.error,
    this.children = const [],
    this.onRetry,
  });
  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(),
        ),
      );
    }
    if (error != null) {
      return PremiumErrorState(
        message: dashboardText(
          context,
          'Unable to load requests',
          'درخواستیں لوڈ نہیں ہو سکیں',
        ),
        onRetry: onRetry ?? () {},
      );
    }
    if (children.isEmpty) {
      return PremiumEmptyState(
        icon: Icons.bloodtype_outlined,
        title: dashboardText(
          context,
          'No blood requests nearby.',
          'قریب میں خون کی کوئی درخواست نہیں ہے۔',
        ),
      );
    }
    return Column(children: children);
  }
}

class DonorMarkerAvatar extends StatelessWidget {
  final String? imageUrl;
  final String bloodGroup;
  const DonorMarkerAvatar({super.key, this.imageUrl, required this.bloodGroup});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final hasImage = imageUrl != null && imageUrl!.isNotEmpty;
    return CircleAvatar(
      radius: 22,
      backgroundColor: c.primaryContainer,
      backgroundImage: hasImage ? NetworkImage(imageUrl!) : null,
      onBackgroundImageError: hasImage ? (_, __) {} : null,
      child:
          !hasImage
              ? Text(
                bloodGroup,
                style: TextStyle(
                  color: c.onPrimaryContainer,
                  fontWeight: FontWeight.w800,
                ),
              )
              : null,
    );
  }
}
